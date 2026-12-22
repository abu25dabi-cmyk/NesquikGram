import Foundation

let suite = "org.nesquik.gram.test." + UUID().uuidString
let defaults = UserDefaults(suiteName: suite)!
let store = NGStore(defaults: defaults)
let a: Int64 = 10
let b: Int64 = 21
var checks = 0

func check(_ value: @autoclosure () -> Bool, line: Int = #line) {
    precondition(value(), "Failure at \(line)")
    checks += 1
}
check(NGNumber.parse("500 000") == 500_000)
check(NGNumber.parse("+50") == nil)
check(NGNumber.parse("-1") == nil)
check(NGNumber.parse("5,3") == nil)
check(NGNumber.parse("0,009434", fraction: true) == 9434)
check(NGNumber.parse("5 000.50", fraction: true) == 5_000_500_000)
check(NGNumber.parse("..", fraction: true) == nil)
check(NGNumber.parse("0.0000001", fraction: true) == nil)
check(NGNumber.parse("9223372036854.775807", fraction: true) == Int64.max)
check(NGNumber.parse("9223372036854.775808", fraction: true) == nil)
check(NGNumber.parse(String(repeating: "9", count: 100), fraction: true) == nil)
check(NGNumber.amount(9434) == "0,009434")
check(NGNumber.amount(20_000_000, compact: true) == "20")
check(NGNumber.phone("+888 0031 0822") == "+888 0031 0822")
check(NGNumber.phone("00310822") == "+888 0031 0822")
check(NGNumber.phone("0031X822") == nil)
check(NGNumber.phone("+788800310822") == nil)
check(NGNumber.phone("003108223") == nil)
check(NGGramAmount(9434).nano == 9_434_000)
check(NGGramAmount(.max).nano == nil)
check(NGGramAmount(9434).display(".") == "0.009434")
var input = NGAmountInput()
check(input.text == "0" && !input.backspace())
for digit in "500" { check(input.insert(String(digit))) }
check(input.value == 500 * NGNumber.unit && input.text == "500")
check(input.insert("0") && input.value == 5000 * NGNumber.unit)
check(input.backspace() && input.value == 500 * NGNumber.unit)
check(input.insert(",") && !input.insert(".") && input.text == "500,")
for digit in "000001" { check(input.insert(String(digit))) }
check(input.value == 500_000_001 && !input.insert("4"))
check(!input.insert("") && !input.insert("-") && !input.insert("e"))
var wallet = NGValues()
check(!wallet.addGram(10))
wallet.gram = 10
check(!wallet.addGram(.max) && !wallet.addGram(-2))
check(wallet.addGram(4) && wallet.gram == 14)
check(wallet.preview(peer: 90, micro: 14, recipient: "Контакт")?.remaining == 0)
check(wallet.receipts.first?.recipient == "Контакт")
let created = wallet.receipts[0].timestamp
check(wallet.chatPreview(peer: 90, now: created) == wallet.receipts[0])
check(wallet.chatPreview(peer: 91, now: created) == nil)
check(wallet.chatPreview(peer: 90, now: created.addingTimeInterval(-1)) == nil)
check(wallet.chatPreview(peer: 90, now: created.addingTimeInterval(1800)) == nil)
wallet.gram = nil
check(wallet.chatPreview(peer: 90, now: created) == nil)
check(store.account == nil)
store.activate(a)
check(store.account == a)
check(store.read(a) == NGValues())
check(store.update(a) { value in
    check(value.addStars(50_000, current: 200))
    check(value.addStars(449_800, current: 200))
    check(!value.addStars(.max, current: 200))
    check(!value.addStars(-1, current: 0))
    value.appearance.weather = .sakura
    value.phone = NGNumber.phone("00001234")
    value.premium = true
    value.verified = true
    check(value.preview(peer: 90, micro: 1) == nil)
    value.gram = 1_250_000_000
    check(value.preview(peer: 90, micro: 5_000_000_000) == nil)
    check(value.preview(peer: 90, micro: 0) == nil)
    check(value.preview(peer: 90, micro: -30) == nil)
    check(value.receipts.isEmpty)
    check(value.preview(peer: 90, micro: 500_000_000)?.remaining == 750_000_000)
})
check(store.read(a).stars == 500_000)
check(store.appearance.weather == .sakura)
check(store.read(a).receipts.count == 1)
check(!store.update(a) { $0.gram = -1 })
check(store.read(a).gram == 750_000_000)
store.activate(b)
check(store.read(b) == NGValues())
check(store.appearance.weather == .off)
check(NGStore(defaults: defaults).read(a) == store.read(a))
let first = NGGift(data: Data([1]))
let second = NGGift(data: Data([2]))
store.update(b) { v in
    v.gifts = [first, second]
    v.setPinned(second.id, pinned: true)
    check(v.publicGifts.first?.id == second.id)
    v.setVisibility(second.id, visible: false)
    check(v.publicGifts == [first])
    check(!v.gifts[1].pinned)
    v.setPinned(second.id, pinned: true)
    check(!v.gifts[1].hidden)
}
check(NGStore(defaults: defaults).read(b) == store.read(b))
store.update(b) { $0 = NGValues() }
check(NGStore(defaults: defaults).read(b) == NGValues())
check(store.read(a).stars == 500_000)
var taps = NGTapCounter()
for i in 0 ..< 9 { check(!taps.tap(at: Double(i) * 0.125)) }
check(!taps.tap(at: 3))
for i in 1 ... 9 { check(taps.tap(at: 3.0 + Double(i) * 0.1) == (i == 9)) }
check(!taps.tap(at: 4))
let effects = NGAppearance()
check(effects.powerScale(lowPower: true, reducedMotion: false) < effects.powerScale(lowPower: false, reducedMotion: false))
check(effects.powerScale(lowPower: true, reducedMotion: true) < 0.2)
print("Local data: \(checks) checks passed")
