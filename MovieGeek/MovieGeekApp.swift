import SwiftUI
import Security

@main
struct MovieGeekApp: App {
    @State private var library = Library()

    var body: some Scene {
        WindowGroup {
            Group {
                if let catalog = library.catalog {
                    @Bindable var reminders = library.reminders
                    TabView {
                        Tab("Home", systemImage: "house") {
                            ExploreView(catalog: catalog)
                        }
                        Tab("Watched", systemImage: "eye") {
                            WatchedView()
                        }
                        Tab("Stats", systemImage: "chart.bar.fill") {
                            StatsView()
                        }
                        Tab("Settings", systemImage: "gearshape") {
                            SettingsView()
                        }
                    }
                    .id(catalog.id)
                    .task { await reminders.recoverNotifications() }
                    .sheet(item: $reminders.editor) { reminder in
                        MovieListEditor(movie: reminder.movie, list: .watched, existing: nil,
                                        startedAt: reminder.startedAt)
                    }
                } else {
                    TokenView(mode: .setup)
                }
            }
            .environment(library)
            .preferredColorScheme(.dark)
            .tint(.blurple)
        }
    }
}

@MainActor @Observable
final class Library {
    private(set) var catalog: Catalog?
    let lists: MovieLists
    let posters = PosterLoader()
    let reminders: WatchingReminders
    private let notificationDelegate: WatchingNotificationDelegate?

    private let tokenStore: TokenStore
    private let makeCatalog: (String) -> Catalog

    init() {
        var preferences = UserDefaults.standard
        var file = URL.applicationSupportDirectory.appending(path: "MovieLibrary.json")
        var store = TokenStore(account: "tmdb-read-token")
        var factory: (String) -> Catalog = { Catalog(token: $0) }
        var scheduler: any ReminderScheduling = SystemReminders()

        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-uiTesting") {
            scheduler = FixtureReminders()
            factory = Catalog.uiTest(token:)
            preferences = UserDefaults(suiteName: "MovieGeek.UITests")!
            file = URL.applicationSupportDirectory.appending(path: "UITestLibrary.json")
            store = TokenStore(account: "tmdb-ui-test")
            if ProcessInfo.processInfo.arguments.contains("-resetUITests") {
                try? store.save(nil)
                preferences.removeObject(forKey: MovieLists.orderKey)
                preferences.removeObject(forKey: WatchingReminders.storageKey)
                try? FileManager.default.removeItem(at: file)
            }
        }
        #endif

        makeCatalog = factory
        lists = MovieLists(file: file, defaults: preferences)
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-uiTesting"),
           ProcessInfo.processInfo.arguments.contains("-resetUITests"),
           let csv = ProcessInfo.processInfo.environment["fixture/watched.csv"] {
            do {
                let entries = try MovieCSV.parse(Data(csv.utf8))
                try lists.apply(lists.preview(entries))
            } catch {
                assertionFailure("Invalid UI test library: \(error)")
            }
        }
        #endif
        let reminders = WatchingReminders(scheduler: scheduler, defaults: preferences)
        self.reminders = reminders
        notificationDelegate = scheduler is SystemReminders ? WatchingNotificationDelegate(reminders: reminders) : nil
        tokenStore = store
        if let token = store.read(), !token.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            catalog = factory(token)
        }
    }

    func connect(_ input: String) async throws {
        let token = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !token.isEmpty else { throw CatalogError.unauthorized }
        let next = makeCatalog(token)
        try await next.validate()
        try Task.checkCancellation()
        try tokenStore.save(token)
        catalog = next
    }

    func disconnect() throws {
        try tokenStore.save(nil)
        catalog = nil
    }
}

private struct TokenStore {
    let account: String

    private var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: Bundle.main.bundleIdentifier ?? "MovieGeek",
         kSecAttrAccount as String: account]
    }

    func read() -> String? {
        var request = query
        request[kSecReturnData as String] = true
        var result: CFTypeRef?
        guard SecItemCopyMatching(request as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    func save(_ token: String?) throws {
        guard let token else {
            let status = SecItemDelete(query as CFDictionary)
            guard status == errSecSuccess || status == errSecItemNotFound else { throw CatalogError.keychain }
            return
        }
        let attributes: [String: Any] = [
            kSecValueData as String: Data(token.utf8),
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        ]
        var status = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if status == errSecItemNotFound {
            status = SecItemAdd(query.merging(attributes) { _, new in new } as CFDictionary, nil)
        }
        guard status == errSecSuccess else { throw CatalogError.keychain }
    }
}
