import Foundation
import Testing
@testable import MovieGeek

@MainActor
struct MoviePosterTests {
    private actor Requests {
        private(set) var count = 0

        func respond(to request: URLRequest, results: [String]) throws -> (Data, URLResponse) {
            let url = try #require(request.url)
            #expect(url.path == "/3/movie/438631")
            #expect(url.query?.contains("credits") == false)
            let index = count
            count += 1
            guard results.indices.contains(index) else {
                Issue.record("Unexpected extra poster request")
                throw CatalogError.unavailable
            }
            let response = try #require(HTTPURLResponse(url: url, statusCode: results[index].isEmpty ? 503 : 200,
                                                       httpVersion: nil, headerFields: nil))
            return (Data(results[index].utf8), response)
        }
    }

    private func sample() throws -> [MovieEntry] {
        let text = """
        Viewing ID,TMDB ID,Title,Release year,TMDB URL,Poster path,TMDB score,Date watched,Rating out of 10,Review,Original watchlist note
        550e8400-e29b-41d4-a716-446655440000,438631,Dune,2021,,,,2025-03-08,8,Great score,Recommended by Sam
        550e8400-e29b-41d4-a716-446655440001,438631,Dune,2021,,,,2026-01-01,9,Even better,
        """
        return try MovieCSV.parse(Data(text.utf8))
    }

    @Test func fillsAlreadyImportedViewingsAndBookmarksOnce() async throws {
        let file = URL.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        let prefs = try #require(UserDefaults(suiteName: file.lastPathComponent))
        let original = try sample()
        let movie = try #require(original.first).movie
        let store = MovieLists(file: file, defaults: prefs)
        try store.apply(store.preview(original))
        try store.save(MovieEntry(movie: movie, note: "Again!"))
        let lists = MovieLists(file: file, defaults: prefs)
        let requests = Requests()
        let catalog = Catalog(token: "test") { request in
            try await requests.respond(to: request, results: [#"{"id":438631,"poster_path":"/dune.jpg"}"#])
        }
        let loader = PosterLoader()
        let topMovie = try #require(ViewingStats(history: lists.entries(in: .watched), year: 2025).ranked.first).movie
        #expect(topMovie.posterPath == nil)
        async let ranked: Void = loader.load(topMovie.id, catalog: catalog, lists: lists)
        async let watched: Void = loader.load(movie.id, catalog: catalog, lists: lists)
        async let bookmarked: Void = loader.load(movie.id, catalog: catalog, lists: lists)
        _ = await (ranked, watched, bookmarked)
        let reloaded = MovieLists(file: file, defaults: prefs)
        await PosterLoader().load(movie.id, catalog: catalog, lists: reloaded)
        #expect(await requests.count == 1)
        let history = reloaded.history(for: movie)
        let stats = ViewingStats(history: history, year: nil)
        #expect(stats.ranked.first?.movie.posterPath == "/dune.jpg")
        #expect(stats.entries(for: .year(2025)).first?.movie.posterPath == "/dune.jpg")
        #expect(history.map(\.movie.posterPath) == ["/dune.jpg", "/dune.jpg"])
        #expect(history.map(\.id) == original.reversed().map(\.id))
        #expect(history.map(\.viewing?.rating) == [9, 8])
        #expect(history.map(\.note) == ["Even better", "Great score"])
        #expect(history.last?.watchlistNote == "Recommended by Sam")
        let bookmark = try #require(reloaded.entry(for: movie, in: .watchlist))
        #expect(bookmark.movie.posterPath == "/dune.jpg")
        #expect(bookmark.note == "Again!")
        let csv = MovieCSV(list: .watched, entries: history)
        #expect(try MovieCSV.parse(csv.data).first?.movie.posterPath == "/dune.jpg")
        // The editor may have opened before the poster arrived.
        try reloaded.save(original[0])
        #expect(reloaded.history(for: movie).last?.movie.posterPath == "/dune.jpg")
    }

    @Test func unsavedMoviesShareOneLookupAndCanBeSavedLater() async throws {
        let file = URL.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        let prefs = try #require(UserDefaults(suiteName: file.lastPathComponent))
        let lists = MovieLists(file: file, defaults: prefs)
        let movie = try #require(sample().first).movie
        let requests = Requests()
        let catalog = Catalog(token: "test") { request in
            try await requests.respond(to: request, results: [#"{"id":438631,"poster_path":"/dune.jpg"}"#])
        }
        let loader = PosterLoader()
        async let search: Void = loader.load(movie.id, catalog: catalog, lists: lists)
        async let credit: Void = loader.load(movie.id, catalog: catalog, lists: lists)
        _ = await (search, credit)
        #expect(loader.path(for: movie, lists: lists) == "/dune.jpg")
        #expect(!FileManager.default.fileExists(atPath: file.path))

        try lists.apply(lists.preview(try sample()))
        await loader.load(movie.id, catalog: catalog, lists: lists)
        #expect(await requests.count == 1)
        #expect(lists.history(for: movie).map(\.movie.posterPath) == ["/dune.jpg", "/dune.jpg"])
        #expect(PosterLoader().path(for: movie, lists: lists) == "/dune.jpg")
    }

    @Test func detailsAndResultsSupplyPostersWithoutAnotherRequest() async throws {
        let file = URL.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        let prefs = try #require(UserDefaults(suiteName: file.lastPathComponent))
        let lists = MovieLists(file: file, defaults: prefs)
        let entries = try sample()
        try lists.apply(lists.preview(entries))
        var detail = try #require(entries.first).movie
        detail.posterPath = ""
        let reminder = WatchingReminder(movie: detail, runtime: nil)
        let loader = PosterLoader()
        let catalog = Catalog(token: "test") { _ in
            Issue.record("Unexpected extra poster lookup")
            throw CatalogError.unavailable
        }
        loader.recordDetail(detail, lists: lists)
        await loader.load(detail.id, catalog: catalog, lists: lists)
        #expect(loader.path(for: detail, lists: lists) == nil)

        loader.remember("/result.jpg", for: detail.id, lists: lists)
        #expect(loader.path(for: reminder.movie, lists: lists) == "/result.jpg")
        #expect(lists.history(for: detail).map(\.movie.posterPath) == ["/result.jpg", "/result.jpg"])
        detail.posterPath = "/detail.jpg"
        loader.recordDetail(detail, lists: lists)
        #expect(loader.path(for: detail, lists: lists) == "/detail.jpg")
        #expect(lists.savedPoster(for: detail.id) == "/result.jpg")
    }

    @Test func retryAfterFailureAndAvoidRepeatLookupsForMissingPosters() async throws {
        let file = URL.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        let lists = MovieLists(file: file, defaults: .standard)
        try lists.apply(lists.preview(try sample()))
        let requests = Requests()
        let catalog = Catalog(token: "test") { request in
            try await requests.respond(to: request, results: ["", #"{"id":438631,"poster_path":null}"#])
        }
        let loader = PosterLoader()
        for _ in 0..<3 {
            await loader.load(438631, catalog: catalog, lists: lists)
        }
        #expect(await requests.count == 2)
        #expect(lists.savedPoster(for: 438631) == nil)
        #expect(lists.entries(in: .watched).count == 2)
    }
}
