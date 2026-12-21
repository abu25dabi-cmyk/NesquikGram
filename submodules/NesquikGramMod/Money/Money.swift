import UIKit
import ComponentFlow
import AccountContext
import TelegramCore
import TelegramPresentationData
import WalletContext
import WalletCardComponent
import NesquikGramMod
import NesquikGramContacts

/// Entry points for local previews. No transaction, wallet session, address,
/// signing, authorization or message object is constructed in this target.
public enum NGMoney {
    static func localAccount(_ context: AccountContext) -> Int64? {
        let id = context.account.id.int64
        guard NGStore.shared.account == id, NGStore.shared.read(id).gram != nil else { return nil }
        return id
    }

    public static func fallbackIfNeeded(context: AccountContext, from source: UIView) -> Bool {
        guard localAccount(context) != nil else { return false }
        let supported = WalletConfiguration.with(appConfiguration: context.currentAppConfiguration.with { $0 }).isAvailable
        guard !supported || context.walletContext == nil else { return false }
        present(context: context, from: source)
        return true
    }

    public static func present(context: AccountContext, from source: UIView) {
        guard localAccount(context) != nil else { return }
        NGPresentation.show(NGMoneyHistory(context: context), from: source)
    }

    public static func open(context: AccountContext, from owner: UIViewController) {
        guard localAccount(context) != nil else { return }
        owner.navigationController?.pushViewController(NGMoneyHistory(context: context), animated: true)
    }

    public static func send(context: AccountContext, from source: UIView) {
        guard localAccount(context) != nil else { return }
        NGPresentation.show(contacts(context), from: source)
    }

    static func contacts(_ context: AccountContext) -> UIViewController {
        NGContactsController(context: context) { owner, peer, title in
            guard let account = localAccount(context) else { return }
            owner.navigationController?.pushViewController(
                NGMoneyInput(context: context, account: account, peer: peer, recipient: title), animated: true)
        }
    }

    public static func topUp(context: AccountContext, from source: UIView) {
        guard let id = localAccount(context), var owner = source.window?.rootViewController else { return }
        while let child = owner.presentedViewController { owner = child }
        let alert = UIAlertController(title: "Пополнить локально", message: "Изменится только сумма на этом устройстве. До шести знаков после запятой.", preferredStyle: .alert)
        alert.addTextField { field in
            field.keyboardType = .decimalPad
            field.placeholder = "0,000000 GRAM"
        }
        alert.addAction(UIAlertAction(title: "Прибавить", style: .default) { [weak owner, weak alert] _ in
            guard let owner, localAccount(context) == id else { return }
            let raw = alert?.textFields?.first?.text ?? ""
            var applied = false
            let saved = NGStore.shared.update(id) { value in
                if let micro = NGNumber.parse(raw, fraction: true) { applied = value.addGram(micro) }
            }
            if !saved || !applied {
                DispatchQueue.main.async {
                    NGPresentation.notice(owner, title: "Сумма не изменена", text: "Укажите положительную сумму в пределах доступного диапазона.")
                }
            }
        })
        alert.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        owner.present(alert, animated: true)
    }
}

/// Also available without initializing a real wallet, via the mod settings.
final class NGMoneyHistory: UITableViewController {
    private let context: AccountContext
    private let header = UIView()
    private let card = ComponentView<Empty>()
    private let plus = UIButton(type: .system)
    private let send = UIButton(type: .system)
    private var observation: NGObservation?
    private var accountObserver: NGObservation?
    private var values: NGValues { NGStore.shared.read(context.account.id.int64) }

    init(context: AccountContext) {
        self.context = context
        super.init(style: .insetGrouped)
        title = "Деньги"
        navigationItem.backButtonTitle = "Назад"
    }
    required init?(coder: NSCoder) { return nil }

    override func viewDidLoad() {
        super.viewDidLoad()
        overrideUserInterfaceStyle = .dark
        navigationController?.overrideUserInterfaceStyle = .dark
        tableView.backgroundColor = .black
        if navigationController?.viewControllers.first === self {
            navigationItem.leftBarButtonItem = UIBarButtonItem(barButtonSystemItem: .close, target: self, action: #selector(close))
        }
        for (button, label) in [(plus, "Пополнить"), (send, "Отправить")] {
            button.setTitle(label, for: .normal)
            button.setTitleColor(.white, for: .normal)
            button.titleLabel?.font = .systemFont(ofSize: 17, weight: .semibold)
            button.backgroundColor = NGStore.shared.appearance.accent.color
            button.layer.cornerRadius = 25
            header.addSubview(button)
        }
        plus.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            NGMoney.topUp(context: self.context, from: self.view)
        }, for: .touchUpInside)
        send.addAction(UIAction { [weak self] _ in
            guard let self, NGMoney.localAccount(self.context) != nil else { return }
            self.navigationController?.pushViewController(NGMoney.contacts(self.context), animated: true)
        }, for: .touchUpInside)
        observation = NGObservation { [weak self] note in
            guard let self, note.userInfo?["id"] as? Int64 == self.context.account.id.int64 else { return }
            self.tableView.reloadData()
            self.view.setNeedsLayout()
        }
        accountObserver = NGObservation(NGStore.accountChanged) { [weak self] _ in self?.close() }
    }

    @objc private func close() { navigationController?.dismiss(animated: true) }

    private func localInformation() {
        NGPresentation.notice(self, title: "Локальный баланс", text: "Эта карточка не принимает платежи. Чтобы показать данные настоящего кошелька, выберите «Как в Telegram» в настройках баланса.")
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        guard let value = values.gram else { return }
        let display = NGGramAmount(value)
        let presentation = context.sharedContext.currentPresentationData.with { $0 }
        let width = tableView.bounds.width
        let cardWidth = min(430, max(1, width - 32))
        let left = floor((width - cardWidth) / 2)
        let size = card.update(transition: .immediate, component: AnyComponent(WalletCardComponent(
            theme: presentation.theme, balance: display.nano,
            localAmountText: display.display(presentation.dateTimeFormat.decimalSeparator),
            fiatCurrency: .usd, fiatRate: nil, dateTimeFormat: presentation.dateTimeFormat,
            name: "Nesquik Gram", address: "", isVisible: view.window != nil,
            cardPressed: { [weak self] in self?.localInformation() },
            qrPressed: { [weak self] in self?.localInformation() },
            qrAccessibilityLabel: "О локальном балансе"
        )), environment: {}, containerSize: CGSize(width: cardWidth, height: 300))
        if let content = card.view {
            if content.superview !== header { header.addSubview(content) }
            content.frame = CGRect(x: left, y: 10, width: size.width, height: size.height)
        }
        let w = floor((cardWidth - 10) / 2)
        plus.frame = CGRect(x: left, y: size.height + 22, width: w, height: 50)
        send.frame = CGRect(x: left + w + 10, y: size.height + 22, width: w, height: 50)
        let frame = CGRect(x: 0, y: 0, width: width, height: size.height + 74)
        if tableView.tableHeaderView !== header || header.bounds.size != frame.size {
            header.frame = frame
            tableView.tableHeaderView = header
        }
    }

    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? { "Локальные операции" }
    override func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? {
        "Переводы видны только здесь и на вашем экране чата. Средства и сообщения не отправляются."
    }
    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { max(1, values.receipts.count) }
    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = UITableViewCell(style: .subtitle, reuseIdentifier: nil)
        let list = values.receipts
        guard list.indices.contains(indexPath.row) else {
            cell.textLabel?.text = "Здесь появятся ваши переводы"
            cell.textLabel?.textColor = .secondaryLabel
            cell.selectionStyle = .none
            return cell
        }
        let item = list[indexPath.row]
        cell.textLabel?.text = item.recipient ?? "Локальный перевод"
        cell.detailTextLabel?.text = DateFormatter.localizedString(from: item.timestamp, dateStyle: .medium, timeStyle: .short)
        cell.detailTextLabel?.textColor = .secondaryLabel
        let label = UILabel()
        label.font = .monospacedDigitSystemFont(ofSize: 15, weight: .medium)
        label.text = "−" + NGNumber.amount(item.micro, compact: true) + " GRAM"
        label.adjustsFontSizeToFitWidth = true
        label.sizeToFit()
        label.frame.size.width = min(label.frame.width, tableView.bounds.width * 0.43)
        cell.accessoryView = label
        return cell
    }
    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        let list = values.receipts
        guard list.indices.contains(indexPath.row), NGMoney.localAccount(context) != nil else { return }
        navigationController?.pushViewController(NGOperation(context: context, item: list[indexPath.row]), animated: true)
    }
}
