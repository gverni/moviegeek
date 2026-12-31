import SwiftUI

struct RelatedPicker: View {
    private enum Scope { case all, cast, crew }

    let movie: Movie
    let catalog: Catalog
    private let people: [Collaborator]
    private let filmmakers: Set<Int>
    @State private var scope: Scope = .all
    @State private var query = ""
    @State private var selected: [Collaborator] = []
    @FocusState private var searching: Bool

    init(movie: Movie, credits: Credits, catalog: Catalog) {
        self.movie = movie
        self.catalog = catalog
        people = credits.collaborators
        filmmakers = Set((credits.directors + credits.writers + credits.cinematographers).compactMap(\.id))
    }

    var body: some View {
        VStack(spacing: 0) {
            filters
            peopleList
        }
        .frame(maxWidth: 800)
        .frame(maxWidth: .infinity)
        .background(Color.cinema)
        .navigationTitle("Find related")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !selected.isEmpty {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Clear") { selected.removeAll() }
                        .accessibilityLabel("Clear selection")
                }
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { selectionBar }
    }

    private var filters: some View {
        VStack(alignment: .leading, spacing: 12) {
            if !searching {
                Text("Choose people from **\(movie.title)** to find other movies that credit everyone selected.")
                    .font(.subheadline).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Filter by name or role", text: $query)
                    .focused($searching)
                    .autocorrectionDisabled()
                    .submitLabel(.done)
                    .onSubmit { searching = false }
                if !query.isEmpty {
                    Button("Clear filter", systemImage: "xmark.circle.fill") { query = "" }
                        .labelStyle(.iconOnly).foregroundStyle(.secondary)
                        .frame(width: 36, height: 44)
                }
            }
            .padding(.leading, 16).padding(.trailing, 8)
            .frame(minHeight: 46)
            .background(.white.opacity(0.075), in: .rect(cornerRadius: 15))
            Picker("Credits", selection: $scope) {
                Text("All").tag(Scope.all)
                Text("Cast").tag(Scope.cast)
                Text("Crew").tag(Scope.crew)
            }
            .pickerStyle(.segmented)
        }
        .padding(.horizontal, 20).padding(.vertical, 12)
    }

    private var peopleList: some View {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let matches = people.filter { $0.matches(term) }
        let leads = scope == .all ? matches.filter { filmmakers.contains($0.id) } : []
        let cast = scope == .crew ? [] : matches.filter {
            !$0.characters.isEmpty && (scope == .cast || !filmmakers.contains($0.id))
        }
        let crew = scope == .cast ? [] : matches.filter {
            !$0.jobs.isEmpty && (scope == .crew || ($0.characters.isEmpty && !filmmakers.contains($0.id)))
        }
        return ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                section("Filmmakers", people: leads)
                section("Cast", people: cast)
                section("Crew", people: crew)
                if leads.isEmpty && cast.isEmpty && crew.isEmpty {
                    ContentUnavailableView("No matches", systemImage: "person.crop.circle.badge.questionmark",
                                           description: Text("Try a different name, role or group."))
                }
            }
            .padding(.horizontal, 20).padding(.bottom, 8)
        }
        .scrollDismissesKeyboard(.immediately)
        .id(scope)
    }

    @ViewBuilder
    private func section(_ title: LocalizedStringKey, people: [Collaborator]) -> some View {
        if !people.isEmpty {
            HStack(spacing: 8) {
                Text(title).font(.headline).accessibilityAddTraits(.isHeader)
                Text(people.count, format: .number).font(.caption.bold()).monospacedDigit()
                    .foregroundStyle(Color.blurple)
                    .padding(.horizontal, 8).padding(.vertical, 3)
                    .background(Color.blurple.opacity(0.15), in: Capsule())
            }
            .padding(.top, 14).padding(.bottom, 6)
            ForEach(people) { person in
                let isSelected = selected.contains { $0.id == person.id }
                Button {
                    searching = false
                    if isSelected {
                        selected.removeAll { $0.id == person.id }
                    } else {
                        selected.append(person)
                    }
                } label: {
                    HStack(spacing: 14) {
                        Artwork(path: person.profilePath, kind: .portrait)
                            .frame(width: 46, height: 56)
                            .clipShape(.rect(cornerRadius: 10))
                        VStack(alignment: .leading, spacing: 4) {
                            Text(person.name).font(.headline)
                            Text(person.roles).font(.subheadline).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                            .font(.title2)
                            .foregroundStyle(isSelected ? Color.blurple : Color.secondary)
                    }
                    .padding(.vertical, 9)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
                .accessibilityIdentifier("select-person-\(person.id)")
                Divider().padding(.leading, 60)
            }
        }
    }

    private var selectionBar: some View {
        VStack(spacing: 10) {
            if !selected.isEmpty {
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(selected) { person in
                            Button {
                                selected.removeAll { $0.id == person.id }
                            } label: {
                                HStack(spacing: 7) {
                                    Text(person.name).font(.subheadline.weight(.medium))
                                    Image(systemName: "xmark").font(.caption2.bold())
                                }
                                .padding(.horizontal, 12).padding(.vertical, 8)
                                .background(Color.blurple.opacity(0.18), in: Capsule())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Remove \(person.name)")
                        }
                    }
                }
                .scrollIndicators(.hidden)
                .defaultScrollAnchor(.trailing, for: .sizeChanges)
                .contentMargins(.horizontal, 20, for: .scrollContent)
            }
            NavigationLink {
                RelatedResults(movie: movie, people: selected, catalog: catalog)
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "film.stack")
                    Text("Show movies")
                    if !selected.isEmpty {
                        Text("· \(selected.count) selected").fontWeight(.regular)
                    }
                }
                .font(.headline).frame(maxWidth: .infinity)
            }
            .buttonStyle(.glassProminent)
            .controlSize(.large)
            .disabled(selected.isEmpty)
            .accessibilityIdentifier("show-related")
            .padding(.horizontal, 20)
        }
        .padding(.vertical, 10)
        .frame(maxWidth: 800)
        .frame(maxWidth: .infinity)
        .background(.ultraThinMaterial)
    }
}

private struct RelatedResults: View {
    let movie: Movie
    let people: [Collaborator]
    let catalog: Catalog

    var body: some View {
        PagedResults(debounce: false, load: { page in
            try await catalog.relatedMovies(people: Set(people.map(\.id)), excluding: movie.id, page: page)
        }) {
            ContentUnavailableView("No other movies found", systemImage: "film.stack",
                                   description: Text("Try changing the selection from \(movie.title)."))
        } content: { movies in
            VStack(alignment: .leading, spacing: 16) {
                Text(people.map(\.name).formatted(.list(type: .and)))
                    .font(.headline).padding(.horizontal, 20)
                PosterGrid(movies: movies)
            }
            .padding(.top, 12)
        }
        .background(Color.cinema)
        .navigationTitle("Related movies")
        .navigationBarTitleDisplayMode(.inline)
    }
}
