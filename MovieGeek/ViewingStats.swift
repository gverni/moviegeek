import Foundation

/// All dates refer to the day watched, independently of the film's release.
struct ViewingStats {
    static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = .autoupdatingCurrent
        return calendar
    }

    enum Selection: Hashable {
        case viewings, unique, rated, ranked
        case year(Int), month(Int), rating(Int)
    }

    let years: [Int]
    let year: Int?
    let viewings: [MovieEntry]
    let unique: [MovieEntry]
    let rated: [MovieEntry]
    let ranked: [MovieEntry]
    let average: Double?
    let activity: [Int: Int]
    let distribution: [Int: Int]

    var sevenShare: Double {
        rated.isEmpty ? 0 : Double(distribution[7, default: 0]) / Double(rated.count)
    }

    // MovieLists returns newest first, including storage order for same-day rewatches.
    init(history: [MovieEntry], year requested: Int?) {
        let years = Set(history.compactMap { $0.viewing?.year })
        self.years = years.sorted(by: >)
        let year = requested.flatMap { years.contains($0) ? $0 : nil }
        self.year = year

        var activity: [Int: Int] = [:]
        var distribution: [Int: Int] = [:]
        var total = 0
        var seen = Set<Int>()
        var scored = Set<Int>()
        var viewings = [MovieEntry]()
        var unique = [MovieEntry]()
        var rated = [MovieEntry]()
        var latestRatings = [MovieEntry]()
        for entry in history {
            guard let viewing = entry.viewing, year == nil || viewing.year == year else { continue }
            viewings.append(entry)
            activity[year == nil ? viewing.year : viewing.month, default: 0] += 1
            if seen.insert(entry.movie.id).inserted { unique.append(entry) }

            guard let rating = viewing.rating else { continue }
            rated.append(entry)
            total += rating
            distribution[rating, default: 0] += 1
            if scored.insert(entry.movie.id).inserted { latestRatings.append(entry) }
        }
        self.viewings = viewings
        self.unique = unique
        self.rated = rated
        self.activity = activity
        self.distribution = distribution
        average = rated.isEmpty ? nil : Double(total) / Double(rated.count)
        // Stable sort keeps more recent ratings first when scores tie.
        ranked = latestRatings.sorted { ($0.viewing?.rating ?? 0) > ($1.viewing?.rating ?? 0) }
    }

    func entries(for selection: Selection) -> [MovieEntry] {
        switch selection {
        case .viewings: viewings
        case .unique: unique
        case .rated: rated
        case .ranked: ranked
        case .year(let value): viewings.filter { $0.viewing?.year == value }
        case .month(let value): viewings.filter { $0.viewing?.month == value }
        case .rating(let value): rated.filter { $0.viewing?.rating == value }
        }
    }
}
