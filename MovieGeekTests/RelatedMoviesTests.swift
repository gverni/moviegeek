import Foundation
import Testing
@testable import MovieGeek

struct RelatedMoviesTests {
    @Test func picksPeopleByIDAndCombinesRoles() throws {
        let data = """
        {"cast":[{"id":12,"name":"Sam","order":2,"character":"Host","credit_id":"a"},
                 {"id":11,"name":"Sam","order":1,"character":"Alex","credit_id":"b"},
                 {"id":11,"name":"Sam","order":3,"character":"Narrator","credit_id":"c"}],
         "crew":[{"id":11,"name":"Sam","job":"Director","profile_path":"/sam.jpg"},
                 {"id":11,"name":"Sam","job":"Screenplay"},
                 {"id":11,"name":"Sam","job":"Director"},
                 {"id":20,"name":"José","job":"Foley Artist"},
                 {"name":"Unknown","job":"Editor"}]}
        """
        let credits = try Catalog.decode(Credits.self, from: Data(data.utf8))
        let people = credits.collaborators
        #expect(people.map(\.id) == [11, 12, 20])
        #expect(people.first?.characters == ["Alex", "Narrator"])
        #expect(people.first?.jobs == ["Director", "Screenplay"])
        #expect(people.first?.profilePath == "/sam.jpg")
        #expect(people.filter { $0.matches("narrator") }.map(\.id) == [11])
        #expect(people.filter { $0.matches("foley") }.map(\.id) == [20])
        #expect(people.filter { $0.matches("Jose") }.map(\.id) == [20])
    }

    @Test func allSelectedPeopleMustBeCredited() async throws {
        let catalog = Catalog(token: "mock") { request in
            let url = try #require(request.url)
            #expect(url.path == "/3/discover/movie")
            let query = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
            #expect(query.contains(URLQueryItem(name: "with_people", value: "11,12,20")))
            #expect(query.contains(URLQueryItem(name: "page", value: "2")))
            #expect(query.contains(URLQueryItem(name: "include_adult", value: "false")))
            let body = #"{"results":[{"id":100,"title":"Source"},{"id":101,"title":"Match"}],"total_pages":3}"#
            let response = try #require(HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil))
            return (Data(body.utf8), response)
        }
        let results = try await catalog.relatedMovies(people: [20, 11, 12], excluding: 100, page: 2)
        #expect(results.results.map(\.id) == [101])
        #expect(results.totalPages == 3)
    }

    @Test func onePersonWithOnlyTheSourceMovie() async throws {
        let catalog = Catalog(token: "mock") { request in
            let url = try #require(request.url)
            #expect(url.query?.contains("with_people=42&") == true)
            let body = #"{"results":[{"id":100,"title":"Source"}],"total_pages":1}"#
            let response = try #require(HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil))
            return (Data(body.utf8), response)
        }
        let page = try await catalog.relatedMovies(people: [42], excluding: 100)
        #expect(page.results.isEmpty)
    }

    @Test func noSelectionSendsNoRequest() async throws {
        let catalog = Catalog(token: "mock") { _ in
            Issue.record("Empty selection sent a discovery request")
            throw CatalogError.unavailable
        }
        let page = try await catalog.relatedMovies(people: [], excluding: 100)
        #expect(page.results.isEmpty)
    }
}
