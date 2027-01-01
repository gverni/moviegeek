import SwiftUI

struct WatchingRow: View {
    let reminder: WatchingReminder
    @Environment(Library.self) private var library

    var body: some View {
        HStack(spacing: 4) {
            Button {
                library.reminders.editor = reminder
            } label: {
                HStack(spacing: 12) {
                    Artwork(path: reminder.movie.posterPath, kind: .poster)
                        .frame(width: 48, height: 72)
                        .clipShape(.rect(cornerRadius: 8))
                    VStack(alignment: .leading, spacing: 4) {
                        Text(reminder.movie.title).font(.headline)
                        Text("Started \(reminder.startedAt.formatted(date: .abbreviated, time: .shortened))")
                            .font(.caption).foregroundStyle(.secondary)
                        Label("Log viewing", systemImage: "eye")
                            .font(.subheadline.weight(.semibold)).foregroundStyle(Color.blurple)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("watching-\(reminder.id)")
            Menu {
                Button("Stop watching", systemImage: "stop.circle", role: .destructive) {
                    library.reminders.cancel(movieID: reminder.id)
                }
            } label: {
                Image(systemName: "ellipsis.circle").font(.title2).frame(width: 44, height: 44)
            }
            .accessibilityLabel("Watching options for \(reminder.movie.title)")
        }
        .padding(10)
        .background(Color.blurple.opacity(0.12), in: .rect(cornerRadius: 16))
    }
}

struct WatchingButton: View {
    let movie: Movie
    let runtime: Int?
    let loadingRuntime: Bool
    let watched: Bool
    let logViewing: () -> Void

    @Environment(Library.self) private var library
    @Environment(\.openURL) private var openURL
    @State private var explanation: WatchingReminder?
    @State private var denied = false
    @State private var failed = false
    @State private var scheduling = false

    private var active: WatchingReminder? { library.reminders.active[movie.id] }

    var body: some View {
        let title = active != nil ? "Watching" : (watched ? "Watch again" : "Watched")
        let icon = active != nil ? "play.fill" : (watched ? "arrow.clockwise" : "eye")
        HStack(spacing: 0) {
            Button(action: logViewing) {
                Label(title, systemImage: icon)
                    .font(.headline).lineLimit(1).minimumScaleFactor(0.75)
                    .padding(.leading, 10).padding(.trailing, 5)
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(active != nil ? "Mark as watched" : (watched ? title : MovieList.watched.addLabel))
            .accessibilityValue(active.map { $0.due > .now ? "Watching. Reminder at \($0.timeLabel)" : "Watching" } ?? "")
            Divider().frame(height: 22)
            Menu {
                if let active {
                    let upcoming = active.due > .now
                    Section(upcoming ? "Reminder at \(active.timeLabel)" : "Ready to log") {
                        Button(upcoming ? "Cancel reminder" : "Stop watching", systemImage: "bell.slash", role: .destructive) {
                            library.reminders.cancel(movieID: movie.id)
                        }
                    }
                } else {
                    Button {
                        start(WatchingReminder(movie: movie, runtime: runtime))
                    } label: {
                        Label("Watching now", systemImage: "play.fill")
                        Text(reminderHint)
                    }
                    .disabled(loadingRuntime)
                }
            } label: {
                Group {
                    if scheduling {
                        ProgressView().controlSize(.small)
                    } else {
                        Image(systemName: "chevron.down").font(.subheadline.bold())
                    }
                }
                .frame(width: 44, height: 50).contentShape(Rectangle())
            }
            .menuStyle(.button).buttonStyle(.plain)
            .menuIndicator(.hidden)
            .disabled(scheduling)
            .accessibilityLabel("Watching options")
            .accessibilityHint(active == nil ? "Start a movie reminder" : "Check or cancel your reminder")
        }
        .foregroundStyle(watched || active != nil ? Color.blurple : .white)
        .glassEffect(.regular.tint(active == nil ? nil : Color.blurple.opacity(0.18)))
        .alert("A reminder after the movie", isPresented: Binding(
            get: { explanation != nil }, set: { if !$0 { explanation = nil } }
        ), presenting: explanation) { reminder in
            Button("Continue") { start(reminder, afterExplanation: true) }
            Button("Not now", role: .cancel) {}
        } message: { reminder in
            Text("MovieGeek only uses notifications to remind you to log movies you mark as Watching. For \(movie.title), you’ll get one reminder around \(reminder.timeLabel). Saving a viewing cancels it.")
        }
        .alert("Movie reminders are off", isPresented: $denied) {
            Button("Open Settings") {
                if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("To set a reminder, allow notifications for MovieGeek in Settings. You can still log movies at any time.")
        }
        .alert("Couldn’t set a reminder", isPresented: $failed) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Please try again. Your watchlist and viewing history are unchanged.")
        }
    }

    private var reminderHint: String {
        if loadingRuntime { return "Checking runtime…" }
        guard let runtime, runtime > 0 else { return "Remind me in 3 hours" }
        return "Remind me 30 min after the movie"
    }

    private func start(_ reminder: WatchingReminder, afterExplanation: Bool = false) {
        guard !scheduling else { return }
        scheduling = true
        Task {
            defer { scheduling = false }
            switch await library.reminders.start(reminder, afterExplanation: afterExplanation) {
            case .explain: explanation = reminder
            case .denied: denied = true
            case .failed: failed = true
            case .scheduled, .cancelled: break
            }
        }
    }
}
