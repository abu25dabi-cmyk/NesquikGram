import UIKit
import ComponentFlow
import AccountContext
import TelegramCore
import TelegramPresentationData
import PremiumDiamondComponent
import WalletSendKeyboardComponent
import NesquikGramMod
import NesquikGramContacts

// Use the original interactive diamond and keypad. In particular, do not hand
// local values to WalletSendScreen, even temporarily.
final class NGMoneyInput: UIViewController {
    private let context: AccountContext
    private let account: Int64
    private let peer: Int64
    private let recipient: String
    private let diamond = ComponentView<Empty>()
    private let keyboard = ComponentView<Empty>()
    private let amount = UILabel()
    private let detail = UILabel()
    private let note = UILabel()
    private let submit = UIButton(type: .system)
    private var input = NGAmountInput()
    private var visible = false
    private var submitted = false
    private var observer: NGObservation?
    private var accountObserver: NGObservation?

    init(context: AccountContext, account: Int64, peer: Int64, recipient: String) {
        self.context = context
        self.account = account
        self.peer = peer
        self.recipient = recipient
        super.init(nibName: nil, bundle: nil)
        title = recipient
        navigationItem.backButtonTitle = "Назад"
    }
    required init?(coder: NSCoder) { return nil }

    override func viewDidLoad() {
        super.viewDidLoad()
        overrideUserInterfaceStyle = .dark
        navigationController?.overrideUserInterfaceStyle = .dark
        view.backgroundColor = .black
        amount.font = .monospacedDigitSystemFont(ofSize: 44, weight: .semibold)
        detail.font = .systemFont(ofSize: 15, weight: .medium)
        note.font = .systemFont(ofSize: 13, weight: .medium)
        note.textColor = .secondaryLabel
        note.text = "Симуляция · Получатель ничего не увидит"
        for label in [amount, detail, note] {
            label.adjustsFontSizeToFitWidth = true
            label.minimumScaleFactor = 0.4
            label.textAlignment = .center
            view.addSubview(label)
        }
        submit.setTitle("Показать перевод", for: .normal)
        submit.setTitleColor(.white, for: .normal)
        submit.titleLabel?.font = .systemFont(ofSize: 17, weight: .semibold)
        submit.backgroundColor = NGStore.shared.appearance.accent.color
        submit.layer.cornerRadius = 25
        submit.addTarget(self, action: #selector(confirm), for: .touchUpInside)
        view.addSubview(submit)
        observer = NGObservation { [weak self] change in
            guard let self, change.userInfo?["id"] as? Int64 == self.account else { return }
            self.refresh()
        }
        accountObserver = NGObservation(NGStore.accountChanged) { [weak self] _ in
            self?.navigationController?.dismiss(animated: false)
        }
        refresh()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        visible = true
        refresh()
    }
    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        visible = false
        view.setNeedsLayout()
    }

    private func refresh() {
        let available = NGStore.shared.read(account).gram ?? 0
        let exceeded = input.value > available
        amount.text = input.text + " GRAM"
        amount.textColor = exceeded ? .systemRed : .white
        detail.text = (exceeded ? "Недостаточно. Осталось " : "Доступно ") + NGNumber.amount(available, compact: true) + " GRAM"
        detail.textColor = exceeded ? .systemRed : .secondaryLabel
        submit.isEnabled = !submitted && input.value > 0 && !exceeded && NGStore.shared.account == account
        submit.alpha = submit.isEnabled ? 1 : 0.43
        view.setNeedsLayout()
    }

    private func key(_ action: WalletSendKeyboardComponent.Action) {
        guard visible, !submitted, NGStore.shared.account == account else { return }
        let wasEmpty = input.raw.isEmpty
        let didChange: Bool
        switch action {
        case let .insertText(text): didChange = input.insert(text)
        case .deleteBackward: didChange = input.backspace()
        }
        guard didChange else { return }
        UISelectionFeedbackGenerator().selectionChanged()
        refresh()
        if wasEmpty != input.raw.isEmpty && !UIAccessibility.isReduceMotionEnabled {
            UIView.animate(withDuration: 0.42, delay: 0, usingSpringWithDamping: 0.87, initialSpringVelocity: 0.2,
                           options: [.allowUserInteraction, .beginFromCurrentState], animations: { self.view.layoutIfNeeded() })
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let box = view.bounds
        let safe = view.safeAreaInsets
        let landscape = box.width > box.height
        let theme = context.sharedContext.currentPresentationData.with { $0 }.theme
        let keyboardSize = keyboard.update(transition: .immediate,
            component: AnyComponent(WalletSendKeyboardComponent(
                theme: theme, safeInsets: safe, isLandscape: landscape, mode: .decimal(separator: ","),
                deleteTitle: "Стереть", isEnabled: visible && !submitted,
                action: { [weak self] action in self?.key(action) }
            )), environment: {}, containerSize: box.size)
        let base = box.height - keyboardSize.height
        if let keys = keyboard.view {
            if keys.superview !== view { view.addSubview(keys) }
            keys.frame = CGRect(x: 0, y: base, width: box.width, height: keyboardSize.height)
        }
        let width = min(420, box.width - 32 - safe.left - safe.right)
        let left = floor((box.width - width) / 2)
        let buttonHeight: CGFloat = landscape ? 40 : 50
        submit.frame = CGRect(x: left, y: base - buttonHeight - 3, width: width, height: buttonHeight)
        submit.layer.cornerRadius = buttonHeight / 2
        let top = safe.top + 5
        let space = max(0, submit.frame.minY - top)
        let large = input.raw.isEmpty && space > 202
        let amountHeight = min(62, max(28, space * 0.4))
        let center = top + space * 0.5
        let amountY = center - amountHeight / 2 + (large ? 21 : -16)
        let iconSize = CGSize(width: 212, height: 212)
        let _ = diamond.update(transition: .immediate, component: AnyComponent(InteractiveDiamondComponent(
            size: iconSize, diamondWidth: 92, isVisible: visible && !UIAccessibility.isReduceMotionEnabled, theme: theme
        )), environment: {}, containerSize: iconSize)
        let desired = min(width - 43, ceil(amount.sizeThatFits(CGSize(width: width * 3, height: 80)).width))
        let start = large ? left : box.midX - (desired + 43) / 2
        if let icon = diamond.view {
            if icon.superview !== view { view.insertSubview(icon, at: 0) }
            icon.bounds = CGRect(origin: .zero, size: iconSize)
            icon.center = large ? CGPoint(x: box.midX, y: max(top + 45, amountY - 54))
                                : CGPoint(x: start + 18, y: amountY + amountHeight * 0.5)
            let scale: CGFloat = large ? 1 : 0.37
            icon.transform = CGAffineTransform(scaleX: scale, y: scale)
        }
        amount.frame = CGRect(x: large ? left : start + 43, y: amountY, width: large ? width : desired, height: amountHeight)
        detail.frame = CGRect(x: left, y: amount.frame.maxY, width: width, height: 22)
        note.frame = CGRect(x: left, y: submit.frame.minY - 26, width: width, height: 20)
        let small = detail.frame.maxY > note.frame.minY
        if small {
            detail.isHidden = true
            note.textColor = input.value > (NGStore.shared.read(account).gram ?? 0) ? .systemRed : .secondaryLabel
            note.text = note.textColor == .systemRed ? "Симуляция · Недостаточно средств" : "Симуляция · Без отправки"
        } else {
            detail.isHidden = false
            note.textColor = .secondaryLabel
            note.text = "Симуляция · Получатель ничего не увидит"
        }
    }

    @objc private func confirm() {
        guard !submitted, input.value > 0, NGMoney.localAccount(context) == account else { return }
        submitted = true
        var operation: NGReceipt?
        let saved = NGStore.shared.update(account) {
            operation = $0.preview(peer: peer, micro: input.value, recipient: recipient)
        }
        guard saved, let operation, let navigationController else {
            submitted = false
            refresh()
            return
        }
        let receipt = NGOperation(context: context, item: operation)
        // Do not leave a submitted form in the back stack.
        var screens = navigationController.viewControllers.filter { !($0 is NGMoneyInput || $0 is NGContactsController) }
        screens.append(receipt)
        navigationController.setViewControllers(screens, animated: true)
    }
}
