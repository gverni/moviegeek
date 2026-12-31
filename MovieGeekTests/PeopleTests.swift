import Foundation
import Testing
@testable import MovieGeek

struct PeopleTests {
    @Test func peopleSearchAndCombinedCredits() async throws {
        let catalog = Catalog(token: "mock") { request in
            let url = try #require(request.url)
            let query = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
            #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer mock")
            let body: String
            switch url.path {
            case "/3/search/person":
                #expect(query.contains(URLQueryItem(name: "query", value: "Zoë & Ana")))
                #expect(query.contains(URLQueryItem(name: "page", value: "2")))
                #expect(query.contains(URLQueryItem(name: "include_adult", value: "false")))
                body = #"{"results":[{"id":42,"name":"Zoë","known_for":[{"name":"Show"}]}],"total_pages":4}"#
            case "/3/person/42":
                #expect(query.contains(URLQueryItem(name: "append_to_response", value: "combined_credits")))
                body = #"{"id":42,"name":"Zoë","profile_path":null,"combined_credits":{"cast":[],"crew":[]}}"#
            default:
                Issue.record("Unexpected endpoint")
                throw CatalogError.unavailable
            }
            let response = try #require(HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil))
            return (Data(body.utf8), response)
        }
        let page = try await catalog.searchPeople("Zoë & Ana", page: 2)
        #expect(page.totalPages == 4)
        let result = try #require(page.results.first)
        #expect(result.knownFor?.first?.name == "Show")
        let detail = try await catalog.person(id: result.id)
        #expect(detail.combinedCredits?.sections.isEmpty == true)
    }

    @Test func groupsMultipleRolesWithoutLosingTitlesOrJobs() throws {
        let json = """
        {"cast":[{"media_type":"movie","id":9,"title":"Film","release_date":"2024-02-02","character":"Alice"},
                 {"media_type":"movie","id":9,"title":"Film","release_date":"2024-02-02","character":"Bob"},
                 {"media_type":"tv","id":9,"name":"Show","first_air_date":"2025-01-01","character":"Sam","episode_count":3}],
         "crew":[{"media_type":"movie","id":9,"title":"Film","department":"Directing","job":"Director"},
                 {"media_type":"movie","id":9,"title":"Film","department":"Writing","job":"Screenplay"},
                 {"media_type":"movie","id":9,"title":"Film","department":"Writing","job":"Screenplay"},
                 {"media_type":"movie","id":9,"title":"Film","department":"Writing","job":"Story"},
                 {"media_type":"movie","id":8,"title":"Unreleased","department":"Production","job":"Producer"},
                 {"media_type":"movie","id":7,"title":"Doc","department":"Sound","job":"Composer"}]}
        """
        let credits = try Catalog.decode(Filmography.self, from: Data(json.utf8))
        #expect(credits.titleCount == 4)
        let groups = Dictionary(uniqueKeysWithValues: credits.sections.map { ($0.id, $0.works) })
        #expect(groups["Acting"]?.map(\.title) == ["Show", "Film"])
        #expect(groups["Acting"]?.first?.roles == ["Sam · 3 episodes"])
        #expect(groups["Acting"]?.last?.roles == ["Alice", "Bob"])
        #expect(groups["Writing"]?.count == 1)
        #expect(groups["Writing"]?.first?.roles == ["Screenplay", "Story"])
        #expect(groups["Directing"]?.first?.movie?.id == 9)
        #expect(groups["Producing"]?.first?.date == "")
        #expect(groups["Sound"]?.first?.roles == ["Composer"])
    }

    @Test func peopleWithTheSameNameKeepSeparateIDs() throws {
        let json = """
        {"cast":[],"crew":[{"id":11,"name":"Sam","job":"Writer"},
                           {"id":12,"name":"Sam","job":"Screenplay"},
                           {"id":11,"name":"Samuel","job":"Screenplay"}]}
        """
        let credits = try Catalog.decode(Credits.self, from: Data(json.utf8))
        #expect(credits.writers.compactMap(\.id) == [11, 12])
    }
}
