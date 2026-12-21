import UIKit

public extension NGAccent {
    var color: UIColor {
        switch self {
        case .telegram: return UIColor(red: 0.20, green: 0.56, blue: 1.0, alpha: 1)
        case .blue: return UIColor(red: 0.04, green: 0.50, blue: 1.0, alpha: 1)
        case .violet: return UIColor(red: 0.57, green: 0.37, blue: 1.0, alpha: 1)
        case .rose: return UIColor(red: 0.98, green: 0.31, blue: 0.57, alpha: 1)
        case .mint: return UIColor(red: 0.05, green: 0.74, blue: 0.60, alpha: 1)
        case .orange: return .systemOrange
        }
    }
}

public extension NGAppearance {
    func materialTint(_ base: UIColor?, dark: Bool) -> UIColor? {
        guard style != .system else { return base }
        let strength = max(0, min(1, CGFloat(100 - transparency) / 100))
        let color = base ?? UIColor(white: dark ? 0.08 : 0.98, alpha: 1.0)
        let opacity = style == .matte ? 0.5 + 0.5 * strength : strength
        return color.withAlphaComponent(opacity)
    }
}

public extension NGFont {
    func apply(_ base: UIFont) -> UIFont {
        let design: UIFontDescriptor.SystemDesign
        switch self {
        case .system: return base
        case .rounded: design = .rounded
        case .mono: design = .monospaced
        case .serif: design = .serif
        }
        guard let descriptor = base.fontDescriptor.withDesign(design) else { return base }
        return UIFont(descriptor: descriptor, size: base.pointSize)
    }
}

public final class NGObservation {
    private var token: NSObjectProtocol?

    public init(_ name: Notification.Name = NGStore.changed, block: @escaping (Notification) -> Void) {
        token = NotificationCenter.default.addObserver(forName: name, object: NGStore.shared, queue: .main) { value in
            block(value)
        }
    }
    deinit {
        if let token { NotificationCenter.default.removeObserver(token) }
    }
}

/// Use the application's own avatar callback. Only delay the single tap, and
/// cancel it as soon as the user begins the sequence. A scroll is not a tap.
public final class NGEntrance: NSObject, UIGestureRecognizerDelegate {
    private var counter = NGTapCounter()
    private var lastHit: TimeInterval?
    private var pending: DispatchWorkItem?
    private let titleHit: (CGPoint) -> Bool
    private let enabled: () -> Bool
    private let open: () -> Void
    private weak var recognizer: UITapGestureRecognizer?

    public init(in view: UIView, titleHit: @escaping (CGPoint) -> Bool, enabled: @escaping () -> Bool,
                open: @escaping () -> Void) {
        self.titleHit = titleHit
        self.enabled = enabled
        self.open = open
        super.init()
        let gesture = UITapGestureRecognizer(target: self, action: #selector(self.tapped))
        gesture.cancelsTouchesInView = false
        gesture.delaysTouchesBegan = false
        gesture.delaysTouchesEnded = false
        gesture.delegate = self
        view.addGestureRecognizer(gesture)
        recognizer = gesture
    }

    public func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        guard let view = recognizer?.view, enabled() else { return false }
        return titleHit(touch.location(in: view))
    }

    public func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                                  shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
        return true
    }

    @objc private func tapped() { hit(nil) }

    public func avatar(_ action: @escaping () -> Void) {
        guard enabled() else { action(); return }
        hit(action)
    }

    private func hit(_ action: (() -> Void)?) {
        pending?.cancel()
        pending = nil
        let now = ProcessInfo.processInfo.systemUptime
        let first = lastHit.map { now - $0 >= 2.0 } ?? true
        lastHit = now
        if counter.tap(at: now) {
            lastHit = nil
            UIImpactFeedbackGenerator(style: .soft).impactOccurred()
            open()
        } else if let action, first {
            let item = DispatchWorkItem { [weak self] in
                guard let self, self.recognizer?.view?.window != nil else { return }
                self.lastHit = nil
                self.counter = NGTapCounter()
                action()
            }
            pending = item
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.32, execute: item)
        }
    }

    deinit { pending?.cancel() }
}

public enum NGPresentation {
    public static func show(_ controller: UIViewController, from view: UIView) {
        guard var owner = view.window?.rootViewController else { return }
        while let child = owner.presentedViewController {
            guard !child.isBeingDismissed else { return }
            owner = child
        }
        let nav = UINavigationController(rootViewController: controller)
        nav.modalPresentationStyle = .fullScreen
        nav.navigationBar.prefersLargeTitles = false
        nav.view.tintColor = NGStore.shared.appearance.accent.color
        owner.present(nav, animated: true)
    }

    public static func notice(_ owner: UIViewController, title: String, text: String) {
        let alert = UIAlertController(title: title, message: text, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        owner.present(alert, animated: true)
    }
}
