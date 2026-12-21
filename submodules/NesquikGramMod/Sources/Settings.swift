import UIKit

private enum NGRow: Int, CaseIterable {
    case glass, blur, typography, stars, gram, number, premium, verified, gifts
    case weather, density, speed, area, economy, help, presets, reset

    var spec: (label: String, symbol: String, color: UIColor) {
        switch self {
        case .glass: return ("Прозрачность Liquid Glass", "drop.fill", .systemBlue)
        case .blur: return ("Размытие (Blur)", "circle.dotted", .systemIndigo)
        case .typography: return ("Шрифт и акцентный цвет", "textformat", .systemPurple)
        case .stars: return ("Звёзды Telegram", "star.fill", .systemOrange)
        case .gram: return ("Баланс GRAM / TON", "diamond.fill", .systemBlue)
        case .number: return ("Номер +888", "phone.fill", .systemGreen)
        case .premium: return ("Telegram Premium (визуально)", "star.circle.fill", .systemPurple)
        case .verified: return ("Галочка в профиле", "checkmark.seal.fill", .systemBlue)
        case .gifts: return ("Подарки и NFT (локально)", "gift.fill", .systemPink)
        case .weather: return ("Погодные эффекты", "cloud.sun.fill", .systemCyan)
        case .density: return ("Плотность частиц", "sparkles", .systemPink)
        case .speed: return ("Скорость", "speedometer", .systemIndigo)
        case .area: return ("Где показывать", "rectangle.stack", .systemBlue)
        case .economy: return ("Экономия батареи", "battery.75", .systemGreen)
        case .help: return ("Инструкция (вход по 10 тапам)", "info.circle.fill", .systemBlue)
        case .presets: return ("Пресеты оформления", "paintpalette.fill", .systemPurple)
        case .reset: return ("Сбросить настройки", "arrow.counterclockwise", .systemRed)
        }
    }

    var slider: WritableKeyPath<NGAppearance, Int>? {
        switch self {
        case .glass: return \.transparency
        case .blur: return \.blur
        case .density: return \.density
        case .speed: return \.speed
        default: return nil
        }
    }
}

private final class NGSymbol: UIView {
    private let tint = CAGradientLayer()
    init(_ symbol: String, _ color: UIColor) {
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        layer.cornerRadius = 6.3
        layer.cornerCurve = .continuous
        clipsToBounds = true
        tint.colors = [color.withAlphaComponent(0.75).cgColor, color.cgColor]
        layer.addSublayer(tint)
        let icon = UIImageView(image: UIImage(systemName: symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: 13, weight: .semibold)))
        icon.contentMode = .center
        icon.tintColor = .white
        addSubview(icon)
        NSLayoutConstraint.activate([widthAnchor.constraint(equalToConstant: 24), heightAnchor.constraint(equalToConstant: 24)])
    }
    required init?(coder: NSCoder) { return nil }
    override func layoutSubviews() {
        super.layoutSubviews()
        tint.frame = bounds
        subviews.first?.frame = bounds
    }
}

public final class NGSettingsController: UITableViewController, UISearchResultsUpdating {
    public typealias GiftAction = (UIViewController) -> Void
    private let account: Int64
    private let realStars: Int64
    private let openGifts: GiftAction
    public var openMoney: GiftAction?
    private let search = UISearchController(searchResultsController: nil)
    private let groups: [[NGRow]] = [
        [.glass, .blur, .typography],
        [.stars, .gram, .number, .premium, .verified, .gifts],
        [.weather, .density, .speed, .area, .economy],
        [.help, .presets, .reset]
    ]
    private var rows: [[NGRow]] = []
    private var observation: NGObservation?
    private var value: NGValues { NGStore.shared.read(account) }

    public init(account: Int64, realStars: Int64, openGifts: @escaping GiftAction) {
        self.account = account
        self.realStars = realStars
        self.openGifts = openGifts
        super.init(style: .insetGrouped)
        rows = groups
    }
    required init?(coder: NSCoder) { return nil }

    public override func viewDidLoad() {
        super.viewDidLoad()
        overrideUserInterfaceStyle = .dark
        navigationController?.overrideUserInterfaceStyle = .dark
        tableView.backgroundColor = .black
        tableView.separatorColor = UIColor.white.withAlphaComponent(0.14)
        tableView.separatorInset = UIEdgeInsets(top: 0, left: 52, bottom: 0, right: 0)
        tableView.sectionHeaderTopPadding = 0
        tableView.sectionHeaderHeight = 8
        tableView.sectionFooterHeight = 8
        tableView.estimatedRowHeight = 48
        tableView.keyboardDismissMode = .onDrag
        let bar = UINavigationBarAppearance()
        bar.configureWithOpaqueBackground()
        bar.backgroundColor = UIColor(white: 0.015, alpha: 0.93)
        bar.backgroundEffect = UIBlurEffect(style: .systemUltraThinMaterialDark)
        bar.shadowColor = .clear
        navigationItem.standardAppearance = bar
        navigationItem.scrollEdgeAppearance = bar
        navigationItem.compactAppearance = bar
        navigationItem.backButtonTitle = "Назад"
        navigationItem.leftBarButtonItem = UIBarButtonItem(image: UIImage(systemName: "chevron.left"), style: .plain, target: self, action: #selector(close))
        navigationItem.leftBarButtonItem?.accessibilityLabel = "Назад"
        navigationItem.rightBarButtonItem = UIBarButtonItem(barButtonSystemItem: .search, target: self, action: #selector(toggleSearch))
        navigationItem.leftBarButtonItem?.tintColor = .white
        navigationItem.rightBarButtonItem?.tintColor = .white
        navigationItem.largeTitleDisplayMode = .never
        definesPresentationContext = true
        search.searchResultsUpdater = self
        search.obscuresBackgroundDuringPresentation = false
        search.searchBar.placeholder = "Поиск настроек"
        search.hidesNavigationBarDuringPresentation = false
        observation = NGObservation(NGStore.accountChanged) { [weak self] _ in
            guard let self, self.account != NGStore.shared.account else { return }
            self.navigationController?.dismiss(animated: false)
        }
        style()
    }

    public override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        style()
        tableView.reloadData()
    }

    public override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        NGWeatherView.enter(.profile, owner: self)
    }

    public override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        NGWeatherView.leave(self)
    }

    private func style() {
        let config = value.appearance
        navigationController?.view.tintColor = config.accent.color
        let header = UILabel()
        header.textAlignment = .center
        header.adjustsFontSizeToFitWidth = true
        header.minimumScaleFactor = 0.76
        let medium = config.font.apply(.systemFont(ofSize: 16, weight: .semibold))
        let title = NSMutableAttributedString(string: "Настройки ", attributes: [.font: medium])
        let italic = medium.fontDescriptor.withSymbolicTraits([.traitItalic, .traitBold]).map { UIFont(descriptor: $0, size: 16) } ?? .italicSystemFont(ofSize: 16)
        title.append(NSAttributedString(string: "Nesquik Gram", attributes: [.font: italic]))
        header.attributedText = title
        let subtitle = UILabel()
        subtitle.font = config.font.apply(.systemFont(ofSize: 11.5))
        subtitle.adjustsFontSizeToFitWidth = true
        subtitle.minimumScaleFactor = 0.76
        subtitle.textColor = .secondaryLabel
        subtitle.text = "Секретное меню разработчика"
        subtitle.textAlignment = .center
        let stack = UIStackView(arrangedSubviews: [header, subtitle])
        stack.axis = .vertical
        stack.spacing = 1
        stack.sizeToFit()
        navigationItem.titleView = stack
    }

    @objc private func close() {
        if navigationItem.searchController != nil { toggleSearch(); return }
        dismiss(animated: true)
    }

    @objc private func toggleSearch() {
        if navigationItem.searchController == nil {
            navigationItem.searchController = search
            navigationItem.hidesSearchBarWhenScrolling = false
            search.isActive = true
            DispatchQueue.main.async { [weak self] in self?.search.searchBar.becomeFirstResponder() }
        } else {
            search.searchBar.text = nil
            search.isActive = false
            navigationItem.searchController = nil
            updateSearchResults(for: search)
        }
    }

    public func updateSearchResults(for searchController: UISearchController) {
        let term = (searchController.searchBar.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        rows = term.isEmpty ? groups : groups.map { group in
            group.filter { row in
                var keywords = row.spec.label
                switch row {
                case .weather: keywords += " " + NGWeather.allCases.map(\.rawValue).joined(separator: " ")
                case .typography: keywords += " стиль " + NGStyle.allCases.map(\.rawValue).joined(separator: " ")
                case .verified: keywords += " верификация verified"
                case .stars: keywords += " stars звезды"
                default: break
                }
                return keywords.localizedStandardContains(term)
            }
        }.filter { !$0.isEmpty }
        let empty = UILabel()
        empty.textAlignment = .center
        empty.text = "Ничего не найдено"
        empty.textColor = .secondaryLabel
        tableView.backgroundView = rows.isEmpty ? empty : nil
        tableView.reloadData()
    }

    public override func numberOfSections(in tableView: UITableView) -> Int { rows.count }

    public override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { rows[section].count }

    public override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let row = rows[indexPath.section][indexPath.row]
        let current = value
        let appearance = current.appearance
        let cell = UITableViewCell(style: .default, reuseIdentifier: nil)
        cell.backgroundColor = UIColor(white: 0.111, alpha: 1)
        let title = UILabel()
        title.text = row.spec.label
        title.font = appearance.font.apply(.systemFont(ofSize: 15.5))
        title.textColor = row == .reset ? .systemRed : .label
        title.numberOfLines = 0
        let data = UILabel()
        data.textColor = .secondaryLabel
        data.font = appearance.font.apply(.systemFont(ofSize: 14.5))
        data.adjustsFontSizeToFitWidth = true
        data.minimumScaleFactor = 0.72
        data.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        data.textAlignment = .right
        let heading = UIStackView(arrangedSubviews: [NGSymbol(row.spec.symbol, row.spec.color), title, data])
        heading.spacing = 10
        heading.alignment = .center
        title.setContentHuggingPriority(.defaultLow, for: .horizontal)
        data.setContentHuggingPriority(.defaultHigh, for: .horizontal)
        let body = UIStackView(arrangedSubviews: [heading])
        body.axis = .vertical
        body.spacing = 5
        body.translatesAutoresizingMaskIntoConstraints = false
        let action: Bool
        if let key = row.slider {
            action = false
            let slider = UISlider()
            slider.minimumValue = 0
            slider.maximumValue = 100
            slider.value = Float(appearance[keyPath: key])
            slider.minimumTrackTintColor = appearance.accent.color
            slider.accessibilityLabel = row.spec.label
            data.text = "\(Int(slider.value))%"
            slider.addAction(UIAction { [weak self, weak data, weak slider] _ in
                guard let self, let slider else { return }
                let rounded = Int(slider.value.rounded())
                data?.text = "\(rounded)%"
                slider.accessibilityValue = data?.text
                self.change { settings in
                    settings.appearance[keyPath: key] = rounded
                    if (row == .glass || row == .blur) && settings.appearance.style == .system {
                        settings.appearance.style = .glass
                    }
                }
            }, for: .valueChanged)
            body.addArrangedSubview(slider)
            body.spacing = 1
        } else if row == .weather {
            action = false
            let modes = NGWeather.allCases
            let segment = UISegmentedControl(items: modes.map(\.rawValue))
            segment.selectedSegmentIndex = modes.firstIndex(of: appearance.weather) ?? 0
            segment.setTitleTextAttributes([.font: UIFont.systemFont(ofSize: tableView.bounds.width < 375 ? 10 : 11, weight: .medium)], for: .normal)
            segment.selectedSegmentTintColor = appearance.accent.color
            segment.addAction(UIAction { [weak self, weak segment] _ in
                guard let i = segment?.selectedSegmentIndex, modes.indices.contains(i) else { return }
                self?.change { $0.appearance.weather = modes[i] }
            }, for: .valueChanged)
            body.spacing = 10
            body.addArrangedSubview(segment)
        } else if row == .premium || row == .verified || row == .economy {
            action = false
            let toggle = UISwitch()
            toggle.isOn = row == .premium ? current.premium : (row == .verified ? current.verified : appearance.economy)
            toggle.accessibilityLabel = row.spec.label
            toggle.addAction(UIAction { [weak self, weak toggle] _ in
                guard let toggle else { return }
                self?.change {
                    if row == .premium { $0.premium = toggle.isOn }
                    if row == .verified { $0.verified = toggle.isOn }
                    if row == .economy { $0.appearance.economy = toggle.isOn }
                }
            }, for: .valueChanged)
            heading.addArrangedSubview(toggle)
        } else {
            action = true
            switch row {
            case .stars:
                data.text = current.stars.map { NGNumber.grouped($0) + " ★" } ?? "Telegram"
                if current.stars != nil { data.textColor = .systemYellow }
            case .gram: data.text = current.gram.map { NGNumber.amount($0, compact: true) + " GRAM" } ?? "Telegram"
            case .number: data.text = current.phone ?? "Telegram"
            case .gifts: data.text = current.gifts.isEmpty ? nil : "\(current.gifts.count)"
            case .area: data.text = appearance.area.rawValue
            default: break
            }
        }
        if action && row != .reset { cell.accessoryType = .disclosureIndicator }
        if !action { cell.selectionStyle = .none }
        let side: CGFloat = action && row != .reset ? 4 : 14
        let content = cell.contentView
        content.addSubview(body)
        let bottom = body.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -9)
        bottom.priority = .defaultHigh
        NSLayoutConstraint.activate([
            body.topAnchor.constraint(equalTo: content.topAnchor, constant: 10), bottom,
            body.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 14),
            body.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -side),
            heading.heightAnchor.constraint(greaterThanOrEqualToConstant: 26)
        ])
        return cell
    }

    public override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        let row = rows[indexPath.section][indexPath.row]
        if search.isActive { search.isActive = false }
        switch row {
        case .typography: navigationController?.pushViewController(NGTypographyController(account: account), animated: true)
        case .stars, .gram, .number: edit(row)
        case .gifts: openGifts(self)
        case .area:
            let areas = NGArea.allCases
            choose(row.spec.label, names: areas.map(\.rawValue)) { v, i in v.appearance.area = areas[i] }
        case .presets:
            choose("Пресеты оформления", names: ["Как в Telegram", "Прозрачное стекло", "Сакура", "Снег", "Матовый"]) { v, i in
                let economy = v.appearance.economy
                v.appearance = NGAppearance()
                v.appearance.economy = economy
                if i > 0 { v.appearance.style = i == 4 ? .matte : .glass }
                switch i {
                case 1: v.appearance.transparency = 85; v.appearance.blur = 42
                case 2: v.appearance.weather = .sakura; v.appearance.font = .rounded; v.appearance.accent = .rose
                case 3: v.appearance.weather = .snow; v.appearance.accent = .blue
                case 4: v.appearance.transparency = 18; v.appearance.blur = 88
                default: break
                }
            }
        case .help:
            NGPresentation.notice(self, title: "Как открыть меню", text: """
            В своём профиле или в Настройках быстро нажмите 10 раз на имя или аватар. Пауза в две секунды обнуляет счётчик.

            Значки, номер, звёзды и GRAM видны только на этом устройстве. Подарки и чеки из меню остаются здесь. Настоящие балансы, платежи и переписка не меняются.

            Чтобы вернуть значение Telegram, откройте нужную строку и выберите «Как в Telegram». Для погоды можно выбрать область и снизить расход энергии.
            """)
        case .reset:
            let alert = UIAlertController(title: "Сбросить настройки?", message: "Вернётся обычное оформление Telegram. Локальные подарки, суммы и история примеров для этого аккаунта будут очищены. Чаты и данные Telegram сохранятся.", preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "Отмена", style: .cancel))
            alert.addAction(UIAlertAction(title: "Сбросить", style: .destructive) { [weak self] _ in
                self?.change(refresh: true) { $0 = NGValues() }
            })
            present(alert, animated: true)
        default: break
        }
    }

    private func choose(_ heading: String, names: [String], apply: @escaping (inout NGValues, Int) -> Void) {
        let sheet = UIAlertController(title: heading, message: nil, preferredStyle: .actionSheet)
        for (index, label) in names.enumerated() {
            sheet.addAction(UIAlertAction(title: label, style: .default) { [weak self] _ in
                self?.change(refresh: true) { value in apply(&value, index) }
            })
        }
        sheet.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        sheet.popoverPresentationController?.sourceView = view
        sheet.popoverPresentationController?.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.midY, width: 1, height: 1)
        present(sheet, animated: true)
    }

    private func change(refresh: Bool = false, _ update: (inout NGValues) -> Void) {
        guard NGStore.shared.account == account else { return }
        if !NGStore.shared.update(account, update) {
            NGPresentation.notice(self, title: "Не сохранено", text: "Проверьте значение и повторите попытку.")
        }
        if refresh { style(); tableView.reloadData() }
    }

    private func edit(_ row: NGRow, invalid: String? = nil, raw: String? = nil) {
        let hint: String
        switch row {
        case .number: hint = "Введите 8 цифр после +888. Настоящий номер для входа останется прежним."
        case .gram: hint = "До шести знаков после запятой. Установите сумму и откройте «Деньги». Переводы останутся на этом устройстве."
        default: hint = "Задайте число или прибавьте к текущему. Изменения видны только вам."
        }
        let alert = UIAlertController(title: row.spec.label, message: invalid ?? hint, preferredStyle: .alert)
        alert.addTextField { [weak self] field in
            field.text = raw
            field.keyboardType = row == .gram ? .decimalPad : .numberPad
            field.placeholder = row == .number ? "1234 5678" : (row == .gram ? "1 250,000000" : "500 000")
            field.clearButtonMode = .whileEditing
            if row == .number && raw == nil { field.text = self?.value.phone.map { String($0.dropFirst(5)) } }
        }
        func add(_ name: String, increment: Bool) {
            alert.addAction(UIAlertAction(title: name, style: .default) { [weak self, weak alert] _ in
                guard let self, let input = alert?.textFields?.first?.text else { return }
                var error: String?
                self.change(refresh: true) { value in
                    if row == .number {
                        if let number = NGNumber.phone(input) { value.phone = number }
                        else { error = "Нужны восемь цифр после +888." }
                    } else if let parsed = NGNumber.parse(input, fraction: row == .gram) {
                        if row == .gram { value.gram = parsed }
                        else if !increment { value.stars = parsed }
                        else if !value.addStars(parsed, current: self.realStars) { error = "Сумма слишком велика." }
                    } else { error = "Проверьте формат и размер числа. " + hint }
                }
                if let error {
                    DispatchQueue.main.async { [weak self] in self?.edit(row, invalid: error, raw: input) }
                }
            })
        }
        add("Установить", increment: false)
        if row == .stars { add("Прибавить", increment: true) }
        if row == .gram, value.gram != nil, let openMoney {
            alert.addAction(UIAlertAction(title: "Открыть «Деньги»", style: .default) { [weak self] _ in
                guard let self, self.account == NGStore.shared.account else { return }
                openMoney(self)
            })
        }
        alert.addAction(UIAlertAction(title: "Как в Telegram", style: .default) { [weak self] _ in
            self?.change(refresh: true) {
                if row == .gram { $0.gram = nil }
                if row == .stars { $0.stars = nil }
                if row == .number { $0.phone = nil }
            }
        })
        alert.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        present(alert, animated: true)
    }
}

private final class NGTypographyController: UITableViewController {
    private let account: Int64
    init(account: Int64) {
        self.account = account
        super.init(style: .insetGrouped)
        title = "Оформление"
    }
    required init?(coder: NSCoder) { return nil }
    override func numberOfSections(in tableView: UITableView) -> Int { 3 }
    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        [NGStyle.allCases.count, NGFont.allCases.count, NGAccent.allCases.count][section]
    }
    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        ["Материал", "Шрифт", "Акцентный цвет"][section]
    }
    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = UITableViewCell(style: .default, reuseIdentifier: nil)
        let config = NGStore.shared.read(account).appearance
        var item = cell.defaultContentConfiguration()
        let selected: Bool
        switch indexPath.section {
        case 0:
            let style = NGStyle.allCases[indexPath.row]
            item.text = style.rawValue
            selected = style == config.style
        case 1:
            let font = NGFont.allCases[indexPath.row]
            item.text = font.rawValue
            item.textProperties.font = font.apply(.systemFont(ofSize: 17))
            selected = font == config.font
        default:
            let accent = NGAccent.allCases[indexPath.row]
            item.text = accent.rawValue
            item.image = UIImage(systemName: "circle.fill")
            item.imageProperties.tintColor = accent.color
            selected = accent == config.accent
        }
        cell.contentConfiguration = item
        cell.accessoryType = selected ? .checkmark : .none
        return cell
    }
    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        NGStore.shared.update(account) {
            switch indexPath.section {
            case 0: $0.appearance.style = NGStyle.allCases[indexPath.row]
            case 1: $0.appearance.font = NGFont.allCases[indexPath.row]
            default: $0.appearance.accent = NGAccent.allCases[indexPath.row]
            }
        }
        navigationController?.view.tintColor = NGStore.shared.read(account).appearance.accent.color
        tableView.reloadData()
    }
}
