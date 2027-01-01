import Foundation
import Testing
import UserNotifications
@testable import MovieGeek

@MainActor
struct WatchingReminderTests {
    private let defaults = UserDefaults(suiteName: "WatchingReminderTests-\(UUID())")!
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func reminder(_ runtime: Int? = 167, id: Int = 1) throws -> WatchingReminder {
        let json = #"{"id":\#(id),"title":"Dune","poster_path":"/poster.jpg"}"#
        let movie = try Catalog.decode(Movie.self, from: Data(json.utf8))
        return WatchingReminder(movie: movie, runtime: runtime, now: now)
    }

    @Test func runtimeIncludesHalfAnHourAndUsesThreeHourFallback() throws {
        let movie = try reminder()
        #expect(movie.due.timeIntervalSince(now) == 197 * 60)
        for runtime in [nil, 0, -1] as [Int?] {
            #expect(try reminder(runtime).due.timeIntervalSince(now) == 3 * 3600)
        }
        // Time spent responding to the permission sheet doesn't extend the movie.
        let request = try movie.request(now: now.addingTimeInterval(45))
        let trigger = try #require(request.trigger as? UNTimeIntervalNotificationTrigger)
        #expect(trigger.timeInterval == 197 * 60 - 45)
        #expect(!trigger.repeats)
        #expect(request.content.title.contains("Dune"))
        let restored = try #require(WatchingReminder.from(request))
        #expect(restored.id == movie.id)
        #expect(restored.movie.posterPath == movie.movie.posterPath)
        #expect(restored.due == movie.due)
        #expect(restored.startedAt == now)
    }

    @Test func firstSelectionExplainsBeforeRequestAndNextSelectionSkipsIt() async throws {
        defer { defaults.removeObject(forKey: WatchingReminders.storageKey) }
        let scheduler = TestScheduler()
        let reminders = WatchingReminders(scheduler: scheduler, defaults: defaults)
        await reminders.recoverNotifications()
        #expect(scheduler.prompts == 0)
        let first = try reminder()
        #expect(await reminders.start(first) == .explain)
        #expect(scheduler.prompts == 0)
        #expect(scheduler.scheduled.isEmpty)
        #expect(await reminders.start(first, afterExplanation: true) == .scheduled)
        #expect(await reminders.start(try reminder(id: 2)) == .scheduled)
        #expect(scheduler.prompts == 1)
        #expect(reminders.active.count == 2)
        let restored = WatchingReminders(scheduler: scheduler, defaults: defaults)
        await restored.recoverNotifications()
        #expect(restored.active[first.id]?.due == first.due)
        restored.cancel(movieID: first.id)
        #expect(restored.active[first.id] == nil)
        #expect(scheduler.scheduled.count == 1)
        #expect(restored.active[2] != nil)
    }

    @Test func denialDoesNotPromptAgainOrCreateAReminder() async throws {
        defer { defaults.removeObject(forKey: WatchingReminders.storageKey) }
        let scheduler = TestScheduler()
        scheduler.grant = false
        let reminders = WatchingReminders(scheduler: scheduler, defaults: defaults)
        let item = try reminder()
        #expect(await reminders.start(item, afterExplanation: true) == .denied)
        #expect(await reminders.start(item) == .denied)
        #expect(scheduler.prompts == 1)
        #expect(scheduler.scheduled.isEmpty)
        #expect(reminders.active.isEmpty)
        scheduler.status = .allowed
        scheduler.fail = true
        #expect(await reminders.start(item) == .failed)
        #expect(reminders.active.isEmpty)
    }

    @Test func survivesDeliveryDismissalAndRelaunchUntilCancelled() async throws {
        defer { defaults.removeObject(forKey: WatchingReminders.storageKey) }
        let scheduler = TestScheduler()
        scheduler.status = .allowed
        let item = try reminder()
        let reminders = WatchingReminders(scheduler: scheduler, defaults: defaults)
        #expect(await reminders.start(item) == .scheduled)
        scheduler.scheduled.removeAll()
        let restored = WatchingReminders(scheduler: scheduler, defaults: defaults)
        await restored.recoverNotifications()
        #expect(restored.active[item.id]?.startedAt == now)
        await restored.respond(to: item, action: UNNotificationDefaultActionIdentifier)
        #expect(restored.editor?.id == item.id)
        restored.editor = nil
        let reopened = WatchingReminders(scheduler: scheduler, defaults: defaults)
        #expect(reopened.active[item.id]?.movie.title == "Dune")
        scheduler.fail = true
        await reopened.respond(to: item, action: WatchingNotificationDelegate.later)
        #expect(reopened.active[item.id]?.due == item.due)
        reopened.cancel(movieID: item.id)
        await reopened.respond(to: item, action: UNNotificationDefaultActionIdentifier)
        #expect(reopened.editor == nil)
        let afterCancel = WatchingReminders(scheduler: scheduler, defaults: defaults)
        await afterCancel.respond(to: item, action: WatchingNotificationDelegate.log)
        #expect(afterCancel.editor == nil)
        #expect(afterCancel.active.isEmpty)
    }

    @Test func recoversPendingAndDeliveredOnlyOnce() async throws {
        defer { defaults.removeObject(forKey: WatchingReminders.storageKey) }
        let scheduler = TestScheduler()
        let item = try reminder()
        var delayed = item
        delayed.due.addTimeInterval(1800)
        scheduler.delivered = [item, try reminder(id: 2)]
        scheduler.scheduled[item.identifier] = delayed
        let reminders = WatchingReminders(scheduler: scheduler, defaults: defaults)
        await reminders.recoverNotifications()
        #expect(reminders.active.count == 2)
        #expect(reminders.active[item.id]?.due == delayed.due)
        await reminders.respond(to: item, action: WatchingNotificationDelegate.log)
        #expect(reminders.editor == nil)
        reminders.cancel(movieID: 2)
        let restored = WatchingReminders(scheduler: scheduler, defaults: defaults)
        await restored.recoverNotifications()
        #expect(restored.active[2] == nil)
    }

    @Test func coldLaunchTapRecoversMovieMissingFromNotificationCenter() async throws {
        defer { defaults.removeObject(forKey: WatchingReminders.storageKey) }
        let scheduler = TestScheduler()
        let item = try reminder()
        let reminders = WatchingReminders(scheduler: scheduler, defaults: defaults)
        await reminders.recoverNotifications()
        await reminders.respond(to: item, action: UNNotificationDefaultActionIdentifier)
        #expect(reminders.editor?.id == item.id)
        #expect(WatchingReminders(scheduler: scheduler, defaults: defaults).active[item.id]?.startedAt == now)
    }

    @Test func snoozeAndNotificationTapPreserveStartDate() async throws {
        defer { defaults.removeObject(forKey: WatchingReminders.storageKey) }
        let scheduler = TestScheduler()
        scheduler.status = .allowed
        let reminders = WatchingReminders(scheduler: scheduler, defaults: defaults)
        let item = try reminder()
        _ = await reminders.start(item)
        await reminders.respond(to: item, action: WatchingNotificationDelegate.later, now: item.due)
        #expect(reminders.editor == nil)
        let delayed = try #require(reminders.active[item.id])
        #expect(delayed.due.timeIntervalSince(item.due) == 1800)
        #expect(delayed.startedAt == item.startedAt)
        #expect(scheduler.scheduled.count == 1)
        for action in [UNNotificationDefaultActionIdentifier, WatchingNotificationDelegate.log] {
            await reminders.respond(to: delayed, action: action)
            #expect(reminders.editor?.movie.id == item.movie.id)
            #expect(reminders.editor?.startedAt == item.startedAt)
            reminders.editor = nil
            #expect(reminders.active[item.id]?.due == delayed.due)
        }
        #expect(scheduler.prompts == 0)
    }
}

@MainActor
private final class TestScheduler: ReminderScheduling {
    var status = ReminderPermission.undecided
    var grant = true
    var fail = false
    var prompts = 0
    var scheduled: [String: WatchingReminder] = [:]

    func permission() async -> ReminderPermission { status }
    func askPermission() async throws -> Bool {
        prompts += 1
        status = grant ? .allowed : .denied
        return grant
    }
    func schedule(_ reminder: WatchingReminder) async throws {
        if fail { throw CocoaError(.fileWriteUnknown) }
        scheduled[reminder.identifier] = reminder
    }
    var delivered: [WatchingReminder] = []
    func outstanding() async -> [WatchingReminder] { Array(scheduled.values) + delivered }
    func remove(_ identifier: String) { scheduled[identifier] = nil }
}
