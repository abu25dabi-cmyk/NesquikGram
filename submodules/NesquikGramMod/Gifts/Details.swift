import UIKit
import TelegramCore
import AccountContext
import NesquikGramMod
import NesquikGramContacts

class NGItemTable: UITableViewController {
    let context: AccountContext
    let preview = NGGiftFace(frame: .zero)
    let caption = UILabel()
    let figure = UIView()
    let footer = UIStackView()
    var account: Int64 { context.account.id.int64 }
    var display: StarGift?
    var quote: Int64?

    init(context: AccountContext) {
        self.context = context
        super.init(style: .insetGrouped)
        navigationItem.backButtonTitle = "Назад"
    }
    required init?(coder: NSCoder) { return nil }

    override func viewDidLoad() {
        super.viewDidLoad()
        tableView.backgroundColor = .systemBackground
        tableView.rowHeight = 48
        tableView.sectionHeaderTopPadding = 0
        tableView.sectionHeaderHeight = 3
        tableView.sectionFooterHeight = 8
        figure.addSubview(preview)
        preview.addAction(UIAction { [weak self] _ in self?.preview.replay() }, for: .touchUpInside)
        figure.addSubview(caption)
        caption.font = .systemFont(ofSize: 13.5)
        caption.textAlignment = .center
        caption.textColor = .secondaryLabel
        caption.adjustsFontSizeToFitWidth = true
        footer.axis = .vertical
        footer.spacing = 9
        footer.isLayoutMarginsRelativeArrangement = true
        footer.directionalLayoutMargins = .init(top: 6, leading: 20, bottom: 20, trailing: 20)
        footer.frame = CGRect(x: 0, y: 0, width: view.bounds.width, height: 24)
        tableView.tableFooterView = footer
        layoutPreview()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        layoutPreview()
    }

    private func layoutPreview() {
        let w = tableView.bounds.width
        let side = min(273, max(120, min(w - 56, tableView.bounds.height * 0.31)))
        let size = CGSize(width: w, height: side + 50)
        if figure.bounds.size != size {
            figure.frame.size = size
            preview.frame = CGRect(x: (w - side) / 2, y: 8, width: side, height: side)
            caption.frame = CGRect(x: 16, y: side + 15, width: max(1, w - 32), height: 26)
            tableView.tableHeaderView = figure
        }
        let target = footer.systemLayoutSizeFitting(CGSize(width: w, height: 0), withHorizontalFittingPriority: .required,
                                                    verticalFittingPriority: .fittingSizeLevel)
        if footer.bounds.size != target {
            footer.frame.size = target
            tableView.tableFooterView = footer
        }
    }

    func addButton(_ label: String, primary: Bool = false, action: @escaping () -> Void) {
        let button = ngPill(label, primary: primary)
        button.addAction(UIAction { _ in action() }, for: .touchUpInside)
        footer.addArrangedSubview(button)
        button.heightAnchor.constraint(equalToConstant: 48).isActive = true
    }

    func addLocalButtons() {
        addButton("Добавить в профиль", primary: true) { [weak self] in self?.save(pay: false) }
        if let quote, quote > 0 {
            addButton("Купить локально за ★ " + NGNumber.grouped(quote)) { [weak self] in self?.save(pay: true) }
        }
        addButton("Подарить локально") { [weak self] in self?.give() }
    }

    func refresh(_ gift: StarGift) {
        display = gift
        title = gift.ngTitle
        caption.text = [gift.ngNumber, "Только на этом устройстве"].compactMap { $0 }.joined(separator: "  ·  ")
        preview.display(context, item: gift, hero: true)
        tableView.reloadData()
        view.setNeedsLayout()
    }

    private func save(pay: Bool) {
        guard account == NGStore.shared.account, let gift = display, let saved = gift.ngSnapshot() else {
            NGPresentation.notice(self, title: "Не удалось сохранить", text: "Повторите выбор подарка из каталога.")
            return
        }
        let price: Int64 = pay ? quote ?? 0 : 0
        let realStars = context.starsContext?.currentState?.balance.value ?? 0
        var shortage = false
        let savedOK = NGStore.shared.update(account) { v in
            if price > 0 {
                let current = v.stars ?? max(0, realStars)
                guard current >= price else { shortage = true; return }
                v.stars = current - price
            }
            v.gifts.insert(saved, at: 0)
        }
        if shortage {
            NGPresentation.notice(self, title: "Недостаточно локальных звёзд", text: "Задайте сумму в меню или добавьте подарок без списания.")
            return
        }
        guard savedOK else {
            NGPresentation.notice(self, title: "Не удалось сохранить", text: "Данные Telegram не изменились.")
            return
        }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        if let gallery = navigationController?.viewControllers.first(where: { $0 is NGGalleryController }) {
            navigationController?.popToViewController(gallery, animated: true)
        } else {
            dismiss(animated: true)
        }
    }

    func give() {
        guard let item = display else { return }
        let context = self.context
        navigationController?.pushViewController(NGContactsController(context: context) { owner, _, name in
            let v = NGDelivery(context: context, gift: item, recipient: name)
            owner.navigationController?.pushViewController(v, animated: true)
        }, animated: true)
    }

    func cell(_ key: String, _ text: String, editable: Bool = false) -> UITableViewCell {
        let row = UITableViewCell(style: .value1, reuseIdentifier: nil)
        row.textLabel?.text = key
        row.textLabel?.font = .systemFont(ofSize: 15)
        row.detailTextLabel?.text = text
        row.detailTextLabel?.font = .systemFont(ofSize: 15, weight: .medium)
        row.detailTextLabel?.minimumScaleFactor = 0.68
        row.detailTextLabel?.adjustsFontSizeToFitWidth = true
        row.accessoryType = editable ? .disclosureIndicator : .none
        if !editable { row.selectionStyle = .none }
        return row
    }
}

final class NGDesigner: NGItemTable {
    private let series: NGSeries
    private var selection: [NGKind: NGOption]
    private var number: Int32

    init(context: AccountContext, series: NGSeries, selection: [NGKind: NGOption], number: Int32, price: Int64?) {
        self.series = series
        self.selection = selection
        self.number = number
        super.init(context: context)
        self.quote = price ?? series.base.availability?.minResaleStars ?? series.base.price
    }
    required init?(coder: NSCoder) { return nil }

    override func viewDidLoad() {
        super.viewDidLoad()
        addLocalButtons()
        rebuild()
    }

    private func rebuild() {
        if let gift = series.make(selection: selection, number: number) { refresh(gift) }
    }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { 4 }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        if indexPath.row == 3 { return cell("Номер", "#" + NGNumber.grouped(Int64(number)), editable: true) }
        let kind = NGKind.allCases[indexPath.row]
        return cell(kind.name, selection[kind]?.name ?? "Выбрать", editable: true)
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        if indexPath.row == 3 {
            let alert = UIAlertController(title: "Номер подарка", message: "Только для вашего примера", preferredStyle: .alert)
            alert.addTextField { [weak self] field in
                field.keyboardType = .numberPad
                field.placeholder = "95431"
                field.text = self.map { String($0.number) }
                field.clearButtonMode = .whileEditing
            }
            alert.addAction(UIAlertAction(title: "Отмена", style: .cancel))
            alert.addAction(UIAlertAction(title: "Готово", style: .default) { [weak self, weak alert] _ in
                guard let self, let input = alert?.textFields?.first?.text else { return }
                guard let n = NGNumber.parse(input), n > 0, let valid = Int32(exactly: n) else {
                    NGPresentation.notice(self, title: "Проверьте номер", text: "Введите целое число от 1 до 2 147 483 647.")
                    return
                }
                self.number = valid
                self.rebuild()
            })
            present(alert, animated: true)
            return
        }
        let kind = NGKind.allCases[indexPath.row]
        let options = series.options[kind] ?? []
        let picker = NGOptionPicker(context: context, kind: kind, options: options, counts: series.counts,
                                    selected: Set([selection[kind]?.key].compactMap { $0 }), single: true) { [weak self] keys in
            self?.selection[kind] = options.first(where: { keys.contains($0.key) })
            self?.rebuild()
        }
        navigationController?.pushViewController(picker, animated: true)
    }
}

final class NGDetail: NGItemTable {
    private var entry: NGGrid.Entry
    private var fields: [(String, String)] = []

    init(context: AccountContext, entry: NGGrid.Entry) {
        self.entry = entry
        super.init(context: context)
        self.quote = entry.item.ngPrice
    }
    required init?(coder: NSCoder) { return nil }

    override func viewDidLoad() {
        super.viewDidLoad()
        if navigationController?.viewControllers.first === self {
            navigationItem.leftBarButtonItem = UIBarButtonItem(barButtonSystemItem: .close, target: self, action: #selector(close))
        }
        reload()
    }

    @objc private func close() { dismiss(animated: true) }

    private func reload() {
        footer.arrangedSubviews.forEach { $0.removeFromSuperview() }
        fields = [("Владелец", entry.saved == nil ? "Предпросмотр" : "Вы · локально")]
        for type in NGKind.allCases {
            if let option = entry.item.ngAttributes.first(where: { $0.kind == type }) {
                fields.append((type.name, option.name + (option.frequency.isEmpty ? "" : "  " + option.frequency)))
            }
        }
        if case let .unique(gift) = entry.item, gift.availability.total > 0 {
            let total = NGNumber.grouped(Int64(gift.availability.total))
            let issued = NGNumber.grouped(Int64(gift.availability.issued))
            fields.append(("Выпущено", issued + " из " + total))
        }
        if let price = entry.item.ngPrice { fields.append(("Цена", "★ " + NGNumber.grouped(price))) }
        if let saved = entry.saved {
            addButton(saved.hidden ? "Показать в профиле" : "Скрыть из профиля", primary: true) { [weak self] in
                self?.change { $0.setVisibility(saved.id, visible: saved.hidden) }
            }
            addButton(saved.pinned ? "Открепить" : "Закрепить в профиле") { [weak self] in
                self?.change { $0.setPinned(saved.id, pinned: !saved.pinned) }
            }
            addButton("Подарить локально") { [weak self] in self?.give() }
        } else {
            addLocalButtons()
        }
        refresh(entry.item)
    }

    private func change(_ update: (inout NGValues) -> Void) {
        guard account == NGStore.shared.account, let id = entry.saved?.id, NGStore.shared.update(account, update) else { return }
        entry.saved = NGStore.shared.read(account).gifts.first(where: { $0.id == id })
        reload()
    }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { fields.count }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let pair = fields[indexPath.row]
        return cell(pair.0, pair.1)
    }
}

private final class NGDelivery: UIViewController {
    private let context: AccountContext
    private let gift: StarGift
    private let recipient: String
    private let face = NGGiftFace(frame: .zero)

    init(context: AccountContext, gift: StarGift, recipient: String) {
        self.context = context
        self.gift = gift
        self.recipient = recipient
        super.init(nibName: nil, bundle: nil)
        title = "Локальный просмотр"
    }
    required init?(coder: NSCoder) { return nil }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        let label = UILabel()
        label.numberOfLines = 0
        label.textAlignment = .center
        label.text = "Подарок для \(recipient)\nТолько здесь · без отправки"
        label.font = .systemFont(ofSize: 18, weight: .medium)
        face.display(context, item: gift, hero: true)
        face.addAction(UIAction { [weak self] _ in self?.play() }, for: .touchUpInside)
        let again = ngPill("Повторить анимацию", primary: true)
        again.addAction(UIAction { [weak self] _ in self?.play() }, for: .touchUpInside)
        let stack = UIStackView(arrangedSubviews: [face, label, again])
        stack.axis = .vertical
        stack.spacing = 25
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: view.centerXAnchor), stack.centerYAnchor.constraint(equalTo: view.safeAreaLayoutGuide.centerYAnchor),
            stack.widthAnchor.constraint(equalToConstant: 236), face.heightAnchor.constraint(equalTo: face.widthAnchor),
            again.heightAnchor.constraint(equalToConstant: 50)
        ])
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        play()
    }

    private func play() {
        face.replay()
        guard !UIAccessibility.isReduceMotionEnabled else { return }
        face.transform = CGAffineTransform(translationX: 0, y: 60).scaledBy(x: 0.5, y: 0.5)
        face.alpha = 0.25
        UIView.animate(withDuration: 0.56, delay: 0, usingSpringWithDamping: 0.72, initialSpringVelocity: 0.4,
                       options: [.allowUserInteraction, .beginFromCurrentState], animations: {
            self.face.transform = .identity
            self.face.alpha = 1
        })
    }
}
