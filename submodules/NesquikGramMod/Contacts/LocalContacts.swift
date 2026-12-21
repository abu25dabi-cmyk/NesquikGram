import UIKit
import TelegramCore
import SwiftSignalKit
import AccountContext
import TelegramPresentationData
import TelegramStringFormatting
import NesquikGramMod

/// Existing Telegram contacts only. No Contacts permission, sync, invite, or
/// message sender. The action receives the id and title for a local preview.
public final class NGContactsController: UITableViewController, UISearchResultsUpdating {
    public typealias Select = (UIViewController, Int64, String) -> Void
    private let context: AccountContext
    private let selection: Select
    private let request = MetaDisposable()
    private let search = UISearchController(searchResultsController: nil)
    private var contacts: [(Int64, String)] = []
    private var visible: [(Int64, String)] = []

    public init(context: AccountContext, selection: @escaping Select) {
        self.context = context
        self.selection = selection
        super.init(style: .insetGrouped)
        title = "Выберите получателя"
        navigationItem.backButtonTitle = "Назад"
    }
    required init?(coder: NSCoder) { return nil }

    public override func viewDidLoad() {
        super.viewDidLoad()
        if navigationController?.viewControllers.first === self {
            navigationItem.leftBarButtonItem = UIBarButtonItem(barButtonSystemItem: .close, target: self, action: #selector(close))
        }
        navigationItem.searchController = search
        navigationItem.hidesSearchBarWhenScrolling = false
        definesPresentationContext = true
        search.obscuresBackgroundDuringPresentation = false
        search.searchResultsUpdater = self
        search.searchBar.placeholder = "Поиск контактов"
        let theme = context.sharedContext.currentPresentationData.with { $0 }
        request.set((context.engine.data.get(TelegramEngine.EngineData.Item.Contacts.List(includePresences: false))
            |> deliverOnMainQueue).start(next: { [weak self] list in
                guard let self else { return }
                self.contacts = list.peers.compactMap { peer -> (Int64, String)? in
                    guard case let .user(user) = peer, user.id != self.context.account.peerId, user.botInfo == nil else { return nil }
                    let name = peer.displayTitle(strings: theme.strings, displayOrder: theme.nameDisplayOrder)
                    return name.isEmpty ? nil : (peer.id.toInt64(), name)
                }.sorted { $0.1.localizedCaseInsensitiveCompare($1.1) == .orderedAscending }
                self.updateSearchResults(for: self.search)
            }))
    }

    @objc private func close() { dismiss(animated: true) }

    public func updateSearchResults(for searchController: UISearchController) {
        let term = searchController.searchBar.text ?? ""
        visible = term.isEmpty ? contacts : contacts.filter { $0.1.localizedStandardContains(term) }
        tableView.reloadData()
    }

    public override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        "Только на этом устройстве"
    }

    public override func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? {
        visible.isEmpty ? "Контакты не найдены" : "Получатель ничего не увидит. В Telegram ничего не отправится."
    }

    public override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { visible.count }

    public override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "person") ?? UITableViewCell(style: .default, reuseIdentifier: "person")
        var content = cell.defaultContentConfiguration()
        let title = visible[indexPath.row].1
        content.text = title
        content.image = UIImage(systemName: "person.crop.circle.fill", withConfiguration: UIImage.SymbolConfiguration(pointSize: 34))
        content.imageProperties.tintColor = NGStore.shared.appearance.accent.color
        cell.contentConfiguration = content
        cell.accessoryType = .disclosureIndicator
        return cell
    }

    public override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        guard visible.indices.contains(indexPath.row), context.account.id.int64 == NGStore.shared.account else { return }
        let (id, name) = visible[indexPath.row]
        search.isActive = false
        selection(self, id, name)
    }

    deinit { request.dispose() }
}
