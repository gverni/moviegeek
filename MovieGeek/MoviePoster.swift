import SwiftUI

struct MoviePoster: View {
    let movie: Movie
    var showsReelPlaceholder = false
    @Environment(Library.self) private var library

    var body: some View {
        let path = library.posters.path(for: movie, lists: library.lists)
        Group {
            if showsReelPlaceholder && path == nil {
                reelPlaceholder
            } else {
                Artwork(path: path, kind: .poster)
            }
        }
        .task(id: movie.id) {
            if let path {
                library.posters.remember(path, for: movie.id, lists: library.lists)
                return
            }
            guard let catalog = library.catalog else { return }
            // Avoid requesting artwork for rows scrolled past quickly.
            do { try await Task.sleep(for: .milliseconds(150)) }
            catch { return }
            await library.posters.load(movie.id, catalog: catalog, lists: library.lists)
        }
    }

    private var reelPlaceholder: some View {
        LinearGradient(colors: [Color.blurple.opacity(0.46), .indigo.opacity(0.12)],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
            .overlay {
                ReelMark().fill(.white.opacity(0.18), style: FillStyle(eoFill: true))
                    .aspectRatio(1, contentMode: .fit)
                    .offset(x: 18, y: 6)
            }
            .overlay(alignment: .bottomLeading) {
                if let year = movie.year {
                    Text(year).font(.caption.weight(.semibold)).padding(9)
                }
            }
            .accessibilityHidden(true)
    }
}

@MainActor @Observable
final class PosterLoader {
    // Results, credits and reminders can hold a snapshot with no path even after a lookup.
    private var paths: [Int: String] = [:]
    private var inFlight = Set<Int>()
    private var unavailable = Set<Int>()
    private var nextRequest = ContinuousClock.now

    func path(for movie: Movie, lists: MovieLists) -> String? {
        if let path = movie.posterPath, !path.isEmpty { return path }
        return lists.savedPoster(for: movie.id) ?? paths[movie.id]
    }

    func remember(_ path: String, for id: Int, lists: MovieLists) {
        guard !path.isEmpty else { return }
        if paths[id] != path { paths[id] = path }
        try? lists.savePoster(path, for: id)
    }

    func recordDetail(_ movie: Movie, lists: MovieLists) {
        if let path = movie.posterPath, !path.isEmpty {
            remember(path, for: movie.id, lists: lists)
        } else {
            // A successful full detail request already checked the same TMDB endpoint.
            unavailable.insert(movie.id)
        }
    }

    func load(_ id: Int, catalog: Catalog, lists: MovieLists) async {
        if let path = lists.savedPoster(for: id) ?? paths[id] {
            remember(path, for: id, lists: lists)
            return
        }
        guard !inFlight.contains(id), !unavailable.contains(id) else { return }
        // Pace requests across tabs. Waiting rows can disappear before their turn.
        while nextRequest > .now {
            do { try await Task.sleep(until: nextRequest, clock: .continuous) }
            catch { return }
        }
        guard !Task.isCancelled, !unavailable.contains(id), paths[id] == nil, lists.savedPoster(for: id) == nil,
              inFlight.insert(id).inserted else { return }
        nextRequest = .now + .milliseconds(150)
        // Finish an already started lookup even if the same movie appears in another tab.
        await Task {
            defer { inFlight.remove(id) }
            do {
                guard let path = try await catalog.posterPath(for: id), !path.isEmpty else {
                    unavailable.insert(id)
                    return
                }
                // A movie detail response may have supplied the poster in the meantime.
                if paths[id] == nil { remember(path, for: id, lists: lists) }
            } catch CatalogError.busy {
                nextRequest = .now + .seconds(60)
            } catch {
                // A later appearance can retry a failed request without blocking the list.
            }
        }.value
    }
}
