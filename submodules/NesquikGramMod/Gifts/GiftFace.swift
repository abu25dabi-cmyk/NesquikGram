import UIKit
import TelegramCore
import TelegramPresentationData
import AccountContext
import ComponentFlow
import GiftItemComponent
import NesquikGramMod

/// Hosts Telegram's animated gift renderer with its real document and background.
/// UIPanGestureRecognizer, selection and accessibility stay on the outer cell.
final class NGGiftFace: UIControl {
    private var host = ComponentView<Empty>()
    private var paint: ((CGSize) -> Void)?
    private var rendered: CGSize = .zero

    override init(frame: CGRect) {
        super.init(frame: frame)
        isAccessibilityElement = true
        accessibilityTraits = [.button]
    }
    required init?(coder: NSCoder) { return nil }

    func display(_ context: AccountContext, item: StarGift, saved: NGGift? = nil, market: Bool = false,
                 hero: Bool = false, offer: Bool = false) {
        var caption = [item.ngTitle]
        if let number = item.ngNumber { caption.append(number) }
        if let price = item.ngPrice, market { caption.append(NGNumber.grouped(price) + " звёзд") }
        if saved?.hidden == true { caption.append("Скрыт") }
        if saved?.pinned == true { caption.append("Закреплён") }
        accessibilityLabel = caption.joined(separator: ", ")
        let subject: GiftItemComponent.Subject
        var ribbon: GiftItemComponent.Ribbon?
        switch item {
        case let .generic(gift):
            let onMarket = (gift.availability?.resale ?? 0) > 0
            let marketPrice = gift.availability?.minResaleStars.map { "# " + NGNumber.grouped($0) + "+" }
            let price = onMarket ? (marketPrice ?? "Посмотреть") : "# " + NGNumber.grouped(gift.price)
            subject = .starGift(gift: gift, price: market ? price : "")
            if market && onMarket {
                ribbon = .init(text: "маркет", color: .green)
            } else if market && (gift.soldOut != nil || gift.availability?.remains == 0) {
                ribbon = .init(text: "продан", color: .red)
            }
        case let .unique(gift):
            var color: GiftItemComponent.Ribbon.Color = .blue
            for case let .backdrop(_, _, inner, outer, _, _, _) in gift.attributes {
                color = .custom(outer, inner)
            }
            if !hero {
                ribbon = .init(text: "#\(gift.number)", font: .monospaced, color: color)
            }
            let price = offer ? (item.ngPrice.map { "# " + NGNumber.grouped($0) } ?? "Посмотреть") : nil
            subject = .uniqueGift(gift: gift, price: price)
        }
        prepare(context, subject: subject, ribbon: ribbon,
                mode: (market || offer) ? .generic : .profile, hidden: saved?.hidden == true, pinned: saved?.pinned == true)
    }

    func option(_ context: AccountContext, _ choice: NGOption) {
        accessibilityLabel = choice.name
        prepare(context, subject: .preview(attributes: [choice.attribute], rarity: nil), ribbon: nil,
                mode: .thumbnail, hidden: false, pinned: false)
    }

    private func prepare(_ context: AccountContext, subject: GiftItemComponent.Subject,
                         ribbon: GiftItemComponent.Ribbon?, mode: GiftItemComponent.Mode, hidden: Bool, pinned: Bool) {
        rendered = .zero
        paint = { [weak self] size in
            guard let self else { return }
            let theme = context.sharedContext.currentPresentationData.with { $0 }
            let component = GiftItemComponent(context: context, style: .glass, theme: theme.theme,
                strings: theme.strings, subject: subject, ribbon: ribbon, isHidden: hidden, isPinned: pinned,
                mode: mode, allowAnimations: !UIAccessibility.isReduceMotionEnabled)
            let used = self.host.update(transition: .immediate, component: AnyComponent(component), environment: {},
                                        containerSize: size)
            if let content = self.host.view {
                content.isUserInteractionEnabled = false
                content.accessibilityElementsHidden = true
                if content.superview !== self { self.addSubview(content) }
                content.frame = CGRect(x: (size.width - used.width) * 0.5, y: (size.height - used.height) * 0.5,
                                       width: used.width, height: used.height)
            }
        }
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.width > 0, bounds.height > 0, rendered != bounds.size else { return }
        rendered = bounds.size
        paint?(bounds.size)
    }

    func replay() {
        host.view?.removeFromSuperview()
        host = ComponentView<Empty>()
        rendered = .zero
        setNeedsLayout()
        layoutIfNeeded()
    }
}

final class NGGiftCell: UICollectionViewCell {
    let face = NGGiftFace(frame: .zero)
    override init(frame: CGRect) {
        super.init(frame: frame)
        contentView.addSubview(face)
        face.isUserInteractionEnabled = false
        face.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        face.frame = contentView.bounds
    }
    required init?(coder: NSCoder) { return nil }
    override var isHighlighted: Bool {
        didSet {
            if UIAccessibility.isReduceMotionEnabled { return }
            UIView.animate(withDuration: isHighlighted ? 0.11 : 0.19, delay: 0, options: [.allowUserInteraction, .beginFromCurrentState]) {
                self.face.transform = self.isHighlighted ? CGAffineTransform(scaleX: 0.955, y: 0.955) : .identity
            }
        }
    }
}

final class NGGrid: UICollectionView, UICollectionViewDelegateFlowLayout, UICollectionViewDataSource {
    struct Entry {
        let item: StarGift
        var saved: NGGift?
    }
    enum Layout { case gallery, catalog, market }
    private let appContext: AccountContext
    private let layout: Layout
    var entries: [Entry] = [] { didSet { reloadData() } }
    var selected: ((Entry) -> Void)?
    var loadMore: (() -> Void)?
    private var lastWidth: CGFloat = 0

    init(context: AccountContext, layout: Layout) {
        self.layout = layout
        self.appContext = context
        let flow = UICollectionViewFlowLayout()
        flow.minimumLineSpacing = 10
        flow.minimumInteritemSpacing = 10
        flow.sectionInset = UIEdgeInsets(top: 8, left: 16, bottom: 20, right: 16)
        super.init(frame: .zero, collectionViewLayout: flow)
        register(NGGiftCell.self, forCellWithReuseIdentifier: "gift")
        delegate = self
        dataSource = self
        keyboardDismissMode = .onDrag
        backgroundColor = .clear
        alwaysBounceVertical = true
        contentInsetAdjustmentBehavior = .never
    }
    required init?(coder: NSCoder) { return nil }

    override func layoutSubviews() {
        if bounds.width != lastWidth {
            lastWidth = bounds.width
            collectionViewLayout.invalidateLayout()
        }
        super.layoutSubviews()
    }

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int { entries.count }

    func collectionView(_ collectionView: UICollectionView, layout collectionViewLayout: UICollectionViewLayout,
                        sizeForItemAt indexPath: IndexPath) -> CGSize {
        let columns = max(3, floor((bounds.width - 22) / 135))
        let side = max(1, floor((bounds.width - 32 - (columns - 1) * 10) / columns))
        return CGSize(width: side, height: layout == .gallery ? side : 154)
    }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = dequeueReusableCell(withReuseIdentifier: "gift", for: indexPath) as! NGGiftCell
        let entry = entries[indexPath.item]
        cell.face.display(appContext, item: entry.item, saved: entry.saved, market: layout == .catalog, offer: layout == .market)
        return cell
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        deselectItem(at: indexPath, animated: false)
        guard entries.indices.contains(indexPath.item) else { return }
        selected?(entries[indexPath.item])
    }

    func collectionView(_ collectionView: UICollectionView, willDisplay cell: UICollectionViewCell, forItemAt indexPath: IndexPath) {
        if indexPath.item >= entries.count - 6 { loadMore?() }
    }

    func empty(_ text: String?) {
        guard entries.isEmpty, let text else { backgroundView = nil; return }
        let label = UILabel()
        label.textColor = .secondaryLabel
        label.textAlignment = .center
        label.numberOfLines = 0
        label.text = text
        label.font = .systemFont(ofSize: 15)
        backgroundView = label
    }
}
