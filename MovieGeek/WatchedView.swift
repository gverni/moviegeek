import SwiftUI

struct WatchedView: View {
    @Environment(Library.self) private var library

    var body: some View {
        let history = library.lists.entries(in: .watched)
        let counts = Dictionary(grouping: history, by: { $0.movie.id }).mapValues(\.count)
        var seen = Set<Int>()
        let entries = history.filter { seen.insert($0.movie.id).inserted }
        NavigationStack {
            Group {
                if library.lists.loadFailed {
                    ContentUnavailableView("Couldn’t read your movies", systemImage: "exclamationmark.triangle")
                } else if entries.isEmpty {
                    ContentUnavailableView("No watched movies yet", systemImage: "eye",
                                           description: Text("Tap Watched on a movie to record when you saw it."))
                } else {
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            ForEach(entries) { entry in
                                if let viewing = entry.viewing {
                                    WatchedRow(entry: entry, viewing: viewing, count: counts[entry.movie.id] ?? 1)
                                    Divider().padding(.leading, 88)
                                }
                            }
                        }
                        .padding(.horizontal, 20)
                        .frame(maxWidth: 800)
                        .frame(maxWidth: .infinity)
                    }
                }
            }
            .background(Color.cinema.ignoresSafeArea())
            .navigationTitle("Watched")
        }
    }
}

private struct WatchedRow: View {
    let entry: MovieEntry
    let viewing: Viewing
    let count: Int
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        NavigationLink {
            MovieDetail(movie: entry.movie)
        } label: {
            HStack(spacing: 16) {
                MoviePoster(movie: entry.movie, saved: true)
                    .frame(width: 72, height: 108)
                    .clipShape(.rect(cornerRadius: 10))
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(entry.movie.title).font(.headline)
                        if count > 1 {
                            Text("×\(count)").font(.caption.bold()).foregroundStyle(Color.blurple)
                                .padding(.horizontal, 7).padding(.vertical, 3)
                                .background(Color.blurple.opacity(0.16), in: Capsule())
                                .accessibilityLabel("Watched \(count) times")
                        }
                    }
                    let layout = typeSize.isAccessibilitySize
                        ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
                        : AnyLayout(HStackLayout(spacing: 12))
                    layout {
                        Text(viewing.dateLabel)
                            .foregroundStyle(.secondary)
                        if let rating = viewing.rating {
                            HStack(spacing: 4) {
                                Image(systemName: "star.fill").imageScale(.small)
                                Text("\(rating)/10")
                            }
                            .foregroundStyle(Color.blurple)
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel("My rating \(rating) out of 10")
                        }
                    }
                    .font(.subheadline.weight(.medium))
                    if !entry.note.isEmpty {
                        Text(entry.note).font(.subheadline).foregroundStyle(.secondary).lineLimit(2)
                    }
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(.tertiary)
            }
            .padding(.vertical, 14)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("movie-\(entry.movie.id)")
        .modifier(MovieMenu(movie: entry.movie))
    }
}
