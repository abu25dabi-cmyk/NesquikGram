import UIKit
import AccountContext
import TelegramCore
import SwiftSignalKit
import NesquikGramMod
import NesquikGramContacts

public enum NGGiftLibrary {
    public static func open(context: AccountContext, from owner: UIViewController) {
        let v = NGGalleryController(context: context)
        owner.navigationController?.pushViewController(v, animated: true)
    }

    public static func present(context: AccountContext, from view: UIView) {
        let v = NGGalleryController(context: context)
        NGPresentation.show(v, from: view)
    }
}

func ngPill(_ title: String, primary: Bool = false) -> UIButton {
    var style = primary ? UIButton.Configuration.filled() : UIButton.Configuration.tinted()
    style.title = title
    style.cornerStyle = .capsule
    style.baseBackgroundColor = primary ? NGStore.shared.appearance.accent.color : .secondaryLabel
    style.baseForegroundColor = primary ? .white : .label
    style.contentInsets = NSDirectionalEdgeInsets(top: 9, leading: 13, bottom: 9, trailing: 13)
    style.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
        var outgoing = incoming
        outgoing.font = UIFont.systemFont(ofSize: primary ? 16.5 : 14, weight: .semibold)
        return outgoing
    }
    let button = UIButton(configuration: style)
    button.titleLabel?.adjustsFontSizeToFitWidth = true
    button.titleLabel?.minimumScaleFactor = 0.8
    return button
}

class NGGridController: UIViewController {
    let context: AccountContext
    let grid: NGGrid
    let filters = UIStackView()
    let rail = UIScrollView()
    var cta: UIButton?
    var filterHeight: CGFloat = 48
    var extraHeader: UIView?
    var account: Int64 { context.account.id.int64 }
    var data: NGValues { NGStore.shared.read(account) }
    private var observation: NGObservation?

    init(context: AccountContext, layout: NGGrid.Layout) {
        self.context = context
        self.grid = NGGrid(context: context, layout: layout)
        super.init(nibName: nil, bundle: nil)
        navigationItem.backButtonTitle = "Назад"
    }
    required init?(coder: NSCoder) { return nil }

    override func viewDidLoad() {
        super.viewDidLoad()
        if navigationController?.viewControllers.first === self {
            navigationItem.leftBarButtonItem = UIBarButtonItem(barButtonSystemItem: .close, target: self, action: #selector(close))
        }
        view.backgroundColor = .systemBackground
        view.addSubview(grid)
        view.addSubview(rail)
        rail.showsHorizontalScrollIndicator = false
        rail.contentInsetAdjustmentBehavior = .never
        filters.spacing = 7
        filters.alignment = .center
        rail.addSubview(filters)
        grid.selected = { [weak self] entry in self?.select(entry) }
        observation = NGObservation(NGStore.accountChanged) { [weak self] _ in
            guard let self, self.account != NGStore.shared.account else { return }
            self.navigationController?.dismiss(animated: false)
        }
    }

    func bottom(_ title: String, action: @escaping () -> Void) {
        let button = ngPill(title, primary: true)
        button.addAction(UIAction { _ in action() }, for: .touchUpInside)
        button.layer.shadowColor = UIColor.black.cgColor
        button.layer.shadowOpacity = 0.16
        button.layer.shadowRadius = 14
        button.layer.shadowOffset = .zero
        view.addSubview(button)
        cta = button
    }

    func select(_ entry: NGGrid.Entry) {}

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let safe = view.safeAreaLayoutGuide.layoutFrame
        let headerHeight = extraHeader?.bounds.height ?? 0
        if let header = extraHeader { header.frame = CGRect(x: safe.minX, y: safe.minY, width: safe.width, height: headerHeight) }
        rail.frame = CGRect(x: safe.minX, y: safe.minY + headerHeight, width: safe.width, height: filterHeight)
        let size = filters.systemLayoutSizeFitting(UIView.layoutFittingCompressedSize)
        filters.frame = CGRect(x: max(16, floor((safe.width - size.width) / 2)), y: 0, width: size.width, height: filterHeight)
        rail.contentSize = CGSize(width: filters.frame.maxX + 16, height: filterHeight)
        grid.frame = CGRect(x: safe.minX, y: rail.frame.maxY + 2, width: safe.width, height: max(1, view.bounds.height - rail.frame.maxY - 2))
        let ctaWidth = max(1, min(440, safe.width - 46))
        cta?.frame = CGRect(x: safe.midX - ctaWidth / 2, y: safe.maxY - 62, width: ctaWidth, height: 52)
        grid.contentInset.bottom = view.safeAreaInsets.bottom + (cta == nil ? 0 : 64)
    }

    func show(_ options: [String], selected: Int, choose: @escaping (Int) -> Void) {
        filters.arrangedSubviews.forEach { $0.removeFromSuperview() }
        for (index, title) in options.enumerated() {
            let item = ngPill(title)
            if index != selected { item.configuration?.baseBackgroundColor = .clear }
            else { item.accessibilityTraits.insert(.selected) }
            item.addAction(UIAction { _ in choose(index) }, for: .touchUpInside)
            filters.addArrangedSubview(item)
        }
        view.setNeedsLayout()
    }

    @objc private func close() { dismiss(animated: true) }
}

final class NGGalleryController: NGGridController {
    private var filter = 0

    init(context: AccountContext) {
        super.init(context: context, layout: .gallery)
        title = "Подарки и NFT"
    }
    required init?(coder: NSCoder) { return nil }

    override func viewDidLoad() {
        super.viewDidLoad()
        let more = UIBarButtonItem(image: UIImage(systemName: "ellipsis.circle"), menu: UIMenu(children: []))
        navigationItem.rightBarButtonItem = more
        bottom("Добавить подарок") { [weak self] in
            guard let self else { return }
            self.navigationController?.pushViewController(NGCatalogueController(context: self.context), animated: true)
        }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        refresh()
    }

    private func refresh() {
        let settings = self.data
        navigationItem.rightBarButtonItem?.menu = UIMenu(children: [
            UIAction(title: "Показывать в профиле", image: UIImage(systemName: "person.crop.circle"),
                     state: settings.giftPaneEnabled ? .on : .off) { [weak self] _ in
                guard let self else { return }
                NGStore.shared.update(self.account) { $0.giftPaneEnabled.toggle() }
                self.refresh()
            }
        ])
        show(["Все подарки", "В профиле", "Закреплены", "Скрытые"], selected: filter) { [weak self] index in
            self?.filter = index
            self?.refresh()
        }
        let gifts: [NGGift]
        switch filter {
        case 1: gifts = settings.publicGifts
        case 2: gifts = settings.publicGifts.filter(\.pinned)
        case 3: gifts = settings.gifts.filter(\.hidden)
        default: gifts = settings.publicGifts + settings.gifts.filter(\.hidden)
        }
        grid.entries = gifts.compactMap { saved in
            guard let item = saved.ngStarGift else { return nil }
            return NGGrid.Entry(item: item, saved: saved)
        }
        grid.empty(settings.gifts.isEmpty ? "Здесь появятся подарки,\nкоторые вы добавите на этом устройстве." : "В этом разделе пока пусто")
    }

    override func select(_ entry: NGGrid.Entry) {
        navigationController?.pushViewController(NGDetail(context: context, entry: entry), animated: true)
    }
}

final class NGCatalogueController: NGGridController, UISearchResultsUpdating {
    private var source: [StarGift] = []
    private var filter = 0
    private var loading = true
    private let requests = DisposableSet()
    private let search = UISearchController(searchResultsController: nil)

    init(context: AccountContext) {
        super.init(context: context, layout: .catalog)
        title = "Купить подарок"
    }
    required init?(coder: NSCoder) { return nil }

    override func viewDidLoad() {
        super.viewDidLoad()
        definesPresentationContext = true
        search.searchResultsUpdater = self
        search.obscuresBackgroundDuringPresentation = false
        search.searchBar.placeholder = "Название коллекции"
        navigationItem.searchController = search
        navigationItem.hidesSearchBarWhenScrolling = true
        grid.empty("Загружаем подарки Telegram…")
        requests.add((context.engine.payments.cachedStarGifts() |> deliverOnMainQueue).start(next: { [weak self] gifts in
            guard let self, let gifts else { return }
            self.loading = false
            self.source = gifts
            self.refresh()
        }))
        requests.add(context.engine.payments.keepStarGiftsUpdated().start())
        DispatchQueue.main.asyncAfter(deadline: .now() + 12) { [weak self] in
            guard let self, self.loading else { return }
            self.loading = false
            self.refresh()
        }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        let balance = data.stars ?? context.starsContext?.currentState?.balance.value ?? 0
        let label = UILabel()
        label.numberOfLines = 2
        label.textAlignment = .right
        label.font = .systemFont(ofSize: 12, weight: .semibold)
        label.text = "Локально\n⭐️ " + NGNumber.grouped(balance)
        label.adjustsFontSizeToFitWidth = true
        label.minimumScaleFactor = 0.6
        label.frame = CGRect(x: 0, y: 0, width: 88, height: 40)
        navigationItem.rightBarButtonItem = UIBarButtonItem(customView: label)
        refresh()
    }

    func updateSearchResults(for searchController: UISearchController) { refresh() }

    private func refresh() {
        show(["Все", "Коллекционные", "Обычные"], selected: filter) { [weak self] index in
            self?.filter = index
            self?.refresh()
            self?.grid.setContentOffset(.zero, animated: false)
        }
        let term = (search.searchBar.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        grid.entries = source.compactMap { item in
            if (filter == 1 && !item.ngIsCollectible) || (filter == 2 && item.ngIsCollectible) { return nil }
            guard term.isEmpty || item.ngTitle.localizedStandardContains(term) else { return nil }
            return NGGrid.Entry(item: item)
        }
        grid.empty(loading ? "Загружаем подарки Telegram…" : (source.isEmpty ? "Каталог пока недоступен.\nПроверьте подключение и откройте его снова." : "Ничего не найдено"))
    }

    override func select(_ entry: NGGrid.Entry) {
        search.isActive = false
        if entry.item.ngIsCollectible, case let .generic(gift) = entry.item {
            navigationController?.pushViewController(NGMarket(context: context, base: gift), animated: true)
        } else {
            navigationController?.pushViewController(NGDetail(context: context, entry: entry), animated: true)
        }
    }

    deinit { requests.dispose() }
}
