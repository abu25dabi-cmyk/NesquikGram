import UIKit
import TelegramCore
import AccountContext
import NesquikGramMod

public extension NGGiftLibrary {
    // A view model for the native icon layer. Kept outside the engine and its
    // mutable collection. The independent UUID is also used for VoiceOver taps.
    static func cover(_ settings: NGValues?) -> [(UUID, ProfileGiftsContext.State.StarGift)] {
        guard let settings, settings.giftPaneEnabled else { return [] }
        return settings.publicGifts.filter(\.pinned).prefix(12).compactMap { saved in
            guard let item = saved.ngStarGift else { return nil }
            let display = ProfileGiftsContext.State.StarGift(
                gift: item, reference: nil, fromPeer: nil, date: 0, text: nil, entities: nil,
                nameHidden: true, savedToProfile: true, pinnedToTop: true, convertStars: nil,
                canUpgrade: false, canExportDate: nil, upgradeStars: nil, transferStars: nil,
                canTransferDate: nil, canResaleDate: nil, collectionIds: nil, prepaidUpgradeHash: nil,
                upgradeSeparate: false, dropOriginalDetailsStars: nil, number: nil, isRefunded: false, canCraftAt: nil)
            return (saved.id, display)
        }
    }

    static func show(_ id: UUID, context: AccountContext, from source: UIView) {
        let account = context.account.id.int64
        guard NGStore.shared.account == account, let saved = NGStore.shared.read(account).publicGifts.first(where: { $0.id == id }),
              let item = saved.ngStarGift else { return }
        let controller = NGDetail(context: context, entry: NGGrid.Entry(item: item, saved: saved))
        NGPresentation.show(controller, from: source)
    }
}

/// Render visible local rows above the native list. The native list keeps its
/// own hit testing, references, pagination, collections and reordering rules.
public final class NGProfileGiftRows: UIView {
    private let context: AccountContext
    private var cells: [UUID: NGGiftFace] = [:]
    private var observation: NGObservation?
    private var gifts: [NGGift] = []
    private let title = UIButton(type: .system)
    public var onUpdate: (() -> Void)?

    public init(context: AccountContext) {
        self.context = context
        super.init(frame: .zero)
        title.setTitle("Мои подарки  ›", for: .normal)
        title.contentHorizontalAlignment = .leading
        title.titleLabel?.font = .systemFont(ofSize: 15, weight: .semibold)
        title.setTitleColor(.secondaryLabel, for: .normal)
        title.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            NGGiftLibrary.present(context: self.context, from: self)
        }, for: .touchUpInside)
        addSubview(title)
        read()
        observation = NGObservation { [weak self] note in
            guard let self, note.userInfo?["id"] as? Int64 == self.context.account.id.int64,
                  note.userInfo?["gifts"] as? Bool == true else { return }
            self.read()
            self.onUpdate?()
        }
    }
    required init?(coder: NSCoder) { return nil }

    private func read() {
        let values = NGStore.shared.read(context.account.id.int64)
        let next = values.giftPaneEnabled ? values.publicGifts : []
        let byId = Dictionary(next.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        for item in gifts where byId[item.id] != item {
            cells.removeValue(forKey: item.id)?.removeFromSuperview()
        }
        gifts = next
    }

    public func place(top: CGFloat, width: CGFloat, inset: CGFloat, visible: CGRect, enabled: Bool) -> CGFloat {
        isHidden = !enabled || gifts.isEmpty
        if isHidden {
            for face in cells.values { face.removeFromSuperview() }
            cells.removeAll()
            return 0
        }
        let left = inset + 16
        let gap: CGFloat = 10
        let columns = max(3, Int(floor((width - 2 * left + gap) / 135)))
        let side = max(1, floor((width - left * 2 - gap * CGFloat(columns - 1)) / CGFloat(columns)))
        let rows = (gifts.count + columns - 1) / columns
        let height = CGFloat(rows) * (side + gap) + 35
        frame = CGRect(x: 0, y: top, width: width, height: height)
        title.frame = CGRect(x: left, y: 0, width: max(0, width - left * 2), height: 34)
        let active = visible.offsetBy(dx: 0, dy: -top).insetBy(dx: 0, dy: -side)
        var needed: Set<UUID> = []
        let start = max(0, Int(floor((active.minY - 35) / (side + gap)))) * columns
        let end = min(gifts.count, max(start, Int(ceil((active.maxY - 35) / (side + gap))) * columns))
        if start < end {
            for index in start ..< end {
                let saved = gifts[index]
                let rect = CGRect(x: left + CGFloat(index % columns) * (side + gap),
                                  y: 35 + CGFloat(index / columns) * (side + gap), width: side, height: side)
                needed.insert(saved.id)
                if let face = cells[saved.id] {
                    face.frame = rect
                } else if let gift = saved.ngStarGift {
                    let face = NGGiftFace(frame: rect)
                    face.display(context, item: gift, saved: saved)
                    face.addAction(UIAction { [weak self] _ in
                        guard let self else { return }
                        NGGiftLibrary.show(saved.id, context: self.context, from: self)
                    }, for: .touchUpInside)
                    cells[saved.id] = face
                    addSubview(face)
                }
            }
        }
        for id in Array(cells.keys) where !needed.contains(id) {
            cells.removeValue(forKey: id)?.removeFromSuperview()
        }
        return height
    }
}
