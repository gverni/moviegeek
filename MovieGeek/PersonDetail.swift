import SwiftUI

struct PersonLink<Content: View>: View {
    let id: Int?
    let name: String
    let profilePath: String?
    @ViewBuilder let label: () -> Content

    var body: some View {
        if let id {
            NavigationLink {
                PersonDetail(id: id, name: name, profilePath: profilePath)
            } label: {
                label()
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("person-\(id)")
        } else {
            label()
        }
    }
}

struct PeopleList: View {
    let people: [Person]

    var body: some View {
        LazyVStack(spacing: 0) {
            ForEach(people) { person in
                PersonLink(id: person.id, name: person.name, profilePath: person.profilePath) {
                    HStack(spacing: 16) {
                        Artwork(path: person.profilePath, kind: .portrait)
                            .frame(width: 70, height: 88)
                            .clipShape(.rect(cornerRadius: 14))
                        VStack(alignment: .leading, spacing: 5) {
                            Text(person.name).font(.headline)
                            if let department = person.knownForDepartment {
                                Text(department).font(.subheadline.weight(.medium)).foregroundStyle(Color.blurple)
                            }
                            if let titles = person.knownFor?.compactMap({ $0.title ?? $0.name }), !titles.isEmpty {
                                Text(titles.joined(separator: " · "))
                                    .font(.footnote).foregroundStyle(.secondary).lineLimit(2)
                            }
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(.tertiary)
                    }
                    .padding(.vertical, 12).contentShape(Rectangle())
                }
                Divider().padding(.leading, 86)
            }
        }
        .padding(.horizontal, 20)
        .frame(maxWidth: 800)
    }
}

private struct PersonDetail: View {
    let id: Int
    let name: String
    let profilePath: String?
    @Environment(Library.self) private var library
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var person: Person?
    @State private var expanded = false
    @State private var department: String?
    @State private var errorMessage: String?
    @State private var attempt = 0

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                profile.padding(.bottom, 20)
                if let errorMessage {
                    FailureNotice(message: errorMessage) { attempt += 1 }
                } else if let person {
                    if let bio = person.biography, !bio.isEmpty {
                        let collapsible = bio.count > 100 || bio.contains("\n")
                        Text(bio).foregroundStyle(.white.opacity(0.8))
                            .lineSpacing(4).lineLimit(collapsible && !expanded ? 3 : nil)
                            .fixedSize(horizontal: false, vertical: true)
                        if collapsible {
                            Button(expanded ? "Show less" : "Read biography") { expanded.toggle() }
                                .font(.subheadline.bold()).padding(.top, 8)
                        }
                    }
                    if let credits = person.combinedCredits, !credits.sections.isEmpty {
                        filmography(credits)
                    } else {
                        ContentUnavailableView("No credits listed", systemImage: "film.stack")
                    }
                } else {
                    ProgressView("Loading credits").frame(maxWidth: .infinity).padding(.top, 30)
                }
            }
            .padding(.horizontal, 20).padding(.top, 10).padding(.bottom, 36)
            .frame(maxWidth: 800)
            .frame(maxWidth: .infinity)
        }
        .background {
            RadialGradient(colors: [Color.blurple.opacity(0.22), .clear],
                           center: .topLeading, startRadius: 10, endRadius: 400)
                .background(Color.cinema).ignoresSafeArea()
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Link(destination: URL(string: "https://www.themoviedb.org/person/\(id)")!) {
                    Label("View on TMDB", systemImage: "arrow.up.right.square")
                }
            }
        }
        .task(id: attempt) {
            guard person == nil else { return }
            errorMessage = nil
            do {
                person = try await library.catalog?.person(id: id)
            } catch {
                if !Task.isCancelled { errorMessage = error.localizedDescription }
            }
        }
    }

    private var profile: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 14))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 18))
        return layout {
            Artwork(path: person?.profilePath ?? profilePath, kind: .portrait)
                .frame(width: 112, height: 154)
                .clipShape(.rect(cornerRadius: 18))
                .overlay { RoundedRectangle(cornerRadius: 18).strokeBorder(.white.opacity(0.14)) }
            VStack(alignment: .leading, spacing: 8) {
                Text(person?.name ?? name)
                    .font(.title.bold()).tracking(-0.6)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("profile-\(id)")
                if let role = person?.knownForDepartment {
                    Text(role).font(.subheadline.bold()).foregroundStyle(Color.blurple)
                }
                if let year = person?.birthday?.prefix(4), !year.isEmpty {
                    if let end = person?.deathday?.prefix(4), !end.isEmpty {
                        Text("\(year) – \(end)").font(.subheadline)
                    } else {
                        Text("Born \(year)").font(.subheadline)
                    }
                }
                if let place = person?.placeOfBirth, !place.isEmpty {
                    Text(place).font(.footnote).foregroundStyle(.secondary)
                }
            }
        }
    }

    @ViewBuilder
    private func filmography(_ credits: Filmography) -> some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
            : AnyLayout(HStackLayout(spacing: 8))
        layout {
            Text("Filmography").font(.title2.bold()).accessibilityAddTraits(.isHeader)
            if !typeSize.isAccessibilitySize { Spacer() }
            if credits.sections.count > 1 {
                Menu {
                    Picker("Role", selection: $department) {
                        Text("All roles (\(credits.titleCount))").tag(String?.none)
                        ForEach(credits.sections) { section in
                            Text("\(section.id) (\(section.works.count))").tag(Optional(section.id))
                        }
                    }
                } label: {
                    HStack(spacing: 5) {
                        Text(department ?? "All roles")
                        Image(systemName: "chevron.down").font(.caption.bold())
                    }
                    .font(.subheadline.weight(.semibold))
                }
                .accessibilityIdentifier("role-filter")
            }
        }
        .padding(.top, 26).padding(.bottom, 6)

        ForEach(credits.sections.filter { department == nil || $0.id == department }) { section in
            HStack(spacing: 8) {
                Text(section.id).font(.headline).accessibilityAddTraits(.isHeader)
                Text(section.works.count, format: .number)
                    .font(.caption.bold()).monospacedDigit()
                    .padding(.horizontal, 8).padding(.vertical, 3)
                    .background(Color.blurple.opacity(0.15), in: Capsule())
            }
            .foregroundStyle(Color.blurple)
            .padding(.top, 18).padding(.bottom, 8)
            ForEach(section.works) { work in
                CreditRow(work: work)
                Divider().padding(.leading, 62)
            }
        }
    }
}

private struct CreditRow: View {
    let work: Filmography.Work

    var body: some View {
        if let movie = work.movie {
            NavigationLink {
                MovieDetail(movie: movie)
            } label: {
                row
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("credit-movie-\(movie.id)")
        } else {
            Link(destination: URL(string: "https://www.themoviedb.org/tv/\(work.id.number)")!) {
                row
            }
            .buttonStyle(.plain)
            .accessibilityHint("Opens this TV show on TMDB")
        }
    }

    private var row: some View {
        HStack(spacing: 14) {
            Group {
                if let movie = work.movie {
                    MoviePoster(movie: movie)
                } else {
                    // TV and movie IDs can overlap on TMDB.
                    Artwork(path: work.posterPath, kind: .poster)
                }
            }
            .frame(width: 48, height: 72)
            .clipShape(.rect(cornerRadius: 8))
            VStack(alignment: .leading, spacing: 4) {
                Text(work.title).font(.headline)
                if !work.roles.isEmpty {
                    Text(work.roles.joined(separator: " · ")).font(.subheadline).foregroundStyle(.secondary)
                }
                HStack(spacing: 6) {
                    Text(work.movie == nil ? "TV" : "Movie")
                    if !work.date.isEmpty { Text(String(work.date.prefix(4))) }
                }
                .font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            Image(systemName: work.movie == nil ? "arrow.up.right" : "chevron.right")
                .font(.caption.bold()).foregroundStyle(.tertiary)
        }
        .padding(.vertical, 10).contentShape(Rectangle())
    }
}
