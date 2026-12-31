import Foundation

struct Person: Decodable, Identifiable, Sendable {
    struct KnownTitle: Decodable {
        let title: String?
        let name: String?
    }

    let id: Int
    let name: String
    let profilePath: String?
    let knownForDepartment: String?
    let knownFor: [KnownTitle]?
    let biography: String?
    let placeOfBirth: String?
    let birthday: String?
    let deathday: String?
    let combinedCredits: Filmography?
}

struct Filmography: Decodable, Sendable {
    struct Section: Identifiable {
        let id: String
        let works: [Work]
    }

    struct Work: Identifiable {
        // Movie and TV IDs occupy different namespaces on TMDB.
        struct ID: Hashable {
            let mediaType: String
            let number: Int
        }

        let id: ID
        let title: String
        let date: String
        let posterPath: String?
        let movie: Movie?
        var roles: [String]
    }

    private struct Credit: Decodable {
        let id: Int
        let mediaType: String
        let title: String?
        let name: String?
        let releaseDate: String?
        let firstAirDate: String?
        let posterPath: String?
        let voteAverage: Double?
        let backdropPath: String?
        let overview: String?
        let genreIds: [Int]?
        let department: String?
        let job: String?
        let character: String?
        let episodeCount: Int?

        var work: Work {
            let isMovie = mediaType == "movie"
            let heading = title ?? name ?? "Untitled"
            let movie = isMovie ? Movie(id: id, title: heading, releaseDate: releaseDate,
                                       voteAverage: voteAverage, posterPath: posterPath,
                                       backdropPath: backdropPath, overview: overview, runtime: nil,
                                       genres: nil, genreIds: genreIds, credits: nil) : nil
            return Work(id: .init(mediaType: mediaType, number: id), title: heading,
                        date: releaseDate ?? firstAirDate ?? "", posterPath: posterPath, movie: movie, roles: [])
        }
    }

    let sections: [Section]
    let titleCount: Int

    private enum CodingKeys: CodingKey { case cast, crew }

    init(from decoder: Decoder) throws {
        let data = try decoder.container(keyedBy: CodingKeys.self)
        let cast = try data.decodeIfPresent([Credit].self, forKey: .cast) ?? []
        let crew = try data.decodeIfPresent([Credit].self, forKey: .crew) ?? []
        var groups: [String: [Work.ID: Work]] = [:]
        var titles = Set<Work.ID>()

        func add(_ credit: Credit, department: String, role: String?) {
            let work = credit.work
            titles.insert(work.id)
            var entry = groups[department]?[work.id] ?? work
            var label = role?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if let count = credit.episodeCount, count > 0 {
                if !label.isEmpty { label += " · " }
                label += count == 1 ? "1 episode" : "\(count) episodes"
            }
            if !label.isEmpty && !entry.roles.contains(label) { entry.roles.append(label) }
            groups[department, default: [:]][work.id] = entry
        }

        for credit in cast { add(credit, department: "Acting", role: credit.character) }
        for credit in crew {
            let department = credit.department?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let group = department.isEmpty ? "Other" : department == "Production" ? "Producing" : department
            add(credit, department: group, role: credit.job)
        }

        titleCount = titles.count
        sections = groups.map { department, entries in
            Section(id: department, works: entries.values.sorted {
                if $0.date != $1.date { return $0.date > $1.date }
                if $0.title != $1.title { return $0.title.localizedStandardCompare($1.title) == .orderedAscending }
                if $0.id.mediaType != $1.id.mediaType { return $0.id.mediaType < $1.id.mediaType }
                return $0.id.number < $1.id.number
            })
        }.sorted {
            if $0.works.count != $1.works.count { return $0.works.count > $1.works.count }
            return $0.id < $1.id
        }
    }
}
