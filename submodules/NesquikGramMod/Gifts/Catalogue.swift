import UIKit
import AccountContext
import TelegramCore
import SwiftSignalKit
import NesquikGramMod

typealias NGAttribute = StarGift.UniqueGift.Attribute

enum NGKind: Int, CaseIterable {
    case model, backdrop, pattern
    var name: String {
        switch self {
        case .model: return "Модель"
        case .backdrop: return "Фон"
        case .pattern: return "Узор"
        }
    }
}

struct NGOption {
    let kind: NGKind
    let name: String
    let rarity: NGAttribute.Rarity
    let key: ResaleGiftsContext.Attribute
    let attribute: NGAttribute

    init?(_ attribute: NGAttribute) {
        self.attribute = attribute
        switch attribute {
        case let .model(name, file, rarity, _):
            self.kind = .model; self.key = .model(file.fileId.id)
            self.name = name; self.rarity = rarity
        case let .pattern(name, file, rarity):
            self.kind = .pattern; self.key = .pattern(file.fileId.id)
            self.name = name; self.rarity = rarity
        case let .backdrop(name, id, _, _, _, _, rarity):
            self.kind = .backdrop; self.key = .backdrop(id)
            self.name = name; self.rarity = rarity
        default:
            return nil
        }
    }

    var frequency: String {
        switch rarity {
        case let .permille(x) where x > 0:
            return x % 10 == 0 ? "\(x / 10)%" : "\(x / 10),\(x % 10)%"
        case .rare: return "Редкий"
        case .epic: return "Эпический"
        case .legendary: return "Легендарный"
        case .uncommon: return "Необычный"
        default: return ""
        }
    }
}

extension NGGift {
    var ngStarGift: StarGift? { try? JSONDecoder().decode(StarGift.self, from: data) }
}

extension StarGift {
    var ngTitle: String {
        switch self {
        case let .generic(gift): return gift.title ?? "Подарок"
        case let .unique(gift): return gift.title
        }
    }

    var ngNumber: String? {
        if case let .unique(gift) = self { return "#" + NGNumber.grouped(Int64(gift.number)) }
        return nil
    }

    var ngPrice: Int64? {
        switch self {
        case let .generic(gift): return gift.availability?.minResaleStars ?? gift.price
        case let .unique(gift): return gift.resellAmounts?.first(where: { $0.currency == .stars })?.amount.value
        }
    }

    var ngAttributes: [NGOption] {
        if case let .unique(gift) = self { return gift.attributes.compactMap(NGOption.init) }
        return []
    }

    var ngIsCollectible: Bool {
        switch self {
        case let .generic(gift): return gift.upgradeStars != nil || gift.availability != nil || gift.upgradeVariantsCount != nil
        case .unique: return true
        }
    }

    // Keep only the public visual attributes of an example. No owner, listing,
    // message, original inscription, address, transfer reference or public slug.
    static func ngItem(id: Int64, title: String, number: Int32, attributes: [NGAttribute],
                       availability: StarGift.UniqueGift.Availability) -> StarGift {
        let media = attributes.compactMap(NGOption.init).map(\.attribute)
        return .unique(StarGift.UniqueGift(id: 0, giftId: id, title: title, number: number, slug: "",
            owner: nil, attributes: media, availability: availability, giftAddress: nil,
            resellAmounts: nil, resellForTonOnly: false, releasedBy: nil, valueAmount: nil, valueCurrency: nil,
            valueUsdAmount: nil, flags: [], themePeerId: nil, peerColor: nil, hostPeerId: nil,
            minOfferStars: nil, craftChancePermille: nil))
    }

    func ngSnapshot() -> NGGift? {
        let item: StarGift
        switch self {
        case .generic: item = self
        case let .unique(gift):
            item = .ngItem(id: gift.giftId, title: gift.title, number: gift.number, attributes: gift.attributes, availability: gift.availability)
        }
        guard let data = try? JSONEncoder().encode(item), (try? JSONDecoder().decode(StarGift.self, from: data)) != nil else { return nil }
        return NGGift(data: data)
    }
}

/// Public catalogue, listing and preview readers only. Selection never enters
/// GiftOptionsScreen, a payment form or ProfileGiftsContext's mutation paths.
final class NGSeries {
    let base: StarGift.Gift
    let listings: ResaleGiftsContext
    private let requests = DisposableSet()
    private(set) var options: [NGKind: [NGOption]] = [:]
    private(set) var counts: [ResaleGiftsContext.Attribute: Int32] = [:]
    private(set) var items: [StarGift] = []
    private(set) var modelName: String?
    private(set) var count: Int32?
    private(set) var canLoad = false
    private(set) var busy = true
    private(set) var availability: StarGift.UniqueGift.Availability?
    private var known: Set<ResaleGiftsContext.Attribute> = []
    private var previewRequested = false
    private let context: AccountContext
    var onUpdate: (() -> Void)?

    init(context: AccountContext, gift: StarGift.Gift) {
        self.base = gift
        self.context = context
        self.listings = ResaleGiftsContext(account: context.account, giftId: gift.id, forCrafting: false)
    }

    func start() {
        requests.add((listings.state |> deliverOnMainQueue).start(next: { [weak self] result in
            guard let self else { return }
            self.items = result.gifts
            self.count = result.count
            if !result.attributeCount.isEmpty { self.counts = result.attributeCount }
            if case let .ready(canLoadMore, _) = result.dataState {
                self.canLoad = canLoadMore
                self.busy = false
            } else {
                self.canLoad = false
                self.busy = true
            }
            self.merge(result.attributes)
            for case let .unique(gift) in self.items {
                if self.availability == nil { self.availability = gift.availability }
                self.modelName = gift.title
                self.merge(gift.attributes)
            }
            self.onUpdate?()
        }))
        requests.add((context.engine.payments.getStarGiftUpgradeAttributes(giftId: base.id)
            |> deliverOnMainQueue).start(next: { [weak self] attributes in
                guard let self else { return }
                self.merge(attributes ?? [])
                self.onUpdate?()
                if !self.isComplete && !self.previewRequested {
                    self.previewRequested = true
                    self.requests.add((self.context.engine.payments.starGiftUpgradePreview(giftId: self.base.id)
                        |> deliverOnMainQueue).start(next: { [weak self] preview in
                            self?.merge(preview?.attributes ?? [])
                            self?.onUpdate?()
                        }))
                }
            }))
    }

    var isComplete: Bool { NGKind.allCases.allSatisfy { options[$0]?.isEmpty == false } }

    private func merge(_ attributes: [NGAttribute]) {
        for attr in attributes {
            guard let option = NGOption(attr), known.insert(option.key).inserted else { continue }
            options[option.kind, default: []].append(option)
        }
    }

    var title: String { base.title ?? modelName ?? "Коллекция" }

    func make(selection: [NGKind: NGOption], number: Int32) -> StarGift? {
        let attributes = NGKind.allCases.compactMap { selection[$0]?.attribute }
        guard attributes.count == NGKind.allCases.count, number > 0 else { return nil }
        let total = base.availability?.total ?? 0
        let remaining = base.availability?.remains ?? 0
        let info = availability ?? .init(issued: max(0, total - remaining), total: total)
        return StarGift.ngItem(id: base.id, title: title, number: number, attributes: attributes, availability: info)
    }

    deinit { requests.dispose() }
}
