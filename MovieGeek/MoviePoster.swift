import SwiftUI

struct MoviePoster: View {
    let movie: Movie
    let saved: Bool
    var showsReelPlaceholder = false
    @Environment(Library.self) private var library

    var body: some View {
        Group {
            if showsReelPlaceholder && movie.posterPath?.isEmpty != false {
                reelPlaceholder
            } else {
                Artwork(path: movie.posterPath, kind: .poster)
            }
        }
        .task(id: movie.id) {
            guard saved, movie.posterPath?.isEmpty != false, let catalog = library.catalog else { return }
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

@MainActor
final class PosterLoader {
    private var inFlight = Set<Int>()
    private var unavailable = Set<Int>()
    private var nextRequest = ContinuousClock.now

    func load(_ id: Int, catalog: Catalog, lists: MovieLists) async {
        if let path = lists.savedPoster(for: id) {
            try? lists.savePoster(path, for: id)
            return
        }
        // Pace requests across tabs. Waiting rows can disappear before their turn.
        while nextRequest > .now {
            do { try await Task.sleep(until: nextRequest, clock: .continuous) }
            catch { return }
        }
        guard !Task.isCancelled, !unavailable.contains(id), lists.savedPoster(for: id) == nil,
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
                try lists.savePoster(path, for: id)
            } catch CatalogError.busy {
                nextRequest = .now + .seconds(60)
            } catch {
                // A later appearance can retry a failed request without blocking the list.
            }
        }.value
    }
}
