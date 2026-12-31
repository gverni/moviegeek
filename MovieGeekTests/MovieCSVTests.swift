import Foundation
import Testing
@testable import MovieGeek

@MainActor
struct MovieCSVTests {
    // Keep these examples in sync with MovieGeek-Conversion-Prompt.md.
    private let watched = """
        Viewing ID,TMDB ID,Title,Release year,TMDB URL,Poster path,TMDB score,Date watched,Rating out of 10,Review,Original watchlist note
        550e8400-e29b-41d4-a716-446655440000,157336,Interstellar,2014,https://www.themoviedb.org/movie/157336,,,2021-04-09,8,"Great score, especially the organ.",Recommended by Sam
        550e8400-e29b-41d4-a716-446655440001,157336,Interstellar,2014,https://www.themoviedb.org/movie/157336,,,2025-11-17,10,"Even better in IMAX.",
        """
    private let watchlist = """
        Watchlist ID,TMDB ID,Title,Release year,TMDB URL,Poster path,TMDB score,Saved at (UTC),Watchlist note
        550e8400-e29b-41d4-a716-446655440002,438631,Dune,2021,https://www.themoviedb.org/movie/438631,,,2025-11-19T13:30:00Z,"Someone said ""see it on a big screen""."
        """

    private func store(_ file: URL) throws -> MovieLists {
        MovieLists(file: file, defaults: try #require(UserDefaults(suiteName: file.lastPathComponent)))
    }

    @Test func promptExamplesImportTogetherAndSurviveRelaunch() async throws {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appending(path: "lists.json")
        let a = folder.appending(path: "a.csv"), b = folder.appending(path: "b.csv")
        try watched.write(to: a, atomically: true, encoding: .utf8)
        try watchlist.write(to: b, atomically: true, encoding: .utf8)
        let lists = try store(file)
        let records = try await MovieCSV.read([a, b])
        let plan = lists.preview(records + records)
        #expect(plan.additions.count == 3)
        #expect(plan.skipped == 3)
        #expect(lists.entries(in: .watched).isEmpty)
        #expect(try lists.apply(plan) == 3)
        let loaded = try store(file)
        #expect(loaded.entries(in: .watched).map(\.viewing?.rating) == [10, 8])
        #expect(loaded.entries(in: .watched).last?.watchlistNote == "Recommended by Sam")
        let bookmark = try #require(loaded.entries(in: .watchlist).first)
        #expect(bookmark.savedAt?.ISO8601Format() == "2025-11-19T13:30:00Z")
        #expect(bookmark.note == "Someone said \"see it on a big screen\".")
        #expect(loaded.preview(records).skipped == 3)
        #expect(try loaded.apply(plan) == 0)
        try "invalid".write(to: b, atomically: true, encoding: .utf8)
        await #expect(throws: MovieCSV.ImportError.self) { try await MovieCSV.read([a, b]) }
    }

    @Test func exportAndRestoreSameDayRewatchesAndRewatchBookmark() throws {
        let file = URL.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        let movie = try Catalog.decode(Movie.self, from: Data(
            #"{"id":1,"title":"Café, \"Après\"","release_date":"2008-07-15","poster_path":"/abc123.jpg","vote_average":8.25}"#.utf8))
        let day = try #require(Calendar(identifier: .gregorian).date(from: DateComponents(year: 2024, month: 2, day: 29)))
        let lists = try store(file)
        try lists.save(MovieEntry(movie: movie, note: "=1+1"))
        try lists.save(MovieEntry(movie: movie, note: "Line 1\r\nLine 2\n🍿", viewing: Viewing(date: day, rating: 7)))
        try lists.save(MovieEntry(movie: movie, note: "'A classic'", viewing: Viewing(date: day, rating: nil)))
        let date = Date(timeIntervalSince1970: 1_700_000_000.625)
        try lists.save(MovieEntry(movie: movie, note: "'=a"), at: date)
        let history = lists.entries(in: .watched)
        let csv = MovieCSV(list: .watched, entries: history + lists.entries(in: .watchlist))
        let text = String(decoding: csv.data, as: UTF8.self)
        #expect(text.contains("\"'=1+1\""))
        #expect(text.contains("2024-02-29"))
        let imported = try MovieCSV.parse(csv.data)
        #expect(imported.count == 2)
        #expect(imported.map(\.id) == history.map(\.id))
        #expect(imported.map(\.note) == history.map(\.note))
        #expect(imported.last?.watchlistNote == "=1+1")
        #expect(imported.map(\.viewing?.rating) == [nil, 7])
        #expect(imported.first?.viewing?.date == day)
        #expect(imported.first?.movie.title == movie.title)
        #expect(imported.first?.movie.year == "2008")
        #expect(imported.first?.movie.posterPath == movie.posterPath)
        #expect(imported.first?.movie.voteAverage == movie.voteAverage)
        let bookmarks = MovieCSV(list: .watchlist, entries: lists.entries(in: .watchlist))
        let items = try MovieCSV.parse(bookmarks.data)
        #expect(items.first?.savedAt == date)
        #expect(items.first?.note == "'=a")
        let other = URL.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: other) }
        let restored = try store(other)
        try restored.apply(restored.preview(items + imported))
        #expect(restored.history(for: movie).map(\.id) == history.map(\.id))
        #expect(restored.entries(in: .watchlist).count == 1)
    }

    @Test func preservesLocalChangesAndSkipsDuplicateBookmarks() throws {
        let file = URL.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        let lists = try store(file)
        let items = try MovieCSV.parse(Data(watched.utf8))
        let existing = try #require(items.first)
        try lists.save(MovieEntry(id: existing.id, movie: existing.movie, note: "Local review", viewing: existing.viewing))
        let saved = try MovieCSV.parse(Data(watchlist.utf8))
        let bookmark = try #require(saved.first)
        try lists.save(MovieEntry(movie: bookmark.movie, note: "Local note"))
        let plan = lists.preview(items + saved)
        #expect(plan.skipped == 2)
        #expect(try lists.apply(plan) == 1)
        #expect(lists.entries(in: .watchlist).first?.note == "Local note")
        #expect(lists.entries(in: .watched).last?.note == "Local review")
    }

    @Test func invalidImportsFailWithNoPartialResults() throws {
        let broken = [
            "", "Title,Year\nInterstellar,2014", watched + "\nshort,row",
            watched.replacingOccurrences(of: "2021-04-09", with: "2021-02-29"),
            watched.replacingOccurrences(of: ",8,", with: ",11,"),
            watched.replacingOccurrences(of: "550e8400", with: "badID"),
            watched.replacingOccurrences(of: ",157336,", with: ",0,"),
            watchlist.replacingOccurrences(of: "13:30:00", with: "25:30:00"),
            watchlist + "\"", watchlist + "trailing text"
        ]
        for csv in broken {
            #expect(throws: MovieCSV.ImportError.self) { try MovieCSV.parse(Data(csv.utf8)) }
        }
        #expect(try MovieCSV.parse(Data(("\u{feff}" + watched + "\n").utf8)).count == 2)
    }
}
