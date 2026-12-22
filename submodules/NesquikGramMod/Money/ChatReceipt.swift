import UIKit
import AccountContext
import ComponentFlow
import TelegramCore
import TelegramPresentationData
import WalletContext
import WalletCardComponent
import NesquikGramMod

/// A temporary presentation above an already-open direct chat. No message,
/// engine operation, wallet session or entry in chat history is created.
public final class NGChatReceipt: UIView {
    private static var presented = Set<UUID>()
    private let context: AccountContext
    private let item: NGReceipt
    private let card = ComponentView<Empty>()
    private let action = UIButton(type: .custom)
    private let close = UIButton(type: .system)
    private var accountObserver: NGObservation?
    private var resetObserver: NGObservation?

    public static func attach(context: AccountContext, peer: Int64, in host: UIView) -> NGChatReceipt? {
        guard let id = NGMoney.localAccount(context),
              let receipt = NGStore.shared.read(id).chatPreview(peer: peer),
              !presented.contains(receipt.id), host.window != nil,
              host.bounds.width > 240, host.bounds.height > 300 else { return nil }
        if presented.count >= 200 {
            presented = presented.intersection(Set(NGStore.shared.read(id).receipts.map(\.id)))
        }
        presented.insert(receipt.id)
        let bubble = NGChatReceipt(context: context, item: receipt)
        bubble.translatesAutoresizingMaskIntoConstraints = false
        host.addSubview(bubble)
        let desiredSize = bubble.widthAnchor.constraint(equalToConstant: 272)
        desiredSize.priority = .defaultHigh
        NSLayoutConstraint.activate([
            bubble.centerXAnchor.constraint(equalTo: host.safeAreaLayoutGuide.centerXAnchor),
            bubble.centerYAnchor.constraint(equalTo: host.safeAreaLayoutGuide.centerYAnchor),
            bubble.widthAnchor.constraint(lessThanOrEqualTo: host.safeAreaLayoutGuide.widthAnchor, constant: -32),
            bubble.heightAnchor.constraint(equalTo: bubble.widthAnchor, multiplier: 220.0 / 361.0),
            desiredSize
        ])
        if !UIAccessibility.isReduceMotionEnabled {
            bubble.transform = CGAffineTransform(scaleX: 0.88, y: 0.88).translatedBy(x: 0, y: 12)
            bubble.alpha = 0
            UIView.animate(withDuration: 0.4, delay: 0, usingSpringWithDamping: 0.86, initialSpringVelocity: 0,
                           options: [.allowUserInteraction, .beginFromCurrentState], animations: {
                bubble.transform = .identity
                bubble.alpha = 1
            })
        }
        if !UIAccessibility.isVoiceOverRunning {
            DispatchQueue.main.asyncAfter(deadline: .now() + 10) { [weak bubble] in bubble?.hide() }
        }
        return bubble
    }

    private init(context: AccountContext, item: NGReceipt) {
        self.context = context
        self.item = item
        super.init(frame: .zero)
        addSubview(action)
        action.accessibilityLabel = "Симуляция перевода, \(NGNumber.amount(item.micro, compact: true)) GRAM. Открыть детали."
        action.addAction(UIAction { [weak self] _ in
            guard let self, let host = self.superview, let id = NGMoney.localAccount(self.context),
                  NGStore.shared.read(id).receipts.contains(where: { $0.id == self.item.id }) else { return }
            self.removeFromSuperview()
            NGPresentation.show(NGOperation(context: self.context, item: self.item), from: host)
        }, for: .touchUpInside)
        close.setImage(UIImage(systemName: "xmark.circle.fill"), for: .normal)
        close.tintColor = .white
        close.accessibilityLabel = "Скрыть превью"
        close.addAction(UIAction { [weak self] _ in self?.hide() }, for: .touchUpInside)
        addSubview(close)
        accountObserver = NGObservation(NGStore.accountChanged) { [weak self] _ in self?.removeFromSuperview() }
        resetObserver = NGObservation { [weak self] _ in
            guard let self else { return }
            guard let id = NGMoney.localAccount(self.context),
                  NGStore.shared.read(id).chatPreview(peer: self.item.peer)?.id == self.item.id else {
                self.removeFromSuperview()
                return
            }
        }
    }

    required init?(coder: NSCoder) { return nil }

    private func hide() {
        guard superview != nil else { return }
        isUserInteractionEnabled = false
        UIView.animate(withDuration: UIAccessibility.isReduceMotionEnabled ? 0 : 0.18, animations: {
            self.alpha = 0
        }, completion: { _ in self.removeFromSuperview() })
    }

    public override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.width > 0 else { return }
        let format = context.sharedContext.currentPresentationData.with { $0 }.dateTimeFormat
        let amount = NGGramAmount(item.micro)
        let _ = card.update(transition: .immediate, component: AnyComponent(WalletTransferCardComponent(
            amount: amount.nano ?? 0, recipient: "", fiatCurrency: .usd, fiatRate: nil, dateTimeFormat: format,
            amountText: "−" + amount.display(format.decimalSeparator),
            recipientTitle: "Симуляция · Только у вас\n" + (item.recipient ?? "Локальный перевод")
        )), environment: {}, containerSize: bounds.size)
        if let content = card.view {
            if content.superview !== self { insertSubview(content, at: 0) }
            content.isUserInteractionEnabled = false
            content.accessibilityElementsHidden = true
            content.frame = bounds
        }
        action.frame = bounds
        close.frame = CGRect(x: 0, y: 0, width: 44, height: 44)
    }
}
