import SwiftUI

extension Color {
    static let blurple = Color(red: 133 / 255, green: 128 / 255, blue: 1)
    static let cinema = Color(red: 0.05, green: 0.053, blue: 0.071)
}

struct Artwork: View {
    enum Kind: String {
        case poster = "w500", scene = "w1280", portrait = "w185"
    }

    let path: String?
    let kind: Kind

    var body: some View {
        Rectangle().fill(.white.opacity(0.07))
            .overlay {
                if let path, !path.isEmpty {
                    AsyncImage(url: URL(string: "https://image.tmdb.org/t/p/\(kind.rawValue)/\((path as NSString).lastPathComponent)")) { phase in
                        switch phase {
                        case .empty: ProgressView().tint(.secondary)
                        case .success(let image): image.resizable().scaledToFill()
                        default: placeholder
                        }
                    }
                } else {
                    placeholder
                }
            }
            .clipped()
            .accessibilityHidden(true)
    }

    private var placeholder: some View {
        Image(systemName: kind == .portrait ? "person.fill" : "film")
            .font(.title).foregroundStyle(.tertiary)
    }
}

struct Rating: View {
    let movie: Movie

    var body: some View {
        if let value = movie.voteAverage, value > 0 {
            HStack(spacing: 4) {
                Image(systemName: "star.fill").imageScale(.small).foregroundStyle(Color.blurple)
                Text(value, format: .number.precision(.fractionLength(1)))
                    .foregroundStyle(.white).fontWeight(.semibold).monospacedDigit()
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Rated \(value, specifier: "%.1f") out of 10")
        }
    }
}

struct MovieTile: View {
    let movie: Movie
    var entry: MovieEntry?
    @Environment(Library.self) private var library

    var body: some View {
        let memberships = MovieList.allCases.filter { library.lists.entry(for: movie, in: $0) != nil }
        NavigationLink {
            MovieDetail(movie: movie)
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                MoviePoster(movie: movie, saved: entry != nil)
                    .aspectRatio(2/3, contentMode: .fit)
                    .clipShape(.rect(cornerRadius: 13))
                    .overlay { RoundedRectangle(cornerRadius: 13).strokeBorder(.white.opacity(0.1)) }
                    .overlay(alignment: .topTrailing) {
                        if entry == nil && !memberships.isEmpty {
                            HStack(spacing: 8) {
                                ForEach(memberships) { list in
                                    Image(systemName: list.icon + ".fill")
                                }
                            }
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 10).frame(minHeight: 32)
                            .background(.black.opacity(0.78), in: Capsule())
                            .overlay { Capsule().strokeBorder(.white.opacity(0.22)) }
                            .padding(8)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                        }
                    }
                Text(movie.title)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                    .padding(.top, 10)
                HStack(spacing: 9) {
                    if let year = movie.year { Text(year).foregroundStyle(.secondary) }
                    Rating(movie: movie)
                }
                .font(.caption).padding(.top, 4)
                if let savedAt = entry?.savedAt {
                    Text("Saved \(savedAt.formatted(date: .abbreviated, time: .omitted))")
                        .font(.caption).foregroundStyle(.secondary).padding(.top, 5)
                }
                if let note = entry?.note, !note.isEmpty {
                    Text(note).font(.subheadline).foregroundStyle(.secondary)
                        .lineLimit(3).padding(.top, 6)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("movie-\(movie.id)")
        .accessibilityValue(memberships.map(\.title).formatted(.list(type: .and)))
        .modifier(MovieMenu(movie: movie))
    }
}

struct MovieMenu: ViewModifier {
    let movie: Movie
    @Environment(Library.self) private var library
    @State private var editor: MovieList?

    func body(content: Content) -> some View {
        content.contextMenu {
            ForEach(MovieList.allCases) { list in
                let saved = library.lists.entry(for: movie, in: list) != nil
                Button(saved ? (list == .watched ? "Watch again" : list.editLabel) : list.addLabel, systemImage: list.icon) { editor = list }
            }
        }
        .sheet(item: $editor) { list in
            MovieListEditor(movie: movie, list: list,
                            existing: list == .watchlist ? library.lists.entry(for: movie, in: list) : nil,
                            startedAt: library.reminders.active[movie.id]?.startedAt)
        }
    }
}

struct PosterGrid: View {
    let movies: [Movie]
    private let entries: [Int: MovieEntry]
    init(movies: [Movie]) {
        self.movies = movies
        entries = [:]
    }

    init(entries: [MovieEntry]) {
        movies = entries.map(\.movie)
        self.entries = Dictionary(uniqueKeysWithValues: entries.map { ($0.movie.id, $0) })
    }

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: typeSize.isAccessibilitySize ? 240 : 140),
                                     spacing: 16, alignment: .top)],
                  alignment: .leading, spacing: 24) {
            ForEach(movies) { MovieTile(movie: $0, entry: entries[$0.id]) }
        }
        .padding(.horizontal, 20)
    }
}

struct FailureNotice: View {
    let message: String
    let retry: () -> Void

    var body: some View {
        ContentUnavailableView {
            Label("Couldn’t load data", systemImage: "exclamationmark.triangle")
        } description: {
            Text(message)
        } actions: {
            Button("Try again", action: retry).buttonStyle(.glass)
        }
    }
}
