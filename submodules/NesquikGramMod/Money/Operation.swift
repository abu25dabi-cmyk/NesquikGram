import UIKit
import ComponentFlow
import AccountContext
import TelegramCore
import TelegramPresentationData
import WalletContext
import WalletCardComponent
import NesquikGramMod

final class NGOperation: UIViewController {
    private let context: AccountContext
    private let item: NGReceipt
    private let card = ComponentView<Empty>()
    private let scroll = UIScrollView()
    private let details = UILabel()
    private let local = UILabel()
    private let done = UIButton(type: .system)
    private var observer: NGObservation?

    init(context: AccountContext, item: NGReceipt) {
        self.context = context
        self.item = item
        super.init(nibName: nil, bundle: nil)
        title = "Операция"
    }
    required init?(coder: NSCoder) { return nil }

    override func viewDidLoad() {
        super.viewDidLoad()
        overrideUserInterfaceStyle = .dark
        view.backgroundColor = .black
        view.addSubview(scroll)
        scroll.contentInsetAdjustmentBehavior = .never
        local.text = "Симуляция · Только на этом устройстве"
        local.font = .systemFont(ofSize: 15, weight: .semibold)
        local.textColor = .systemBlue
        local.textAlignment = .center
        local.adjustsFontSizeToFitWidth = true
        scroll.addSubview(local)
        let date = DateFormatter.localizedString(from: item.timestamp, dateStyle: .medium, timeStyle: .short)
        details.text = "\(date)\n\nОстаток   \(NGNumber.amount(item.remaining)) GRAM\n\nСредства не списаны.\nПолучателю ничего не отправлено."
        details.textColor = .secondaryLabel
        details.font = .systemFont(ofSize: 16)
        details.textAlignment = .center
        details.numberOfLines = 0
        scroll.addSubview(details)
        done.setTitle("Готово", for: .normal)
        done.setTitleColor(.white, for: .normal)
        done.backgroundColor = NGStore.shared.appearance.accent.color
        done.titleLabel?.font = .systemFont(ofSize: 17, weight: .semibold)
        done.layer.cornerRadius = 25
        done.addAction(UIAction { [weak self] _ in
            guard let self, let nav = self.navigationController else { return }
            if nav.viewControllers.first === self { nav.dismiss(animated: true) }
            else { nav.popViewController(animated: true) }
        }, for: .touchUpInside)
        scroll.addSubview(done)
        observer = NGObservation(NGStore.accountChanged) { [weak self] _ in self?.navigationController?.dismiss(animated: false) }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        scroll.frame = view.bounds.inset(by: view.safeAreaInsets)
        let width = min(420, max(1, scroll.bounds.width - 32))
        let left = floor((scroll.bounds.width - width) / 2)
        let dateTimeFormat = context.sharedContext.currentPresentationData.with { $0 }.dateTimeFormat
        let amount = NGGramAmount(item.micro)
        let size = card.update(transition: .immediate, component: AnyComponent(WalletTransferCardComponent(
            amount: amount.nano ?? 0, recipient: "", fiatCurrency: .usd, fiatRate: nil, dateTimeFormat: dateTimeFormat,
            amountText: amount.display(dateTimeFormat.decimalSeparator),
            recipientTitle: item.recipient ?? "Локальный перевод",
            infoPressed: { [weak self] in
                guard let self else { return }
                NGPresentation.notice(self, title: "Только на устройстве", text: "Эта операция хранится в настройках Nesquik Gram. В сети транзакции нет.")
            }
        )), environment: {}, containerSize: CGSize(width: width, height: 300))
        local.frame = CGRect(x: left, y: 17, width: width, height: 24)
        if let content = card.view {
            if content.superview !== scroll { scroll.addSubview(content) }
            content.frame = CGRect(x: left, y: 54, width: width, height: size.height)
        }
        let h = details.sizeThatFits(CGSize(width: width, height: 500)).height
        details.frame = CGRect(x: left, y: 80 + size.height, width: width, height: ceil(h))
        done.frame = CGRect(x: left, y: max(scroll.bounds.height - 70, details.frame.maxY + 36), width: width, height: 50)
        scroll.contentSize = CGSize(width: scroll.bounds.width, height: done.frame.maxY + 20)
    }
}
