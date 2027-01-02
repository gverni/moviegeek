import Foundation
import Observation

enum MovieList: String, Identifiable, CaseIterable {
    case watchlist, watched
    var id: Self { self }
    var title: String { self == .watchlist ? "Watchlist" : "Watched" }
    var icon: String { self == .watchlist ? "bookmark" : "eye" }
    var addLabel: String { self == .watchlist ? "Add to watchlist" : "Add to watched" }
    var editLabel: String { self == .watchlist ? "Edit watchlist note" : "Edit viewing" }
    var removeLabel: String { self == .watchlist ? "Remove from watchlist" : "Delete viewing" }
}

enum WatchlistOrder: String, CaseIterable {
    case newest, oldest
    var title: String { self == .newest ? "Newest first" : "Oldest first" }
}

struct Viewing: Codable, Sendable {
    // Keep the calendar date stable when travelling.
    private let day: DateComponents
    let rating: Int?
    static let scores = 1...10

    init(date: Date, rating: Int?) {
        day = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: date)
        self.rating = rating.flatMap { Self.scores.contains($0) ? $0 : nil }
    }

    var date: Date { Calendar(identifier: .gregorian).date(from: day) ?? .distantPast }
    var year: Int { day.year ?? 0 }
    var month: Int { day.month ?? 0 }
    // Compare stored calendar days without constructing a Date for each sort comparison.
    var dayOrder: Int { year * 10_000 + month * 100 + (day.day ?? 0) }
    var dateLabel: String { date.formatted(.dateTime.day().month(.abbreviated).year()) }
}

struct MovieEntry: Codable, Identifiable, Sendable {
    let id: UUID
    fileprivate(set) var movie: Movie
    let note: String
    let viewing: Viewing?
    var savedAt: Date?
    var watchlistNote: String?
    var list: MovieList { viewing == nil ? .watchlist : .watched }

    init(id: UUID = UUID(), movie: Movie, note: String = "", viewing: Viewing? = nil,
         savedAt: Date? = nil, watchlistNote: String? = nil) {
        self.id = id
        self.movie = movie
        self.note = note.trimmingCharacters(in: .whitespacesAndNewlines)
        self.viewing = viewing
        self.savedAt = savedAt
        self.watchlistNote = watchlistNote
    }
}

@MainActor @Observable
final class MovieLists {
    static let orderKey = "watchlistOrder"
    private let defaults: UserDefaults
    var watchlistOrder: WatchlistOrder {
        didSet { defaults.set(watchlistOrder.rawValue, forKey: Self.orderKey) }
    }

    private let file: URL
    private var entries: [MovieEntry] = []
    private(set) var loadFailed = false

    init(file: URL, defaults: UserDefaults) {
        self.file = file
        self.defaults = defaults
        watchlistOrder = defaults.string(forKey: Self.orderKey).flatMap(WatchlistOrder.init(rawValue:)) ?? .newest
        do {
            if FileManager.default.fileExists(atPath: file.path) {
                entries = try JSONDecoder().decode([MovieEntry].self, from: Data(contentsOf: file))
            }
        } catch {
            loadFailed = true
        }
    }

    func entries(in list: MovieList) -> [MovieEntry] {
        let items = entries.filter { $0.list == list }
        if list == .watched {
            return items.sorted { ($0.viewing?.dayOrder ?? 0) > ($1.viewing?.dayOrder ?? 0) }
        }
        let newest = items.sorted { ($0.savedAt ?? .distantPast) > ($1.savedAt ?? .distantPast) }
        return watchlistOrder == .newest ? newest : Array(newest.reversed())
    }

    func history(for movie: Movie) -> [MovieEntry] {
        entries.filter { $0.movie.id == movie.id && $0.viewing != nil }
            .sorted { ($0.viewing?.dayOrder ?? 0) > ($1.viewing?.dayOrder ?? 0) }
    }

    func entry(for movie: Movie, in list: MovieList) -> MovieEntry? {
        entries.first { $0.movie.id == movie.id && $0.list == list }
    }

    func savedPoster(for movieID: Int) -> String? {
        entries.first { $0.movie.id == movieID && $0.movie.posterPath?.isEmpty == false }?.movie.posterPath
    }

    func savePoster(_ path: String, for movieID: Int) throws {
        guard !path.isEmpty else { return }
        // Merge into the latest entries, including any edits made during the request.
        var next = entries
        var changed = false
        for index in next.indices where next[index].movie.id == movieID && next[index].movie.posterPath?.isEmpty != false {
            next[index].movie.posterPath = path
            changed = true
        }
        if changed { try write(next) }
    }

    func save(_ entry: MovieEntry, at date: Date = .now) throws {
        var entry = entry
        if entry.movie.posterPath?.isEmpty != false {
            entry.movie.posterPath = savedPoster(for: entry.movie.id)
        }
        var next = entries
        if let index = next.firstIndex(where: {
            $0.id == entry.id || (entry.list == .watchlist && $0.list == .watchlist && $0.movie.id == entry.movie.id)
        }) {
            entry.savedAt = next[index].savedAt
            entry.watchlistNote = next[index].watchlistNote
            next[index] = entry
        } else {
            if entry.list == .watchlist {
                entry.savedAt = date
            } else if let index = next.firstIndex(where: { $0.movie.id == entry.movie.id && $0.list == .watchlist }) {
                let note = next.remove(at: index).note
                entry.watchlistNote = note.isEmpty ? nil : note
            }
            next.insert(entry, at: 0)
        }
        try write(next)
    }

    func remove(_ entry: MovieEntry) throws {
        try write(entries.filter { $0.id != entry.id })
    }

    func preview(_ incoming: [MovieEntry]) -> MovieImport {
        MovieImport(incoming: incoming, existing: entries)
    }

    @discardableResult
    func apply(_ plan: MovieImport) throws -> Int {
        // Keep any edits made in another window while this preview was open.
        let additions = preview(plan.additions).additions
        if !additions.isEmpty { try write(entries + additions) }
        return additions.count
    }

    private func write(_ next: [MovieEntry]) throws {
        guard !loadFailed else { throw CocoaError(.fileReadCorruptFile) }
        var bookmarks = Set<Int>()
        var ids = Set<UUID>()
        for entry in next {
            guard ids.insert(entry.id).inserted,
                  entry.viewing != nil || bookmarks.insert(entry.movie.id).inserted else {
                throw CocoaError(.fileWriteUnknown)
            }
        }
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(next).write(to: file, options: .atomic)
        entries = next
    }
}

struct MovieImport: Identifiable, Sendable {
    let id = UUID()
    let additions: [MovieEntry]
    let skipped: Int

    init(incoming: [MovieEntry], existing: [MovieEntry]) {
        var ids = Set(existing.map(\.id))
        var bookmarks = Set(existing.filter { $0.list == .watchlist }.map { $0.movie.id })
        additions = incoming.filter { entry in
            guard ids.insert(entry.id).inserted else { return false }
            return entry.viewing != nil || bookmarks.insert(entry.movie.id).inserted
        }
        skipped = incoming.count - additions.count
    }
}
