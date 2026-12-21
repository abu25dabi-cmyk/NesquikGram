import UIKit
import TelegramCore
import AccountContext
import NesquikGramMod

private typealias Key = ResaleGiftsContext.Attribute

final class NGMarket: NGGridController {
    private let series: NGSeries
    private var selectedKeys: [NGKind: Set<Key>] = [:]
    private var sorting: ResaleGiftsContext.Sorting = .value
    private var buttons: [NGKind: UIButton] = [:]
    private var titleStack = UIStackView()
    private let name = UILabel()
    private let count = UILabel()
    private var paginating = false
    private var previousItems: [StarGift] = []

    init(context: AccountContext, base: StarGift.Gift) {
        self.series = NGSeries(context: context, gift: base)
        super.init(context: context, layout: .market)
    }
    required init?(coder: NSCoder) { return nil }

    override func viewDidLoad() {
        super.viewDidLoad()
        name.font = .systemFont(ofSize: 17, weight: .semibold)
        name.adjustsFontSizeToFitWidth = true
        name.minimumScaleFactor = 0.72
        count.font = .systemFont(ofSize: 12.5)
        count.textColor = .secondaryLabel
        titleStack.axis = .vertical
        titleStack.alignment = .center
        titleStack.addArrangedSubview(name)
        titleStack.addArrangedSubview(count)
        navigationItem.titleView = titleStack
        navigationItem.rightBarButtonItem = UIBarButtonItem(image: UIImage(systemName: "plus"), style: .plain, target: self, action: #selector(original))
        navigationItem.rightBarButtonItem?.accessibilityLabel = "Добавить исходный подарок"
        let sort = ngPill("Цена ↑")
        sort.menu = UIMenu(children: [("Цена ↑", ResaleGiftsContext.Sorting.value), ("Номер", .number), ("Дата", .date)].map { title, value in
            UIAction(title: title) { [weak self, weak sort] _ in
                guard let self else { return }
                self.sorting = value
                sort?.configuration?.title = title
                self.series.listings.updateSorting(value)
                self.grid.setContentOffset(.zero, animated: false)
                self.view.setNeedsLayout()
            }
        })
        sort.showsMenuAsPrimaryAction = true
        filters.addArrangedSubview(sort)
        for kind in NGKind.allCases {
            let item = ngPill(kind.name)
            item.configuration?.image = UIImage(systemName: "chevron.up.chevron.down", withConfiguration: UIImage.SymbolConfiguration(pointSize: 10, weight: .semibold))
            item.configuration?.imagePlacement = .trailing
            item.configuration?.imagePadding = 5
            item.addAction(UIAction { [weak self, weak item] _ in
                guard let item else { return }
                self?.filter(kind, from: item)
            }, for: .touchUpInside)
            filters.addArrangedSubview(item)
            buttons[kind] = item
        }
        bottom("Выбрать модель и номер") { [weak self] in self?.customize(nil) }
        grid.loadMore = { [weak self] in
            guard let self, self.series.canLoad, !self.paginating else { return }
            self.paginating = true
            self.series.listings.loadMore()
        }
        series.onUpdate = { [weak self] in self?.reload() }
        reload()
        series.start()
    }

    private func reload() {
        name.text = series.title
        count.text = series.count.map { "Предложений · " + NGNumber.grouped(Int64($0)) } ?? "Коллекция Telegram"
        titleStack.sizeToFit()
        if previousItems != series.items {
            previousItems = series.items
            grid.entries = previousItems.map { NGGrid.Entry(item: $0) }
        }
        if !series.busy { paginating = false }
        let noVariants = !series.isComplete && selectedKeys.isEmpty
        let absent = noVariants ? "Нет данных о вариантах.\nМожно добавить исходный подарок." : "Нет подходящих предложений.\nИзмените фильтры или соберите свой вариант."
        grid.empty(series.busy ? "Загрузка…" : absent)
        for (kind, button) in buttons {
            let active = selectedKeys[kind] != nil
            button.isEnabled = series.options[kind]?.isEmpty == false
            button.configuration?.baseForegroundColor = active ? NGStore.shared.appearance.accent.color : .label
            button.configuration?.baseBackgroundColor = active ? NGStore.shared.appearance.accent.color : .secondaryLabel
        }
        cta?.configuration?.title = noVariants && !series.busy ? "Добавить исходный подарок" : "Выбрать модель и номер"
        cta?.isEnabled = series.isComplete || !series.busy
    }

    @objc private func original() {
        navigationController?.pushViewController(NGDetail(context: context, entry: NGGrid.Entry(item: .generic(series.base))), animated: true)
    }

    override func select(_ entry: NGGrid.Entry) { customize(entry.item) }

    private func customize(_ item: StarGift?) {
        guard series.isComplete else {
            if let item { navigationController?.pushViewController(NGDetail(context: context, entry: NGGrid.Entry(item: item)), animated: true) }
            else { original() }
            return
        }
        var initial: [NGKind: NGOption] = [:]
        for kind in NGKind.allCases {
            let picked = selectedKeys[kind]
            initial[kind] = item?.ngAttributes.first(where: { $0.kind == kind }) ??
                series.options[kind]?.first(where: { option in picked?.contains(option.key) ?? true }) ??
                series.options[kind]?.first
        }
        var number: Int32 = 1
        if let item, case let .unique(gift) = item { number = gift.number }
        let v = NGDesigner(context: context, series: series, selection: initial, number: number, price: item?.ngPrice)
        navigationController?.pushViewController(v, animated: true)
    }

    private func filter(_ kind: NGKind, from button: UIButton) {
        let options = (series.options[kind] ?? []).sorted {
            let lhs = series.counts[$0.key] ?? 0
            let rhs = series.counts[$1.key] ?? 0
            return lhs == rhs ? $0.name < $1.name : lhs > rhs
        }
        let v = NGOptionPicker(context: context, kind: kind, options: options, counts: series.counts,
                               selected: selectedKeys[kind] ?? Set(options.map(\.key))) { [weak self] selection in
            guard let self else { return }
            self.selectedKeys[kind] = selection.count == options.count ? nil : selection
            let keys = NGKind.allCases.flatMap { self.selectedKeys[$0].map(Array.init) ?? [] }
            self.series.listings.updateFilterAttributes(keys)
            self.grid.setContentOffset(.zero, animated: false)
            self.reload()
        }
        let nav = UINavigationController(rootViewController: v)
        nav.modalPresentationStyle = .popover
        nav.preferredContentSize = CGSize(width: 350, height: 465)
        nav.popoverPresentationController?.sourceView = button
        nav.popoverPresentationController?.sourceRect = button.bounds
        if let sheet = nav.popoverPresentationController?.adaptiveSheetPresentationController {
            sheet.detents = [.medium(), .large()]
            sheet.prefersGrabberVisible = true
            sheet.preferredCornerRadius = 28
        }
        present(nav, animated: true)
    }
}

final class NGOptionPicker: UITableViewController, UISearchResultsUpdating {
    private let context: AccountContext
    private let options: [NGOption]
    private let counts: [ResaleGiftsContext.Attribute: Int32]
    private var visible: [NGOption]
    private var selection: Set<ResaleGiftsContext.Attribute>
    private let done: (Set<ResaleGiftsContext.Attribute>) -> Void
    private let single: Bool
    private let search = UISearchController(searchResultsController: nil)

    init(context: AccountContext, kind: NGKind, options: [NGOption],
         counts: [ResaleGiftsContext.Attribute: Int32], selected: Set<ResaleGiftsContext.Attribute>, single: Bool = false,
         done: @escaping (Set<ResaleGiftsContext.Attribute>) -> Void) {
        self.context = context
        self.options = options
        self.visible = options
        self.counts = counts
        self.selection = selected
        self.done = done
        self.single = single
        super.init(style: .plain)
        title = kind.name
    }
    required init?(coder: NSCoder) { return nil }

    override func viewDidLoad() {
        super.viewDidLoad()
        tableView.backgroundColor = .clear
        tableView.backgroundView = UIVisualEffectView(effect: UIBlurEffect(style: .systemMaterial))
        tableView.separatorStyle = .none
        tableView.rowHeight = 48
        tableView.keyboardDismissMode = .onDrag
        definesPresentationContext = true
        search.obscuresBackgroundDuringPresentation = false
        search.searchResultsUpdater = self
        search.searchBar.placeholder = "Поиск"
        navigationItem.searchController = search
        navigationItem.hidesSearchBarWhenScrolling = false
        if !single {
            navigationItem.leftBarButtonItem = UIBarButtonItem(title: "Все", style: .plain, target: self, action: #selector(all))
            navigationItem.rightBarButtonItem = UIBarButtonItem(title: "Готово", style: .done, target: self, action: #selector(apply))
        }
    }

    @objc private func all() {
        selection = Set(options.map(\.key))
        tableView.reloadData()
    }

    @objc private func apply() {
        search.isActive = false
        done(selection)
        dismiss(animated: true)
    }

    func updateSearchResults(for searchController: UISearchController) {
        let text = searchController.searchBar.text ?? ""
        visible = text.isEmpty ? options : options.filter { $0.name.localizedStandardContains(text) }
        tableView.reloadData()
    }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { visible.count }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "option") ?? UITableViewCell(style: .value1, reuseIdentifier: "option")
        cell.backgroundColor = .clear
        let value = visible[indexPath.row]
        let preview: NGGiftFace
        if let view = cell.contentView.viewWithTag(33) as? NGGiftFace {
            preview = view
        } else {
            preview = NGGiftFace(frame: CGRect(x: 14, y: 7, width: 34, height: 34))
            preview.tag = 33
            preview.isUserInteractionEnabled = false
            cell.contentView.addSubview(preview)
        }
        preview.option(context, value)
        cell.indentationLevel = 1
        cell.indentationWidth = 42
        cell.textLabel?.text = value.name
        cell.textLabel?.adjustsFontSizeToFitWidth = true
        cell.textLabel?.minimumScaleFactor = 0.7
        cell.detailTextLabel?.text = single ? value.frequency : (counts[value.key].map { "\( $0 )" } ?? value.frequency)
        cell.detailTextLabel?.font = .systemFont(ofSize: 15, weight: .semibold)
        cell.accessoryType = selection.contains(value.key) ? .checkmark : .none
        return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        let option = visible[indexPath.row]
        tableView.deselectRow(at: indexPath, animated: true)
        if single {
            search.isActive = false
            done([option.key])
            navigationController?.popViewController(animated: true)
        } else {
            if selection.contains(option.key) {
                if selection.count == 1 { all() } else { selection.remove(option.key) }
            } else {
                selection.insert(option.key)
            }
            tableView.reloadData()
        }
    }
}
