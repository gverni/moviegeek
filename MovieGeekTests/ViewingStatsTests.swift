import Foundation
import Testing
@testable import MovieGeek

struct ViewingStatsTests {
    private func entry(_ id: Int, _ day: String, _ score: Int?) throws -> MovieEntry {
        let json = #"{"id":\#(id),"title":"Film \#(id)","vote_average":9.5}"#
        let movie = try Catalog.decode(Movie.self, from: Data(json.utf8))
        let date = try Date.ISO8601FormatStyle(timeZone: .current).year().month().day().parse(day)
        return MovieEntry(movie: movie, viewing: Viewing(date: date, rating: score))
    }

    @Test func everyViewingCountsButEachFilmRanksOnce() throws {
        let history = try [
            entry(1, "2026-03-01", nil), entry(2, "2026-02-24", 7), entry(1, "2026-02-22", 6),
            entry(1, "2025-12-30", 10), entry(3, "2025-01-02", 7)
        ]
        let stats = ViewingStats(history: history, year: nil)
        #expect(stats.years == [2026, 2025])
        #expect(stats.viewings.count == 5)
        #expect(stats.unique.map(\.movie.id) == [1, 2, 3])
        #expect(stats.ranked.map(\.movie.id) == [2, 3, 1])
        #expect(stats.ranked.last?.id == history[2].id)
        #expect(stats.average == 7.5)
        #expect(stats.activity == [2025: 2, 2026: 3])
        #expect(stats.distribution == [6: 1, 7: 2, 10: 1])
        #expect(stats.sevenShare == 0.5)
        #expect(stats.entries(for: .rating(7)).map(\.id) == [history[1].id, history[4].id])
        #expect(stats.entries(for: .year(2025)).count == 2)

        let year = ViewingStats(history: history, year: 2026)
        #expect(year.activity == [2: 2, 3: 1])
        #expect(year.entries(for: .month(2)).map(\.movie.id) == [2, 1])
        #expect(year.entries(for: .viewings).count == 3)
        #expect(year.entries(for: .unique).count == 2)
        #expect(year.entries(for: .rated).count == 2)
        #expect(year.average == 6.5)
        #expect(year.distribution == [6: 1, 7: 1])
        let previous = ViewingStats(history: history, year: 2025)
        #expect(previous.entries(for: .ranked).first?.viewing?.rating == 10)
        #expect(previous.sevenShare == 0.5)
    }

    @Test func emptyAndUnratedHistoryNeverUsesCommunityScores() throws {
        let item = try entry(1, "2024-02-29", nil)
        let bookmark = MovieEntry(movie: item.movie)
        let empty = ViewingStats(history: [bookmark], year: nil)
        #expect(empty.years.isEmpty && empty.viewings.isEmpty)
        let stats = ViewingStats(history: [item, bookmark], year: 2023)
        #expect(stats.year == nil)
        #expect(stats.viewings.count == 1)
        #expect(stats.average == nil)
        #expect(stats.sevenShare == 0)
        #expect(stats.distribution.isEmpty && stats.ranked.isEmpty)
    }

    @Test @MainActor func sameDayRewatchesAndEditsKeepLibraryOrder() throws {
        let key = UUID().uuidString
        let file = URL.temporaryDirectory.appending(path: key)
        let defaults = try #require(UserDefaults(suiteName: key))
        defer {
            try? FileManager.default.removeItem(at: file)
            defaults.removePersistentDomain(forName: key)
        }
        let lists = MovieLists(file: file, defaults: defaults)
        let first = try entry(1, "2026-01-01", 9)
        let second = try entry(1, "2026-01-01", 7)
        try lists.save(first)
        try lists.save(second)
        try lists.save(entry(2, "2025-12-31", 8))
        func stats() -> ViewingStats {
            ViewingStats(history: lists.entries(in: .watched), year: nil)
        }
        #expect(stats().ranked.map(\.movie.id) == [2, 1])
        #expect(stats().unique.first?.id == second.id)
        try lists.save(MovieEntry(id: second.id, movie: second.movie,
                                  viewing: Viewing(date: try #require(second.viewing?.date), rating: 10)))
        #expect(stats().ranked.first?.viewing?.rating == 10)
        #expect(stats().sevenShare == 0)
        try lists.remove(second)
        #expect(stats().ranked.first?.id == first.id)
        #expect(stats().viewings.count == 2)
    }
}
