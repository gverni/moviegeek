import SwiftUI
import UniformTypeIdentifiers

struct MovieCSV: FileDocument {
    static let readableContentTypes: [UTType] = [.commaSeparatedText]
    let data: Data

    private static let movieFields = ["TMDB ID", "Title", "Release year", "TMDB URL", "Poster path", "TMDB score"]
    static let watchedHeader = ["Viewing ID"] + movieFields
        + ["Date watched", "Rating out of 10", "Review", "Original watchlist note"]
    static let watchlistHeader = ["Watchlist ID"] + movieFields + ["Saved at (UTC)", "Watchlist note"]
    private static var day: Date.ISO8601FormatStyle {
        Date.ISO8601FormatStyle(timeZone: .current).year().month().day()
    }
    private static let timestamp = Date.ISO8601FormatStyle(includingFractionalSeconds: true)

    init(list: MovieList, entries: [MovieEntry]) {
        var csv = Self.row(list == .watched ? Self.watchedHeader : Self.watchlistHeader)
        for entry in entries where entry.list == list {
            let movie = entry.movie
            var fields = [entry.id.uuidString, String(movie.id), movie.title, movie.year ?? "",
                          "https://www.themoviedb.org/movie/\(movie.id)", movie.posterPath ?? "",
                          movie.voteAverage.map { String($0) } ?? ""]
            if let viewing = entry.viewing {
                fields += [viewing.date.formatted(Self.day), viewing.rating.map(String.init) ?? "",
                           entry.note, entry.watchlistNote ?? ""]
            } else {
                fields += [entry.savedAt?.formatted(Self.timestamp) ?? "", entry.note]
            }
            csv += Self.row(fields)
        }
        data = Data(csv.utf8)
    }

    // Escape leading apostrophes too so the spreadsheet protection is reversible.
    private static func needsEscape(_ text: String) -> Bool {
        text.hasPrefix("'") || text.first(where: { !$0.isWhitespace }).map { "=+-@".contains($0) } == true
    }

    private static func row(_ fields: [String]) -> String {
        fields.map { field in
            let prefix = needsEscape(field) ? "'" : ""
            return "\"" + prefix + field.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }.joined(separator: ",") + "\r\n"
    }

    init(configuration: ReadConfiguration) throws {
        guard let contents = configuration.file.regularFileContents else {
            throw CocoaError(.fileReadCorruptFile)
        }
        data = contents
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }

    struct ImportError: LocalizedError {
        let message: String
        var errorDescription: String? { message }
        init(_ message: String) { self.message = message }
    }

    static func read(_ urls: [URL]) async throws -> [MovieEntry] {
        var entries: [MovieEntry] = []
        for url in urls {
            try Task.checkCancellation()
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            do {
                let data = try Data(contentsOf: url, options: .mappedIfSafe)
                entries += try parse(data)
            } catch {
                throw ImportError("\(url.lastPathComponent)\n\(error.localizedDescription)")
            }
        }
        return entries
    }

    static func parse(_ data: Data) throws -> [MovieEntry] {
        guard var text = String(data: data, encoding: .utf8) else {
            throw ImportError("Choose a UTF-8 MovieGeek CSV.")
        }
        if text.first == "\u{feff}" { text.removeFirst() }
        var header: [String] = []
        var entries: [MovieEntry] = []
        try CSVReader.read(text) { fields, number in
            if header.isEmpty {
                guard fields == watchedHeader || fields == watchlistHeader else {
                    throw ImportError("Unrecognized columns. Choose a current MovieGeek Watched or Watchlist CSV.")
                }
                header = fields
                return
            }
            guard fields.count == header.count else {
                throw ImportError("Row \(number) needs \(header.count) fields.")
            }
            let values = fields.map { value in
                if value.hasPrefix("'") {
                    let rest = String(value.dropFirst())
                    if needsEscape(rest) { return rest }
                }
                return value
            }
            entries.append(try decode(values, watched: header == watchedHeader, row: number))
        }
        guard !entries.isEmpty else { throw ImportError("This CSV has no movies.") }
        return entries
    }

    private static func decode(_ fields: [String], watched: Bool, row: Int) throws -> MovieEntry {
        func invalid(_ field: String) -> ImportError { ImportError("Row \(row) has an invalid \(field).") }
        guard let uuid = UUID(uuidString: fields[0]) else { throw invalid("entry ID") }
        guard let id = Int(fields[1]), id > 0 else { throw invalid("TMDB ID") }
        guard !fields[2].trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw invalid("title") }
        let year = fields[3]
        guard year.isEmpty || (year.count == 4 && (Int(year) ?? 0) >= 1000) else { throw invalid("release year") }
        guard fields[4].isEmpty || fields[4] == "https://www.themoviedb.org/movie/\(id)" else {
            throw invalid("TMDB link")
        }
        let poster = fields[5]
        guard poster.isEmpty || poster.wholeMatch(of: /\/[a-zA-Z0-9_-]+\.[a-zA-Z0-9]+/) != nil else {
            throw invalid("poster path")
        }
        let score = Double(fields[6])
        guard fields[6].isEmpty || score.map({ (0...10).contains($0) }) == true else { throw invalid("TMDB score") }
        let movie = Movie(id: id, title: fields[2], releaseDate: year.isEmpty ? nil : year,
                          voteAverage: score, posterPath: poster.isEmpty ? nil : poster,
                          backdropPath: nil, overview: nil, runtime: nil, genres: nil, genreIds: nil, credits: nil)
        if watched {
            guard let date = try? day.parse(fields[7]), date.formatted(day) == fields[7] else {
                throw invalid("viewing date")
            }
            let rating = Int(fields[8])
            guard fields[8].isEmpty || rating.map(Viewing.scores.contains) == true else { throw invalid("rating") }
            return MovieEntry(id: uuid, movie: movie, note: fields[9], viewing: Viewing(date: date, rating: rating),
                              watchlistNote: fields[10].isEmpty ? nil : fields[10])
        }
        let time = fields[7]
        guard time.wholeMatch(of: /[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}(\.[0-9]{3})?Z/) != nil,
              let date = try? timestamp.parse(time),
              date.ISO8601Format() == String(time.prefix(19)) + "Z" else {
            throw invalid("UTC save timestamp")
        }
        return MovieEntry(id: uuid, movie: movie, note: fields[8], savedAt: date)
    }
}

// A record can span multiple lines. Double quotes inside quoted fields are escaped as "".
private enum CSVReader {
    static func read(_ text: String, consume: ([String], Int) throws -> Void) throws {
        enum State { case start, plain, quoted, closingQuote }
        var state = State.start
        var record = 1
        var fields: [String] = []
        var field = ""
        func finishField() {
            fields.append(field)
            field = ""
            state = .start
        }
        func finishRecord() throws {
            if fields.isEmpty && state == .start { return }
            finishField()
            try consume(fields, record)
            fields.removeAll(keepingCapacity: true)
            record += 1
        }
        for character in text {
            if state == .quoted {
                if character == "\"" { state = .closingQuote }
                else { field.append(character) }
            } else if character == "," {
                finishField()
            } else if character == "\n" || character == "\r\n" || character == "\r" {
                try finishRecord()
            } else if character == "\"" && state == .start {
                state = .quoted
            } else if character == "\"" && state == .closingQuote {
                field.append(character)
                state = .quoted
            } else if state == .closingQuote || character == "\"" {
                throw MovieCSV.ImportError("Check the quotation marks in row \(record).")
            } else {
                field.append(character)
                state = .plain
            }
        }
        guard state != .quoted else { throw MovieCSV.ImportError("Missing closing quote in row \(record).") }
        try finishRecord()
    }
}
