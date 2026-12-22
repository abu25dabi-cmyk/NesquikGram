import Foundation

public enum NGWeather: String, Codable, CaseIterable {
    case off = "Выкл", snow = "Снег", rain = "Дождь", storm = "Гроза", autumn = "Осень", sakura = "Сакура"
}

public enum NGArea: String, Codable, CaseIterable {
    case everywhere = "Везде", chat = "Чаты", profile = "Профиль"
}

public enum NGFont: String, Codable, CaseIterable {
    case system = "Системный", rounded = "Скруглённый", serif = "С засечками", mono = "Моноширинный"
}

public enum NGStyle: String, Codable, CaseIterable {
    case system = "Telegram", glass = "Liquid Glass", matte = "Матовый"
}

public enum NGAccent: String, Codable, CaseIterable {
    case telegram = "Telegram", blue = "Синий", violet = "Фиолетовый", rose = "Розовый", mint = "Мятный", orange = "Оранжевый"
}

public struct NGAppearance: Codable, Equatable {
    public var style: NGStyle = .system
    public var transparency: Int = 75
    public var blur: Int = 50
    public var font: NGFont = .system
    public var accent: NGAccent = .telegram
    public var weather: NGWeather = .off
    public var density: Int = 40
    public var speed: Int = 45
    public var area: NGArea = .everywhere
    public var economy: Bool = true

    public init() {}

    public func powerScale(lowPower: Bool, reducedMotion: Bool) -> Double {
        let factor = lowPower ? 0.3 : (economy ? 0.74 : 1.0)
        return reducedMotion ? factor * 0.45 : factor
    }
}

public enum NGNumber {
    // Decimal values stay in micro-units all the way to and from the keypad.
    public static let unit: Int64 = 1_000_000

    public static func parse(_ raw: String, fraction: Bool = false) -> Int64? {
        let value = raw.filter { !$0.isWhitespace }.replacingOccurrences(of: ",", with: ".")
        let parts = value.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 1 || (fraction && parts.count == 2),
              let first = parts.first, !first.isEmpty,
              parts.allSatisfy({ $0.utf8.allSatisfy { (48 ... 57).contains($0) } }),
              let whole = Int64(first) else { return nil }
        if !fraction { return whole }
        let digits = parts.count == 2 ? String(parts[1]) : ""
        guard digits.count <= 6, let micro = Int64(digits + String(repeating: "0", count: 6 - digits.count)) else { return nil }
        let (base, overflow) = whole.multipliedReportingOverflow(by: unit)
        let (result, extra) = base.addingReportingOverflow(micro)
        return overflow || extra ? nil : result
    }

    public static func grouped(_ value: Int64) -> String {
        let digits = String(value.magnitude)
        var string = value < 0 ? "−" : ""
        for (i, ch) in digits.enumerated() {
            if i != 0 && (digits.count - i) % 3 == 0 { string += "\u{00a0}" }
            string.append(ch)
        }
        return string
    }

    public static func amount(_ micro: Int64, compact: Bool = false) -> String {
        var result = grouped(micro / unit)
        var tail = String(format: "%06lld", Int64(micro.magnitude % UInt64(unit)))
        if compact {
            while tail.last == "0" { tail.removeLast() }
        }
        if !tail.isEmpty { result += "," + tail }
        return result
    }

    public static func phone(_ raw: String) -> String? {
        let value = raw.filter { !$0.isWhitespace && $0 != "-" }
        let body = value.hasPrefix("+888") ? String(value.dropFirst(4)) : value
        guard body.utf8.count == 8, body.utf8.allSatisfy({ (48 ... 57).contains($0) }) else { return nil }
        return "+888 \(body.prefix(4)) \(body.suffix(4))"
    }
}

// Wallet components display nanograms. Larger values can still be displayed as
// an exact string, but never wrap them to a misleading fiat equivalent.
public struct NGGramAmount: Equatable {
    public let micro: Int64
    public var nano: Int64? {
        let product = micro.multipliedReportingOverflow(by: 1000)
        return product.overflow ? nil : product.partialValue
    }
    public init(_ value: Int64) { micro = value }
    public func display(_ separator: String) -> String {
        NGNumber.amount(micro).replacingOccurrences(of: ",", with: separator)
    }
}

public struct NGAmountInput {
    public private(set) var raw = ""
    public var value: Int64 { NGNumber.parse(raw, fraction: true) ?? 0 }
    public var text: String {
        let parts = raw.split(separator: ".", omittingEmptySubsequences: false)
        let whole = NGNumber.grouped(value / NGNumber.unit)
        return parts.count < 2 ? whole : whole + "," + String(parts[1])
    }
    public init() {}

    @discardableResult
    public mutating func insert(_ digit: String) -> Bool {
        let next: String
        if [".", ","].contains(digit) {
            guard !raw.contains(".") else { return false }
            next = (raw.isEmpty ? "0" : raw) + "."
        } else {
            guard digit.utf8.count == 1, let byte = digit.utf8.first, (48 ... 57).contains(byte) else { return false }
            next = (raw == "0" ? "" : raw) + digit
        }
        guard NGNumber.parse(next, fraction: true) != nil else { return false }
        raw = next
        return true
    }
    @discardableResult
    public mutating func backspace() -> Bool {
        guard !raw.isEmpty else { return false }
        raw.removeLast()
        return true
    }
}

public struct NGReceipt: Codable, Equatable {
    public let id: UUID
    public let timestamp: Date
    public let peer: Int64
    public let micro: Int64
    public let remaining: Int64
    public var recipient: String? = nil
}

// A gift is a display snapshot of the catalogue's Codable StarGift plus local flags.
// It has no saved-gift reference, owner, payment form, address or message id.
public struct NGGift: Codable, Equatable {
    public let id: UUID
    public let data: Data
    public var hidden: Bool
    public var pinned: Bool

    public init(data: Data) {
        self.id = UUID()
        self.data = data
        self.hidden = false
        self.pinned = false
    }
}

public struct NGValues: Codable, Equatable {
    public var appearance = NGAppearance()
    public var stars: Int64?
    public var gram: Int64?
    public var phone: String?
    public var premium = false
    public var verified = false
    public var receipts: [NGReceipt] = []
    public var gifts: [NGGift] = []
    public var giftPaneEnabled = true

    public init() {}

    public var publicGifts: [NGGift] {
        let visible = gifts.filter { !$0.hidden }
        return visible.filter(\.pinned) + visible.filter { !$0.pinned }
    }

    public mutating func setVisibility(_ id: UUID, visible: Bool) {
        guard let i = gifts.firstIndex(where: { $0.id == id }) else { return }
        gifts[i].hidden = !visible
        if !visible { gifts[i].pinned = false }
    }

    public mutating func setPinned(_ id: UUID, pinned: Bool) {
        guard let i = gifts.firstIndex(where: { $0.id == id }) else { return }
        gifts[i].pinned = pinned
        if pinned { gifts[i].hidden = false }
    }

    @discardableResult
    public mutating func addStars(_ value: Int64, current: Int64) -> Bool {
        guard value >= 0 else { return false }
        let (next, overflow) = (stars ?? max(0, current)).addingReportingOverflow(value)
        guard !overflow else { return false }
        stars = next
        return true
    }

    @discardableResult
    public mutating func addGram(_ micro: Int64) -> Bool {
        guard let gram, micro > 0 else { return false }
        let sum = gram.addingReportingOverflow(micro)
        guard !sum.overflow else { return false }
        self.gram = sum.partialValue
        return true
    }

    public func chatPreview(peer: Int64, now: Date = Date()) -> NGReceipt? {
        guard gram != nil, let item = receipts.first(where: { $0.peer == peer }) else { return nil }
        let age = now.timeIntervalSince(item.timestamp)
        return age >= 0 && age < 1800 ? item : nil
    }

    public mutating func preview(peer: Int64, micro: Int64, now: Date = Date(), recipient: String? = nil) -> NGReceipt? {
        guard let gram, micro > 0, micro <= gram else { return nil }
        let item = NGReceipt(id: UUID(), timestamp: now, peer: peer, micro: micro, remaining: gram - micro, recipient: recipient.map { String($0.prefix(80)) })
        self.gram = item.remaining
        receipts.insert(item, at: 0)
        if receipts.count > 100 { receipts = Array(receipts.prefix(100)) }
        return item
    }
}

// UI code reads on the main thread. The lock also protects display nodes which
// prepare layout on a background queue. Notification delivery always follows unlock.
public final class NGStore {
    public static let changed = Notification.Name("org.nesquik.gram.local.changed")
    public static let appearanceChanged = Notification.Name("org.nesquik.gram.appearance.changed")
    public static let accountChanged = Notification.Name("org.nesquik.gram.account.changed")
    public static let shared = NGStore(defaults: .standard)

    private let defaults: UserDefaults
    private var cache: [Int64: NGValues] = [:]
    private var currentAccount: Int64?
    private let lock = NSLock()

    public init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    private func key(_ id: Int64) -> String { "NesquikGram.v1.\(id)" }

    private func get(_ id: Int64) -> NGValues {
        if let values = cache[id] { return values }
        let values = defaults.data(forKey: key(id)).flatMap { try? PropertyListDecoder().decode(NGValues.self, from: $0) } ?? NGValues()
        cache[id] = values
        return values
    }

    public var account: Int64? {
        lock.lock()
        defer { lock.unlock() }
        return currentAccount
    }

    public var appearance: NGAppearance {
        lock.lock()
        defer { lock.unlock() }
        guard let id = currentAccount else { return NGAppearance() }
        return get(id).appearance
    }

    public func activate(_ id: Int64?) {
        dispatchPrecondition(condition: .onQueue(.main))
        lock.lock()
        if currentAccount == id { lock.unlock(); return }
        currentAccount = id
        lock.unlock()
        NotificationCenter.default.post(name: Self.accountChanged, object: self)
        NotificationCenter.default.post(name: Self.appearanceChanged, object: self)
    }

    public func read(_ id: Int64) -> NGValues {
        lock.lock()
        defer { lock.unlock() }
        return get(id)
    }

    @discardableResult
    public func update(_ id: Int64, _ edit: (inout NGValues) -> Void) -> Bool {
        dispatchPrecondition(condition: .onQueue(.main))
        lock.lock()
        let old = get(id)
        lock.unlock()
        var new = old
        edit(&new)
        guard new != old else { return true }
        guard (new.stars ?? 0) >= 0, (new.gram ?? 0) >= 0,
              let data = try? PropertyListEncoder().encode(new) else { return false }
        defaults.set(data, forKey: key(id))
        lock.lock()
        cache[id] = new
        let live = currentAccount == id
        lock.unlock()
        NotificationCenter.default.post(name: Self.changed, object: self, userInfo: ["id": id, "gifts": old.gifts != new.gifts || old.giftPaneEnabled != new.giftPaneEnabled])
        if live && old.appearance != new.appearance {
            NotificationCenter.default.post(name: Self.appearanceChanged, object: self)
        }
        return true
    }
}

public struct NGTapCounter {
    private var last: TimeInterval?
    private var count = 0

    public init() {}
    public mutating func tap(at timestamp: TimeInterval) -> Bool {
        if let last, timestamp < last || timestamp - last >= 2.0 { count = 0 }
        last = timestamp
        count += 1
        if count == 10 {
            self = NGTapCounter()
            return true
        }
        return false
    }
}
