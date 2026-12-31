import Foundation
import Testing
@testable import MovieGeek

@MainActor
struct MovieListsTests {
    private func withStorage(_ test: (URL, UserDefaults, Movie) throws -> Void) throws {
        let key = "MovieListsTests-\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: key))
        let file = URL.temporaryDirectory.appending(path: key)
        defer {
            defaults.removePersistentDomain(forName: key)
            try? FileManager.default.removeItem(at: file)
        }
        let movie = try Catalog.decode(Movie.self, from: Data(#"{"id":1,"title":"Arrival"}"#.utf8))
        try test(file, defaults, movie)
    }

    @Test func editsWatchlistWithoutDuplicates() throws {
        try withStorage { file, defaults, movie in
            let lists = MovieLists(file: file, defaults: defaults)
            try lists.save(MovieEntry(movie: movie))
            try lists.save(MovieEntry(movie: movie, note: "  Sam recommended this.  "))
            let reloaded = MovieLists(file: file, defaults: defaults)
            #expect(reloaded.entries(in: .watchlist).count == 1)
            #expect(reloaded.entry(for: movie, in: .watchlist)?.note == "Sam recommended this.")
        }
    }

    @Test func watchingMovesMovieAndPreservesOriginalNote() throws {
        try withStorage { file, defaults, movie in
            let date = Date.now.addingTimeInterval(-86400 * 20)
            let lists = MovieLists(file: file, defaults: defaults)
            try lists.save(MovieEntry(movie: movie, note: "A podcast"))
            try lists.save(MovieEntry(movie: movie, note: "Great ending", viewing: Viewing(date: date, rating: 8)))
            let reloaded = MovieLists(file: file, defaults: defaults)
            #expect(reloaded.entry(for: movie, in: .watchlist) == nil)
            let entry = try #require(reloaded.entry(for: movie, in: .watched))
            let viewing = try #require(entry.viewing)
            #expect(Calendar.current.isDate(viewing.date, inSameDayAs: date))
            #expect(viewing.rating == 8)
            #expect(entry.note == "Great ending")
            #expect(entry.watchlistNote == "A podcast")
            try reloaded.save(MovieEntry(movie: movie, note: "Watch again"))
            try reloaded.save(MovieEntry(id: entry.id, movie: movie, note: "Updated review", viewing: viewing))
            #expect(reloaded.entry(for: movie, in: .watchlist)?.note == "Watch again")
            #expect(reloaded.entry(for: movie, in: .watched)?.watchlistNote == "A podcast")
            #expect(reloaded.entries(in: .watched).count == 1)
        }
    }

    @Test func optionalFieldsCanBeCleared() throws {
        try withStorage { file, defaults, movie in
            let lists = MovieLists(file: file, defaults: defaults)
            try lists.save(MovieEntry(movie: movie))
            try lists.save(MovieEntry(movie: movie, note: "Good", viewing: Viewing(date: .now, rating: 10)))
            let saved = try #require(lists.entries(in: .watched).first)
            try lists.save(MovieEntry(id: saved.id, movie: movie, note: "  ", viewing: Viewing(date: .now, rating: nil)))
            let reloaded = MovieLists(file: file, defaults: defaults)
            #expect(reloaded.entries(in: .watched).count == 1)
            let entry = try #require(reloaded.entry(for: movie, in: .watched))
            #expect(entry.note.isEmpty)
            #expect(entry.viewing?.rating == nil)
            #expect(entry.watchlistNote == nil)
            #expect(reloaded.entries(in: .watchlist).isEmpty)
        }
    }

    @Test func ratingSupportsAllTenScores() {
        let values = (0...11).compactMap { Viewing(date: .now, rating: $0).rating }
        #expect(values == Array(1...10))
    }

    @Test func sortsByOriginalSaveDateAndRemembersDirection() throws {
        try withStorage { file, defaults, movie in
            let second = try Catalog.decode(Movie.self, from: Data(#"{"id":2,"title":"Dune"}"#.utf8))
            let lists = MovieLists(file: file, defaults: defaults)
            let time = Date(timeIntervalSince1970: 1_700_000_000)
            try lists.save(MovieEntry(movie: movie), at: time)
            try lists.save(MovieEntry(movie: second), at: time.addingTimeInterval(-5))
            try lists.save(MovieEntry(movie: second, note: "Updated"), at: time.addingTimeInterval(60))
            #expect(lists.entries(in: .watchlist).map(\.movie.id) == [1, 2])
            lists.watchlistOrder = .oldest
            let reloaded = MovieLists(file: file, defaults: defaults)
            #expect(reloaded.entries(in: .watchlist).map(\.movie.id) == [2, 1])
            #expect(reloaded.entry(for: second, in: .watchlist)?.savedAt == time.addingTimeInterval(-5))
            try reloaded.remove(#require(reloaded.entry(for: second, in: .watchlist)))
            try reloaded.save(MovieEntry(movie: second), at: time.addingTimeInterval(120))
            #expect(reloaded.entries(in: .watchlist).map(\.movie.id) == [1, 2])
            #expect(reloaded.entry(for: second, in: .watchlist)?.savedAt == time.addingTimeInterval(120))
        }
    }

    @Test func rewatchesAreIndependentAndSortedByViewingDate() throws {
        try withStorage { file, defaults, movie in
            let lists = MovieLists(file: file, defaults: defaults)
            let recent = MovieEntry(movie: movie, note: "Good", viewing: Viewing(date: .now, rating: 8))
            let earlier = Date.now.addingTimeInterval(-86400 * 4)
            try lists.save(recent)
            try lists.save(MovieEntry(movie: movie, note: "See it again"))
            try lists.save(MovieEntry(movie: movie, note: "First time", viewing: Viewing(date: earlier, rating: 5)))
            let reloaded = MovieLists(file: file, defaults: defaults)
            let history = reloaded.history(for: movie)
            #expect(history.map(\.note) == ["Good", "First time"])
            #expect(history.last?.watchlistNote == "See it again")
            #expect(reloaded.entries(in: .watchlist).isEmpty)
            let first = try #require(history.last)
            try reloaded.save(MovieEntry(id: first.id, movie: movie, note: "Edited", viewing: Viewing(date: .now, rating: 7)))
            #expect(reloaded.history(for: movie).map(\.note) == ["Edited", "Good"])
            try reloaded.remove(recent)
            #expect(reloaded.history(for: movie).map(\.id) == [first.id])
            #expect(reloaded.history(for: movie).first?.watchlistNote == "See it again")
            try reloaded.remove(first)
            #expect(reloaded.history(for: movie).isEmpty)
        }
    }

    @Test func unreadableListsCannotBeOverwritten() throws {
        try withStorage { file, defaults, movie in
            let broken = Data("unreadable".utf8)
            try broken.write(to: file)
            let lists = MovieLists(file: file, defaults: defaults)
            #expect(lists.loadFailed)
            #expect(throws: CocoaError.self) { try lists.save(MovieEntry(movie: movie)) }
            #expect(try Data(contentsOf: file) == broken)
        }
    }
}
