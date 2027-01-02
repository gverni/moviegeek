import SwiftUI

struct MovieDetail: View {
    let movie: Movie
    @Environment(Library.self) private var library
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.horizontalSizeClass) private var widthClass
    @State private var loaded: Movie?
    @State private var errorMessage: String?
    @State private var attempt = 0
    private var film: Movie { loaded ?? movie }

    // Carry the poster into new viewings and reminders without copying the full credits.
    private var libraryMovie: Movie {
        var item = movie
        item.posterPath = library.posters.path(for: film, lists: library.lists)
        return item
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Artwork(path: film.backdropPath ?? libraryMovie.posterPath, kind: .scene)
                    .frame(height: widthClass == .regular ? 390 : 285)
                    .overlay {
                        LinearGradient(stops: [
                            .init(color: .black.opacity(0.22), location: 0),
                            .init(color: .clear, location: 0.46),
                            .init(color: .cinema, location: 1)
                        ], startPoint: .top, endPoint: .bottom)
                    }
                VStack(alignment: .leading, spacing: 22) {
                    summary
                    MovieListActions(movie: libraryMovie, runtime: film.runtime,
                                     loadingRuntime: film.runtime == nil && loaded == nil && errorMessage == nil)
                    if let overview = film.overview, !overview.isEmpty {
                        Text(overview)
                            .foregroundStyle(.white.opacity(0.81))
                            .lineSpacing(4)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if let errorMessage {
                        FailureNotice(message: errorMessage) { attempt += 1 }
                    } else if let loaded {
                        if let credits = loaded.credits {
                            if let catalog = library.catalog, credits.hasSelectablePeople {
                                NavigationLink {
                                    RelatedPicker(movie: movie, credits: credits, catalog: catalog)
                                } label: {
                                    Label("Find related", systemImage: "person.2.fill")
                                        .font(.headline)
                                        .frame(maxWidth: .infinity)
                                }
                                .buttonStyle(.glass)
                                .controlSize(.large)
                                .accessibilityHint("Choose cast and crew to find their other movies")
                            }
                            Filmmakers(credits: credits)
                            CastSection(actors: credits.billedCast)
                        } else {
                            Text("Credits unavailable").foregroundStyle(.secondary)
                        }
                    } else {
                        ProgressView("Loading credits").frame(maxWidth: .infinity)
                    }
                    Link(destination: URL(string: "https://www.themoviedb.org/movie/\(movie.id)")!) {
                        Label("View on TMDB", systemImage: "arrow.up.right.square").font(.subheadline.bold())
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, -80)
                .padding(.bottom, 36)
                .frame(maxWidth: 800, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
        }
        .ignoresSafeArea(edges: .top)
        .background(Color.cinema)
        .navigationBarTitleDisplayMode(.inline)
        .task(id: attempt) {
            guard loaded == nil else { return }
            errorMessage = nil
            do {
                guard let detail = try await library.catalog?.detail(for: movie) else { return }
                loaded = detail
                library.posters.recordDetail(detail, lists: library.lists)
            } catch {
                if !Task.isCancelled { errorMessage = error.localizedDescription }
            }
        }
    }

    private var summary: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 14))
            : AnyLayout(HStackLayout(alignment: .bottom, spacing: 18))
        return layout {
            // The detail request already fetches this poster along with the credits.
            Artwork(path: libraryMovie.posterPath, kind: .poster)
                .aspectRatio(2/3, contentMode: .fit)
                .frame(width: widthClass == .regular ? 156 : 112)
                .clipShape(.rect(cornerRadius: 12))
                .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(.white.opacity(0.22)) }
                .shadow(color: .black.opacity(0.5), radius: 10, y: 4)
            VStack(alignment: .leading, spacing: 9) {
                Text(film.title).font(.title.bold()).tracking(-0.7)
                    .fixedSize(horizontal: false, vertical: true)
                    .shadow(radius: 4).accessibilityAddTraits(.isHeader)
                HStack(spacing: 10) {
                    Rating(movie: film)
                    if let year = film.year { Text(year) }
                    if let runtime = film.duration { Text(runtime) }
                }
                .font(.subheadline.weight(.medium))
                if !film.categories.isEmpty {
                    Text(film.categories.joined(separator: " · "))
                        .font(.subheadline).foregroundStyle(.secondary)
                }
            }
            .padding(.bottom, 3)
        }
    }
}

private struct Filmmakers: View {
    let credits: Credits
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Filmmakers").font(.title2.bold()).accessibilityAddTraits(.isHeader).padding(.bottom, 4)
            row(credits.directors.count > 1 ? "Directors" : "Director", credits.directors, "megaphone")
            row(credits.writers.count > 1 ? "Writers" : "Writer", credits.writers, "pencil.line")
            row(credits.cinematographers.count > 1 ? "Cinematographers" : "Cinematographer",
                credits.cinematographers, "video")
        }
        .padding(.vertical, 20)
        .overlay(alignment: .top) { Divider() }
        .overlay(alignment: .bottom) { Divider() }
    }

    private func row(_ role: String, _ people: [Credits.CrewMember], _ icon: String) -> some View {
        let stacked = typeSize >= .xxLarge
        let layout = stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
                             : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 12))
        return layout {
            HStack(spacing: 8) {
                Image(systemName: icon).frame(width: 20).foregroundStyle(Color.blurple)
                Text(role).foregroundStyle(.secondary)
            }
            .frame(width: stacked ? nil : 158, alignment: .leading)
            VStack(alignment: .leading, spacing: 0) {
                if people.isEmpty { Text("Not listed").foregroundStyle(.secondary) }
                ForEach(Array(people.enumerated()), id: \.offset) { _, member in
                    PersonLink(id: member.id, name: member.name, profilePath: member.profilePath) {
                        HStack(spacing: 6) {
                            Text(member.name).fontWeight(.medium)
                            Spacer(minLength: 0)
                            if member.id != nil {
                                Image(systemName: "chevron.right").font(.caption2).foregroundStyle(.secondary)
                            }
                        }
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .font(.subheadline)
        .fixedSize(horizontal: false, vertical: true)
    }
}

private struct CastSection: View {
    let actors: [Credits.Actor]
    @ScaledMetric private var width: CGFloat = 96

    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            HStack {
                Text("Top billed cast").font(.title2.bold()).accessibilityAddTraits(.isHeader)
                Spacer()
                if actors.count > 10 {
                    NavigationLink("See all") {
                        List(actors, id: \.creditId) { actor in
                            PersonLink(id: actor.id, name: actor.name, profilePath: actor.profilePath) {
                                HStack(spacing: 14) {
                                    Artwork(path: actor.profilePath, kind: .portrait)
                                        .frame(width: 52, height: 64).clipShape(.rect(cornerRadius: 9))
                                    VStack(alignment: .leading) {
                                        Text(actor.name).font(.headline)
                                        Text(actor.character ?? "").foregroundStyle(.secondary)
                                    }
                                }
                            }
                        }
                        .navigationTitle("Cast")
                    }
                    .font(.subheadline.bold())
                }
            }
            if actors.isEmpty {
                Text("No cast listed").foregroundStyle(.secondary)
            } else {
                ScrollView(.horizontal) {
                    LazyHStack(alignment: .top, spacing: 16) {
                        ForEach(actors.prefix(10), id: \.creditId) { actor in
                            PersonLink(id: actor.id, name: actor.name, profilePath: actor.profilePath) {
                                VStack(alignment: .leading, spacing: 5) {
                                    Artwork(path: actor.profilePath, kind: .portrait)
                                        .aspectRatio(0.8, contentMode: .fit)
                                        .clipShape(.rect(cornerRadius: 13))
                                        .padding(.bottom, 4)
                                    Text(actor.name).font(.subheadline.weight(.semibold))
                                    Text(actor.character ?? "").font(.caption).foregroundStyle(.secondary)
                                }
                                .frame(width: min(width, 200), alignment: .leading)
                                .accessibilityElement(children: .combine)
                            }
                        }
                    }
                }
                .contentMargins(.horizontal, 20, for: .scrollContent)
                .padding(.horizontal, -20)
                .scrollIndicators(.hidden)
            }
        }
    }
}
