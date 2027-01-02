import Foundation
import Testing
@testable import MovieGeek

struct CatalogTests {
    @Test func sparseSearchResponse() throws {
        let json = #"{"total_pages":2,"results":[{"id":123,"title":"Film","poster_path":null,"release_date":"","genre_ids":[878,28,997]}]}"#
        let page = try Catalog.decode(SearchPage<Movie>.self, from: Data(json.utf8))
        #expect(page.totalPages == 2)
        let movie = try #require(page.results.first)
        #expect(movie.categories == ["Sci-Fi", "Action"])
        #expect(movie.year == nil)
        #expect(movie.credits == nil)
    }

    @Test func billingAndCrewRoles() throws {
        let response = """
        {"crew":[{"name":"A","job":"Writer"},{"name":"B","job":"Screenplay"},
                 {"name":"A","job":"Screenplay"},{"name":"C","job":"Novel"},
                 {"name":"D","job":"Director of Photography"},{"name":"E","job":"Camera Operator"}],
         "cast":[{"credit_id":"2","name":"Z","order":20},{"credit_id":"1","name":"Y","order":1}]}
        """
        let credits = try Catalog.decode(Credits.self, from: Data(response.utf8))
        #expect(credits.writers.map(\.name) == ["A", "B"])
        #expect(credits.cinematographers.map(\.name) == ["D"])
        #expect(credits.directors.isEmpty)
        #expect(credits.billedCast.map(\.name) == ["Y", "Z"])
    }

    @Test func tokenAndQueryEncoding() throws {
        let request = try Catalog(token: "test-token").request("search/movie", items: [
            URLQueryItem(name: "query", value: "A+B & #1")
        ])
        let url = try #require(request.url)
        #expect(url.absoluteString.contains("A%2BB%20%26%20%231"))
        #expect(!url.absoluteString.contains("test-token"))
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer test-token")
    }

    @Test func remoteSearchAndDetail() async throws {
        let catalog = Catalog(token: "mock") { request in
            let url = try #require(request.url)
            #expect(url.host == "api.themoviedb.org")
            #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer mock")
            let result: String
            switch url.path {
            case "/3/authentication":
                result = #"{"success":true}"#
            case "/3/search/movie":
                #expect(url.query?.contains("query=Dune") == true)
                #expect(url.query?.contains("page=2") == true)
                result = #"{"results":[{"id":438631,"title":"Dune"}],"total_pages":3}"#
            case "/3/movie/438631":
                #expect(url.query?.contains("append_to_response=credits") == true)
                result = #"{"id":438631,"title":"Dune","credits":{"crew":[{"job":"Director","name":"Denis Villeneuve"}],"cast":[]}}"#
            default:
                Issue.record("Unexpected endpoint")
                throw CatalogError.unavailable
            }
            let response = try #require(HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil))
            return (Data(result.utf8), response)
        }
        try await catalog.validate()
        let results = try await catalog.search("Dune", page: 2)
        let movie = try #require(results.results.first)
        let detail = try await catalog.detail(for: movie)
        #expect(detail.credits?.directors.map(\.name) == ["Denis Villeneuve"])
    }

    @Test func detailKeepsKnownPosterAndRejectsMismatchedMovie() async throws {
        let catalog = Catalog(token: "mock") { request in
            let url = try #require(request.url)
            let response = try #require(HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil))
            let json = #"{"id":1,"title":"Film","poster_path":null}"#
            return (Data(json.utf8), response)
        }
        let seed = #"{"id":1,"title":"Film","poster_path":"/existing.jpg"}"#
        let movie = try Catalog.decode(Movie.self, from: Data(seed.utf8))
        let detail = try await catalog.detail(for: movie)
        #expect(detail.posterPath == "/existing.jpg")

        let other = try Catalog.decode(Movie.self, from: Data(#"{"id":2,"title":"Other"}"#.utf8))
        await #expect(throws: CatalogError.unavailable) { try await catalog.detail(for: other) }
    }

    @Test func invalidToken() async {
        let catalog = Catalog(token: "invalid") { request in
            let url = try #require(request.url)
            let response = try #require(HTTPURLResponse(url: url, statusCode: 401, httpVersion: nil, headerFields: nil))
            return (Data(), response)
        }
        await #expect(throws: CatalogError.unauthorized) { try await catalog.validate() }
    }
}
