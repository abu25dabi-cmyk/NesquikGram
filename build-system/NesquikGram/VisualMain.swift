// An isolated simulator run of the production UI. This file is not a dependency
// of the Telegram app. There is no Telegram account or network in this process.
import UIKit

@main
final class VisualApp: UIResponder, UIApplicationDelegate {
    var window: UIWindow?
    func application(_ application: UIApplication, didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        true
    }
    func application(_ application: UIApplication, configurationForConnecting session: UISceneSession, options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let config = UISceneConfiguration(name: "Preview", sessionRole: session.role)
        config.delegateClass = VisualScene.self
        return config
    }
}

final class VisualScene: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?
    private let account: Int64 = -1
    private var updates = 0
    private var observer: NGObservation?
    private func signal(_ name: String) {
        try? Data(name.utf8).write(to: URL(fileURLWithPath: NSHomeDirectory() + "/Documents/" + name), options: .atomic)
    }

    private func waitForHost(_ name: String, perform: @escaping () -> Void) {
        if FileManager.default.fileExists(atPath: NSHomeDirectory() + "/Documents/" + name) {
            perform()
        } else {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                self.waitForHost(name, perform: perform)
            }
        }
    }

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options: UIScene.ConnectionOptions) {
        guard let scene = scene as? UIWindowScene else { return }
        let window = UIWindow(windowScene: scene)
        self.window = window
        let store = NGStore.shared
        store.activate(account)
        observer = NGObservation { [weak self] _ in self?.updates += 1 }
        store.update(account) {
            $0 = NGValues()
            $0.appearance.style = .glass
            $0.appearance.weather = .sakura
            $0.appearance.density = 65
            $0.stars = 50_000
            $0.gram = 1_250 * NGNumber.unit
            $0.phone = NGNumber.phone("12345678")
            $0.premium = true
        }
        let controller = NGSettingsController(account: account, realStars: 0) { _ in }
        window.rootViewController = UINavigationController(rootViewController: controller)
        window.makeKeyAndVisible()
        NGWeatherView.install(in: window)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
            precondition(self.updates == 1 && controller.view.window === window)
            let table = controller.tableView!
            precondition(table.numberOfSections == 4 && !table.visibleCells.isEmpty)
            self.signal("ready")
            self.waitForHost("scroll") {
                let last = IndexPath(row: table.numberOfRows(inSection: 3) - 1, section: 3)
                table.scrollToRow(at: last, at: .bottom, animated: true)
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { self.signal("scrolled") }
            }
            func preview(_ index: Int) {
                let modes = [NGWeather.snow, .rain, .storm, .autumn, .off]
                let mode = modes[index]
                self.waitForHost("show-\(index)") {
                    store.update(self.account) { $0.appearance.weather = mode }
                    table.reloadData()
                    if mode == .off {
                        precondition(self.updates == 6)
                        self.signal("complete")
                    } else {
                        self.signal("preview-\(index)")
                        preview(index + 1)
                    }
                }
            }
            preview(0)
        }
    }
}
