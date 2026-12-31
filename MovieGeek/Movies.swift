import Foundation

struct Movie: Codable, Identifiable, Sendable {
    struct Genre: Codable { let name: String }

    let id: Int
    let title: String
    let releaseDate: String?
    let voteAverage: Double?
    var posterPath: String?
    let backdropPath: String?
    let overview: String?
    let runtime: Int?
    let genres: [Genre]?
    let genreIds: [Int]?
    let credits: Credits?

    var year: String? {
        guard let date = releaseDate, date.count >= 4 else { return nil }
        return String(date.prefix(4))
    }

    var duration: String? {
        guard let runtime, runtime > 0 else { return nil }
        let hours = runtime / 60, minutes = runtime % 60
        if hours == 0 { return "\(minutes)m" }
        return minutes == 0 ? "\(hours)h" : "\(hours)h \(minutes)m"
    }

    var categories: [String] {
        let names = genres?.map(\.name) ?? genreIds?.compactMap { Self.genreNames[$0] } ?? []
        return names.map { $0 == "Science Fiction" ? "Sci-Fi" : $0 }
    }

    // Search responses only carry genre IDs.
    private static let genreNames = [
        28: "Action", 12: "Adventure", 16: "Animation", 35: "Comedy", 80: "Crime",
        99: "Documentary", 18: "Drama", 10751: "Family", 14: "Fantasy", 36: "History",
        27: "Horror", 10402: "Music", 9648: "Mystery", 10749: "Romance", 878: "Sci-Fi",
        10770: "TV Movie", 53: "Thriller", 10752: "War", 37: "Western"
    ]
}

struct Credits: Codable, Sendable {
    struct CrewMember: Codable {
        let id: Int?
        let profilePath: String?
        let name: String
        let job: String
    }

    struct Actor: Codable {
        let id: Int?
        let creditId: String
        let name: String
        let character: String?
        let profilePath: String?
        let order: Int
    }

    let crew: [CrewMember]
    let cast: [Actor]
    var billedCast: [Actor] { cast.sorted { $0.order < $1.order } }
    var directors: [CrewMember] { people(for: ["Director"]) }
    var cinematographers: [CrewMember] { people(for: ["Director of Photography", "Cinematography", "Cinematographer"]) }
    var writers: [CrewMember] {
        let screenwriters = people(for: ["Screenplay", "Writer", "Screenstory", "Teleplay"])
        return screenwriters.isEmpty ? people(for: ["Story", "Original Story"]) : screenwriters
    }

    private func people(for jobs: Set<String>) -> [CrewMember] {
        var seen = Set<String>()
        return crew.filter { member in
            let identity = member.id.map { "person-\($0)" } ?? "name-\(member.name)"
            return jobs.contains(member.job) && seen.insert(identity).inserted
        }
    }
}

struct SearchPage<Item: Decodable & Sendable>: Decodable, Sendable {
    let results: [Item]
    let totalPages: Int
}
