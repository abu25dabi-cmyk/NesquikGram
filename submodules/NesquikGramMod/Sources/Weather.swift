import UIKit
import QuartzCore

/// One non-interactive layer on the existing application window. Restrict its
/// area with real controller lifetimes; a cancelled back gesture leaves it intact.
public final class NGWeatherView: UIView {
    private static weak var current: NGWeatherView?
    private var scopes: [Scope] = []
    private var emitter: CAEmitterLayer?
    private let lightning = CALayer()
    private var flash: Timer?
    private var last: State?

    private struct Scope {
        weak var owner: UIViewController?
        let area: NGArea
    }
    private struct State: Equatable {
        var mode: NGWeather
        var strength: CGFloat
        var speed: CGFloat
        var lowPower: Bool
        var quiet: Bool
        var size: CGSize
    }

    public static func install(in window: UIWindow) {
        if current?.superview === window { return }
        current?.removeFromSuperview()
        let overlay = NGWeatherView(frame: window.bounds)
        overlay.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        window.addSubview(overlay)
        current = overlay
        overlay.refresh()
    }

    public static func enter(_ area: NGArea, owner: UIViewController) {
        guard let overlay = current else { return }
        overlay.scopes.removeAll { $0.owner == nil || $0.owner === owner }
        overlay.scopes.append(Scope(owner: owner, area: area))
        overlay.refresh()
    }

    public static func leave(_ owner: UIViewController) {
        guard let overlay = current else { return }
        overlay.scopes.removeAll { $0.owner == nil || $0.owner === owner }
        overlay.refresh()
    }

    private override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isUserInteractionEnabled = false
        accessibilityElementsHidden = true
        isOpaque = false
        clipsToBounds = true
        layer.zPosition = 800
        lightning.backgroundColor = UIColor(red: 0.79, green: 0.86, blue: 1.0, alpha: 1.0).cgColor
        lightning.opacity = 0
        layer.addSublayer(lightning)
        for event in [NGStore.appearanceChanged, NSNotification.Name.NSProcessInfoPowerStateDidChange,
                      UIApplication.didBecomeActiveNotification, UIAccessibility.reduceMotionStatusDidChangeNotification] {
            NotificationCenter.default.addObserver(self, selector: #selector(refresh), name: event, object: nil)
        }
        NotificationCenter.default.addObserver(self, selector: #selector(pause), name: UIApplication.willResignActiveNotification, object: nil)
    }

    required init?(coder: NSCoder) { return nil }

    deinit {
        flash?.invalidate()
        NotificationCenter.default.removeObserver(self)
    }

    public override func layoutSubviews() {
        super.layoutSubviews()
        lightning.frame = bounds
        refresh()
    }

    @objc private func pause() {
        flash?.invalidate()
        flash = nil
        lightning.removeAllAnimations()
        emitter?.removeFromSuperlayer()
        emitter = nil
        last = nil
    }

    @objc private func refresh() {
        if !Thread.isMainThread {
            DispatchQueue.main.async { [weak self] in self?.refresh() }
            return
        }
        let appearance = NGStore.shared.appearance
        scopes.removeAll { $0.owner == nil }
        guard UIApplication.shared.applicationState == .active, !bounds.isEmpty,
              appearance.weather != .off, appearance.density > 0,
              appearance.area == .everywhere || scopes.last?.area == appearance.area else {
            pause()
            return
        }
        let low = ProcessInfo.processInfo.isLowPowerModeEnabled
        let quiet = UIAccessibility.isReduceMotionEnabled
        let scale = appearance.powerScale(lowPower: low, reducedMotion: quiet)
        let state = State(mode: appearance.weather, strength: CGFloat(appearance.density) * CGFloat(scale) / 100,
                          speed: (0.50 + CGFloat(appearance.speed) * 0.014) * (quiet ? 0.72 : 1.0),
                          lowPower: low, quiet: quiet, size: bounds.size)
        if last == state { return }
        if let old = last, old.mode == state.mode, old.lowPower == low, old.quiet == quiet,
           old.size == state.size, let emitter {
            emitter.birthRate = Float(state.strength)
            emitter.speed = 1.0
            // Adjust velocity without changing the layer's time base or resetting existing particles.
            emitter.velocity = Float(state.speed)
            last = state
            return
        }
        pause()
        last = state
        let layer = CAEmitterLayer()
        layer.frame = bounds
        layer.emitterShape = .line
        layer.emitterMode = .surface
        layer.emitterPosition = CGPoint(x: bounds.midX, y: -16)
        layer.emitterSize = CGSize(width: bounds.width + 124, height: 1)
        layer.birthRate = Float(state.strength)
        layer.velocity = Float(state.speed)
        layer.seed = UInt32.random(in: 1 ... UInt32.max)
        let colors: [UIColor]
        switch state.mode {
        case .snow: colors = [.white, UIColor(red: 0.85, green: 0.92, blue: 1, alpha: 1)]
        case .rain, .storm: colors = [UIColor(red: 0.68, green: 0.81, blue: 1, alpha: 0.68)]
        case .autumn: colors = [.systemOrange, .systemYellow, .systemRed]
        case .sakura: colors = [UIColor(red: 1.0, green: 0.61, blue: 0.73, alpha: 1.0), UIColor(red: 1, green: 0.84, blue: 0.89, alpha: 1)]
        case .off: return
        }
        let drops = state.mode == .rain || state.mode == .storm
        let snow = state.mode == .snow
        let count: CGFloat = drops ? 78 : (snow ? 22 : 8)
        let widthFactor = min(bounds.width / 390, 2.0)
        layer.emitterCells = colors.enumerated().map { index, color in
            let cell = CAEmitterCell()
            cell.contents = Self.texture(state.mode, color: color)
            cell.contentsScale = 2
            cell.birthRate = Float(count * widthFactor / CGFloat(colors.count))
            cell.lifetime = Float((bounds.height + 80) / (drops ? 305 : 26) + 1)
            cell.velocity = drops ? 620 : (snow ? 65 : 56)
            cell.velocityRange = drops ? 110 : 17
            cell.emissionLongitude = .pi / 2 + (drops ? 0.13 : (index % 2 == 0 ? 0.14 : -0.08))
            cell.emissionRange = drops ? 0.035 : 0.38
            cell.yAcceleration = drops ? 110 : 2.5
            cell.xAcceleration = drops ? -16 : (index == 0 ? -1.5 : 1.7)
            cell.scale = drops ? 0.9 : 0.73
            cell.scaleRange = drops ? 0.25 : 0.32
            cell.alphaRange = 0.2
            cell.color = UIColor.white.withAlphaComponent(drops ? 0.42 : 0.57).cgColor
            cell.spin = drops || snow || quiet ? 0 : (index == 0 ? 1.32 : -0.85)
            cell.spinRange = drops || quiet ? 0 : 1.12
            cell.alphaSpeed = drops ? -0.025 : -0.009
            return cell
        }
        self.layer.insertSublayer(layer, below: lightning)
        emitter = layer
        if state.mode == .storm && !low && !quiet {
            scheduleFlash()
        }
    }

    private func scheduleFlash() {
        flash?.invalidate()
        flash = Timer.scheduledTimer(withTimeInterval: Double.random(in: 13 ... 31), repeats: false) { [weak self] _ in
            guard let self, self.last?.mode == .storm, !UIAccessibility.isReduceMotionEnabled,
                  !ProcessInfo.processInfo.isLowPowerModeEnabled else { return }
            let pulse = CAKeyframeAnimation(keyPath: "opacity")
            pulse.values = [0, 0.075, 0.035, 0]
            pulse.keyTimes = [0, 0.26, 0.56, 1]
            pulse.duration = 0.68
            self.lightning.add(pulse, forKey: "softFlash")
            self.scheduleFlash()
        }
    }

    private static func texture(_ mode: NGWeather, color: UIColor) -> CGImage? {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 2
        format.opaque = false
        let size = CGSize(width: 18, height: 22)
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            color.setFill()
            color.setStroke()
            let path = UIBezierPath()
            switch mode {
            case .snow:
                UIBezierPath(ovalIn: CGRect(x: 6.5, y: 8.5, width: 5, height: 5)).fill()
            case .rain, .storm:
                path.move(to: CGPoint(x: 10, y: 2))
                path.addLine(to: CGPoint(x: 8, y: 20))
                path.lineWidth = 0.85
                path.lineCapStyle = .round
                path.stroke()
            case .autumn:
                path.move(to: CGPoint(x: 3, y: 18))
                path.addQuadCurve(to: CGPoint(x: 15, y: 3), controlPoint: CGPoint(x: 0, y: 6))
                path.addQuadCurve(to: CGPoint(x: 3, y: 18), controlPoint: CGPoint(x: 17, y: 16))
                path.fill()
                UIColor.brown.withAlphaComponent(0.52).setStroke()
                let vein = UIBezierPath()
                vein.move(to: CGPoint(x: 1, y: 20))
                vein.addLine(to: CGPoint(x: 13, y: 6))
                vein.lineWidth = 0.9
                vein.stroke()
            case .sakura:
                path.move(to: CGPoint(x: 4, y: 17))
                path.addCurve(to: CGPoint(x: 13, y: 5), controlPoint1: CGPoint(x: 0, y: 9), controlPoint2: CGPoint(x: 8, y: 0))
                path.addLine(to: CGPoint(x: 11.6, y: 7))
                path.addLine(to: CGPoint(x: 14.5, y: 6.5))
                path.addCurve(to: CGPoint(x: 4, y: 17), controlPoint1: CGPoint(x: 17, y: 13), controlPoint2: CGPoint(x: 9, y: 18))
                path.fill()
            case .off:
                break
            }
        }.cgImage
    }
}
