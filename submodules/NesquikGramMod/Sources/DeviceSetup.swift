import Foundation
import Security
import UIKit

/// API credentials belong to the operator of this Telegram client. Never put
/// them in build arguments, a public archive, screenshots or UserDefaults.
public struct NGAppKeys: Codable {
    public let apiId: Int32
    public let apiHash: String

    public init?(id: Int32, hash: String) {
        guard id > 0, hash.utf8.count == 32, hash.utf8.allSatisfy({
            (48 ... 57).contains($0) || (65 ... 70).contains($0) || (97 ... 102).contains($0)
        }) else { return nil }
        apiId = id
        apiHash = hash.lowercased()
    }

    private static var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: (Bundle.main.bundleIdentifier ?? "org.nesquik.gram") + ".api",
         kSecAttrAccount as String: "device-client",
         kSecAttrSynchronizable as String: false]
    }

    public static func load() -> NGAppKeys? {
        var match = query
        match[kSecReturnData as String] = true
        match[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        guard SecItemCopyMatching(match as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data,
              let stored = try? PropertyListDecoder().decode(Self.self, from: data) else { return nil }
        return Self(id: stored.apiId, hash: stored.apiHash)
    }

    fileprivate func save() -> Bool {
        guard let data = try? PropertyListEncoder().encode(self) else { return false }
        let changes: [String: Any] = [kSecValueData as String: data,
                                       kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]
        let item = Self.query.merging(changes) { _, rhs in rhs }
        let status = SecItemAdd(item as CFDictionary, nil)
        if status == errSecDuplicateItem {
            return SecItemUpdate(Self.query as CFDictionary, changes as CFDictionary) == errSecSuccess
        }
        return status == errSecSuccess
    }
}

public enum NGDevice {
    public static func privateDirectory() -> URL? {
        do {
            var url = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            url.appendPathComponent("NesquikGram", isDirectory: true)
            try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try url.setResourceValues(values)
            return url
        } catch {
            return nil
        }
    }
}

public final class NGSetupController: UIViewController, UITextFieldDelegate {
    private let completion: (NGAppKeys) -> Void
    private let idField = UITextField()
    private let hashField = UITextField()
    private let warning = UILabel()
    private let finish = UIButton(type: .system)
    private let scroll = UIScrollView()

    public init(completion: @escaping (NGAppKeys) -> Void) {
        self.completion = completion
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { return nil }

    public override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemGroupedBackground
        scroll.translatesAutoresizingMaskIntoConstraints = false
        scroll.keyboardDismissMode = .interactive
        view.addSubview(scroll)
        let column = UIStackView()
        column.axis = .vertical
        column.spacing = 14
        column.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(column)
        let frame = scroll.frameLayoutGuide
        let content = scroll.contentLayoutGuide
        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scroll.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor),
            scroll.leftAnchor.constraint(equalTo: view.leftAnchor),
            scroll.rightAnchor.constraint(equalTo: view.rightAnchor),
            column.topAnchor.constraint(equalTo: content.topAnchor, constant: 42),
            column.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -26),
            column.leftAnchor.constraint(equalTo: content.leftAnchor, constant: 24),
            column.rightAnchor.constraint(equalTo: content.rightAnchor, constant: -24),
            column.widthAnchor.constraint(equalTo: frame.widthAnchor, constant: -48)
        ])
        func paragraph(_ text: String, _ style: UIFont.TextStyle, _ secondary: Bool = false) {
            let label = UILabel()
            label.font = .preferredFont(forTextStyle: style)
            label.adjustsFontForContentSizeCategory = true
            label.numberOfLines = 0
            label.text = text
            label.textColor = secondary ? .secondaryLabel : .label
            column.addArrangedSubview(label)
        }
        paragraph("Nesquik Gram", .largeTitle)
        paragraph("Неофициальный клиент Telegram", .headline)
        paragraph("Для входа нужен собственный идентификатор приложения Telegram. На my.telegram.org откройте API development tools, создайте приложение для iOS и перенесите сюда два значения.", .body, true)
        let site = UIButton(type: .system)
        site.setTitle("Открыть my.telegram.org ↗", for: .normal)
        site.contentHorizontalAlignment = .leading
        site.addTarget(self, action: #selector(openSite), for: .touchUpInside)
        site.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
        column.addArrangedSubview(site)
        for field in [idField, hashField] {
            field.keyboardType = field === idField ? .numberPad : .asciiCapable
            field.placeholder = field === idField ? "API ID" : "API Hash"
            field.accessibilityLabel = field.placeholder
            field.isSecureTextEntry = field === hashField
            field.autocorrectionType = .no
            field.spellCheckingType = .no
            field.autocapitalizationType = .none
            field.returnKeyType = .done
            field.delegate = self
            field.backgroundColor = .secondarySystemGroupedBackground
            field.font = .preferredFont(forTextStyle: .body)
            field.layer.cornerRadius = 13
            field.leftView = UIView(frame: CGRect(x: 0, y: 0, width: 14, height: 1))
            field.leftViewMode = .always
            field.heightAnchor.constraint(greaterThanOrEqualToConstant: 52).isActive = true
            column.addArrangedSubview(field)
        }
        var config = UIButton.Configuration.filled()
        config.title = "Продолжить"
        config.cornerStyle = .capsule
        finish.configuration = config
        finish.heightAnchor.constraint(greaterThanOrEqualToConstant: 52).isActive = true
        finish.addTarget(self, action: #selector(save), for: .touchUpInside)
        column.addArrangedSubview(finish)
        warning.textColor = .systemRed
        warning.numberOfLines = 0
        warning.font = .preferredFont(forTextStyle: .footnote)
        column.addArrangedSubview(warning)
        paragraph("Параметры хранятся в связке ключей этого iPhone. Они используются для подключения к Telegram. Пароли, коды входа и данные Apple ID сюда вводить не нужно.", .footnote, true)
    }

    public func textFieldDidBeginEditing(_ textField: UITextField) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            guard let self, textField.isFirstResponder else { return }
            self.scroll.scrollRectToVisible(textField.convert(textField.bounds.insetBy(dx: 0, dy: -10), to: self.scroll), animated: true)
        }
    }

    public func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        textField.resignFirstResponder()
        return true
    }

    @objc private func openSite() {
        if let site = URL(string: "https://my.telegram.org/apps") { UIApplication.shared.open(site) }
    }

    @objc private func save() {
        view.endEditing(true)
        guard let id = Int32((idField.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)),
              let keys = NGAppKeys(id: id, hash: (hashField.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)) else {
            warning.text = "Проверьте API ID и API Hash. В первом поле укажите число, во втором — 32 символа от 0 до 9 и от a до f."
            return
        }
        guard keys.save() else {
            warning.text = "Связка ключей недоступна. Разблокируйте iPhone и повторите попытку."
            return
        }
        finish.isEnabled = false
        hashField.text = nil
        idField.text = nil
        completion(keys)
    }
}
