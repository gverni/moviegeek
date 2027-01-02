import Foundation

enum CatalogError: LocalizedError {
    case unauthorized, busy, unavailable, keychain

    var errorDescription: String? {
        switch self {
        case .unauthorized: "TMDB rejected the token. Check your API Read Access Token and try again."
        case .busy: "TMDB is busy. Try again in a minute."
        case .unavailable: "Couldn’t load data from TMDB. Please try again."
        case .keychain: "Couldn’t update the token in Keychain. Unlock your device and try again."
        }
    }
}

struct Catalog: Sendable {
    typealias Transport = @Sendable (URLRequest) async throws -> (Data, URLResponse)
    private let token: String
    private let transport: Transport
    let id = UUID()

    init(token: String, transport: @escaping Transport = { try await URLSession.shared.data(for: $0) }) {
        self.token = token
        self.transport = transport
    }

    static func decode<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try decoder.decode(type, from: data)
    }

    func search(_ text: String, page: Int = 1) async throws -> SearchPage<Movie> {
        try await fetch("search/movie", items: searchItems(text, page: page))
    }

    func searchPeople(_ text: String, page: Int = 1) async throws -> SearchPage<Person> {
        try await fetch("search/person", items: searchItems(text, page: page))
    }

    func person(id: Int) async throws -> Person {
        try await fetch("person/\(id)", items: [URLQueryItem(name: "append_to_response", value: "combined_credits")])
    }

    private func searchItems(_ text: String, page: Int) -> [URLQueryItem] {
        [
            URLQueryItem(name: "query", value: text),
            URLQueryItem(name: "page", value: String(page)),
            URLQueryItem(name: "include_adult", value: "false")
        ]
    }

    func detail(for movie: Movie) async throws -> Movie {
        var detail: Movie = try await fetch("movie/\(movie.id)", items: [URLQueryItem(name: "append_to_response", value: "credits")])
        guard detail.id == movie.id else { throw CatalogError.unavailable }
        if detail.posterPath?.isEmpty != false { detail.posterPath = movie.posterPath }
        return detail
    }

    func posterPath(for movieID: Int) async throws -> String? {
        struct Poster: Decodable, Sendable {
            let id: Int
            let posterPath: String?
        }
        let result: Poster = try await fetch("movie/\(movieID)")
        guard result.id == movieID else { throw CatalogError.unavailable }
        return result.posterPath
    }

    func relatedMovies(people: Set<Int>, excluding movieID: Int, page: Int = 1) async throws -> SearchPage<Movie> {
        guard !people.isEmpty else { return SearchPage(results: [], totalPages: 0) }
        // TMDB interprets comma-separated IDs as AND, across both cast and crew.
        let ids = people.sorted().map(String.init).joined(separator: ",")
        let matches: SearchPage<Movie> = try await fetch("discover/movie", items: [
            URLQueryItem(name: "with_people", value: ids),
            URLQueryItem(name: "include_adult", value: "false"),
            URLQueryItem(name: "page", value: String(page))
        ])
        return SearchPage(results: matches.results.filter { $0.id != movieID }, totalPages: matches.totalPages)
    }

    func validate() async throws {
        struct Authentication: Decodable { let success: Bool }
        let auth: Authentication = try await fetch("authentication")
        if !auth.success { throw CatalogError.unauthorized }
    }

    func request(_ path: String, items: [URLQueryItem]) throws -> URLRequest {
        var url = URLComponents(string: "https://api.themoviedb.org/3/\(path)")!
        url.queryItems = items + [URLQueryItem(name: "language", value: "en-US")]
        // A plus sign in a title is literal, even for form-style query decoders.
        url.percentEncodedQuery = url.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        guard let endpoint = url.url else { throw CatalogError.unavailable }
        var request = URLRequest(url: endpoint, timeoutInterval: 20)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        return request
    }

    private func fetch<T: Decodable & Sendable>(_ path: String, items: [URLQueryItem] = []) async throws -> T {
        let (data, response) = try await transport(request(path, items: items))
        try Task.checkCancellation()
        switch (response as? HTTPURLResponse)?.statusCode ?? 0 {
        case 200..<300: return try Self.decode(T.self, from: data)
        case 401, 403: throw CatalogError.unauthorized
        case 429: throw CatalogError.busy
        default: throw CatalogError.unavailable
        }
    }
}

#if DEBUG
extension Catalog {
    // UI tests exercise the same token validation and storage flow against fixture responses.
    static func uiTest(token: String) -> Catalog {
        Catalog(token: token) { request in
            guard let url = request.url else { throw CatalogError.unavailable }
            let authorized = request.value(forHTTPHeaderField: "Authorization") == "Bearer fixture"
            guard let response = HTTPURLResponse(url: url, statusCode: authorized ? 200 : 401,
                                                 httpVersion: nil, headerFields: nil),
                  let body = ProcessInfo.processInfo.environment["fixture" + url.path] else {
                throw CatalogError.unavailable
            }
            return (Data(body.utf8), response)
        }
    }
}
#endif
