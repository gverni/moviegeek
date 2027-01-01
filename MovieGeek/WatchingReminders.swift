import Foundation
import Observation
import UserNotifications

struct WatchingReminder: Codable, Identifiable, Sendable {
    let movie: Movie
    let startedAt: Date
    var due: Date
    var id: Int { movie.id }
    var identifier: String { "watching.\(id)" }

    init(movie: Movie, runtime: Int?, now: Date = .now) {
        // Keep the local notification payload small and independent of a network connection.
        self.movie = Movie(id: movie.id, title: movie.title, releaseDate: movie.releaseDate,
                           voteAverage: movie.voteAverage, posterPath: movie.posterPath,
                           backdropPath: nil, overview: nil, runtime: runtime, genres: nil,
                           genreIds: nil, credits: nil)
        startedAt = now
        let minutes = runtime.flatMap { $0 > 0 ? Double($0) + 30 : nil } ?? 180
        due = now.addingTimeInterval(minutes * 60)
    }

    var timeLabel: String {
        due.formatted(date: Calendar.current.isDateInToday(due) ? .omitted : .abbreviated, time: .shortened)
    }

    func request(now: Date = .now) throws -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.categoryIdentifier = WatchingNotificationDelegate.category
        content.title = "Finished watching \(movie.title)?"
        content.body = "Log your viewing and add a rating or review."
        content.sound = .default
        content.userInfo = ["watching": try JSONEncoder().encode(self)]
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, due.timeIntervalSince(now)), repeats: false)
        return UNNotificationRequest(identifier: identifier, content: content, trigger: trigger)
    }

    static func from(_ request: UNNotificationRequest) -> Self? {
        guard request.content.categoryIdentifier == WatchingNotificationDelegate.category,
              let data = request.content.userInfo["watching"] as? Data,
              let reminder = try? JSONDecoder().decode(Self.self, from: data),
              reminder.identifier == request.identifier else { return nil }
        return reminder
    }
}

enum ReminderPermission { case undecided, allowed, denied }

protocol ReminderScheduling: Sendable {
    func permission() async -> ReminderPermission
    func askPermission() async throws -> Bool
    func schedule(_ reminder: WatchingReminder) async throws
    func outstanding() async -> [WatchingReminder]
    @MainActor func remove(_ identifier: String)
}

struct SystemReminders: ReminderScheduling {
    func permission() async -> ReminderPermission {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        switch settings.authorizationStatus {
        case .notDetermined: return .undecided
        case .authorized, .ephemeral, .provisional: return .allowed
        default: return .denied
        }
    }

    func askPermission() async throws -> Bool {
        try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
    }

    func schedule(_ reminder: WatchingReminder) async throws {
        try await UNUserNotificationCenter.current().add(reminder.request())
    }

    func outstanding() async -> [WatchingReminder] {
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests().compactMap(WatchingReminder.from)
        let delivered = await center.deliveredNotifications().compactMap { WatchingReminder.from($0.request) }
        return pending + delivered
    }

    func remove(_ identifier: String) {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [identifier])
        center.removeDeliveredNotifications(withIdentifiers: [identifier])
    }
}

@MainActor @Observable
final class WatchingReminders {
    enum Outcome { case explain, scheduled, denied, failed, cancelled }

    static let storageKey = "watchingSessions"
    private let scheduler: any ReminderScheduling
    private let defaults: UserDefaults
    private let needsRecovery: Bool
    private(set) var active: [Int: WatchingReminder] {
        didSet {
            if let data = try? JSONEncoder().encode(active) {
                defaults.set(data, forKey: Self.storageKey)
            }
        }
    }
    var editor: WatchingReminder?
    @ObservationIgnored private var scheduling = Set<Int>()
    @ObservationIgnored private var cancelled = Set<Int>()

    init(scheduler: any ReminderScheduling, defaults: UserDefaults) {
        self.scheduler = scheduler
        self.defaults = defaults
        let saved = defaults.data(forKey: Self.storageKey)
            .flatMap { try? JSONDecoder().decode([Int: WatchingReminder].self, from: $0) }
        needsRecovery = saved == nil
        active = saved ?? [:]
    }

    func recoverNotifications() async {
        // Pick up reminders scheduled before Watching was saved locally. A snoozed
        // request takes precedence over an older banner for the same movie.
        guard needsRecovery else { return }
        let outstanding = await scheduler.outstanding()
        var recovered = active
        for item in outstanding where !cancelled.contains(item.id) {
            if let current = recovered[item.id], current.due >= item.due { continue }
            recovered[item.id] = item
        }
        active = recovered
    }

    func start(_ reminder: WatchingReminder, afterExplanation: Bool = false) async -> Outcome {
        guard scheduling.insert(reminder.id).inserted else { return .cancelled }
        defer { scheduling.remove(reminder.id) }
        do {
            switch await scheduler.permission() {
            case .undecided:
                guard afterExplanation else { return .explain }
                guard try await scheduler.askPermission() else { return .denied }
            case .denied: return .denied
            case .allowed: break
            }
            guard scheduling.contains(reminder.id) else { return .cancelled }
            try await scheduler.schedule(reminder)
            guard scheduling.contains(reminder.id) else {
                scheduler.remove(reminder.identifier)
                return .cancelled
            }
            cancelled.remove(reminder.id)
            active[reminder.id] = reminder
            return .scheduled
        } catch {
            return .failed
        }
    }

    func cancel(movieID: Int) {
        if needsRecovery { cancelled.insert(movieID) }
        scheduling.remove(movieID)
        active[movieID] = nil
        scheduler.remove("watching.\(movieID)")
    }

    func respond(to reminder: WatchingReminder, action: String, now: Date = .now) async {
        if let current = active[reminder.id] {
            guard current.startedAt == reminder.startedAt, current.due == reminder.due else { return }
        } else {
            // A tap can consume a pre-update reminder before we can recover it.
            // Once local storage exists, a missing movie has already been cleared.
            guard needsRecovery, !cancelled.contains(reminder.id) else { return }
            active[reminder.id] = reminder
        }
        switch action {
        case UNNotificationDefaultActionIdentifier, WatchingNotificationDelegate.log:
            editor = reminder
        case WatchingNotificationDelegate.later:
            var delayed = reminder
            delayed.due = now.addingTimeInterval(30 * 60)
            _ = await start(delayed)
        default: break
        }
    }
}

final class WatchingNotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
    static let category = "MOVIE_CHECK_IN"
    static let log = "LOG_VIEWING"
    static let later = "REMIND_LATER"
    private let reminders: WatchingReminders

    init(reminders: WatchingReminders) {
        self.reminders = reminders
        super.init()
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        let log = UNNotificationAction(identifier: Self.log, title: "Mark as watched", options: [.foreground])
        let later = UNNotificationAction(identifier: Self.later, title: "Remind me in 30 minutes")
        center.setNotificationCategories([
            UNNotificationCategory(identifier: Self.category, actions: [log, later], intentIdentifiers: [])
        ])
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        guard WatchingReminder.from(notification.request) != nil else { return [] }
        return [.banner, .list, .sound]
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping @Sendable () -> Void) {
        let reminder = WatchingReminder.from(response.notification.request)
        let action = response.actionIdentifier
        // UIKit may restore the scene synchronously in completion on cold launch.
        // The async delegate bridge can call it from a cooperative worker thread.
        Task { @MainActor [reminders] in
            defer { completionHandler() }
            guard let reminder else { return }
            await reminders.respond(to: reminder, action: action)
        }
    }
}

#if DEBUG
@MainActor
final class FixtureReminders: ReminderScheduling {
    var status = ReminderPermission.undecided
    var requests: [String: WatchingReminder] = [:]
    func permission() async -> ReminderPermission { status }
    func askPermission() async throws -> Bool {
        status = .allowed
        return true
    }
    func schedule(_ reminder: WatchingReminder) async throws { requests[reminder.identifier] = reminder }
    func outstanding() async -> [WatchingReminder] { Array(requests.values) }
    func remove(_ identifier: String) { requests[identifier] = nil }
}
#endif
