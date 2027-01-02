import SwiftUI

struct ExploreView: View {
    private enum Scope { case movies, people }
    @State private var scope: Scope = .movies
    let catalog: Catalog
    @State private var query = ""
    @State private var submittedTerm: String?
    @FocusState private var focused: Bool
    @Environment(\.colorSchemeContrast) private var contrast

    private var term: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var searching: Bool { focused || !term.isEmpty }

    private var searchPrompt: String {
        guard searching else { return "Search movies or people" }
        return scope == .movies ? "Search movies" : "Search people"
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if !focused { header }
                searchField
                if searching {
                    Picker("Search for", selection: $scope) {
                        Text("Movies").tag(Scope.movies)
                        Text("People").tag(Scope.people)
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal, 20)
                    .padding(.bottom, 18)
                } else {
                    Capsule()
                        .fill(Color.blurple.opacity(contrast == .increased ? 1 : 0.7))
                        .frame(height: 2)
                        .padding(.horizontal, 20)
                        .padding(.top, 10).padding(.bottom, 12)
                        .accessibilityHidden(true)
                }

                if term.count >= 2 || term == submittedTerm {
                    Group {
                        switch scope {
                        case .movies:
                            SearchResults(query: term, search: catalog.search) { movies in
                                PosterGrid(movies: movies)
                            }
                        case .people:
                            SearchResults(query: term, search: catalog.searchPeople) { people in
                                PeopleList(people: people)
                            }
                        }
                    }
                    .id(term)
                } else if !searching {
                    WatchlistView()
                } else {
                    Spacer(minLength: 0)
                }
            }
            .background(Color.cinema.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .onChange(of: searching) {
                if !searching { scope = .movies }
            }
        }
    }

    private var header: some View {
        HStack(spacing: 8) {
            ReelMark().fill(Color.blurple, style: FillStyle(eoFill: true))
                .frame(width: 29, height: 29).accessibilityHidden(true)
            Text("Movie\(Text("Geek").foregroundStyle(Color.blurple))")
                .font(.system(.title, design: .rounded, weight: .black))
                .tracking(-1.2)
                .lineLimit(1).minimumScaleFactor(0.7)
            Spacer()
        }
        .padding(.horizontal, 20).padding(.vertical, 6)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    private var searchField: some View {
        HStack(spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass").fontWeight(.medium).foregroundStyle(.secondary)
                TextField(searchPrompt, text: $query)
                    .focused($focused)
                    .autocorrectionDisabled()
                    .submitLabel(.search)
                    .onChange(of: term) {
                        if term != submittedTerm { submittedTerm = nil }
                    }
                    .onSubmit {
                        // Allow one-character titles like “M” only on explicit submission.
                        submittedTerm = term.count == 1 ? term : nil
                        focused = false
                    }
                if !query.isEmpty {
                    Button("Clear search", systemImage: "xmark.circle.fill") { query = "" }
                        .labelStyle(.iconOnly).foregroundStyle(.secondary)
                        .frame(width: 36, height: 44)
                }
            }
            .padding(.leading, 16).padding(.trailing, 8)
            .frame(minHeight: 48)
            .background(.white.opacity(0.075), in: .rect(cornerRadius: 16))
            .overlay {
                RoundedRectangle(cornerRadius: 16).strokeBorder(focused ? Color.blurple.opacity(0.65) : .white.opacity(0.06))
            }
            .contentShape(Rectangle())
            .onTapGesture { focused = true }
            if focused {
                Button("Cancel") { query = ""; focused = false }
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 14).padding(.bottom, 12)
    }
}

// The same five-spoke reel as the app icon.
struct ReelMark: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let unit = rect.width / 750
        let center = CGPoint(x: rect.minX + 357 * unit, y: rect.midY)
        func hole(_ x: CGFloat, _ y: CGFloat, radius: CGFloat) -> CGRect {
            CGRect(x: center.x + (x - radius) * unit, y: center.y + (y - radius) * unit,
                   width: 2 * radius * unit, height: 2 * radius * unit)
        }
        path.addEllipse(in: hole(0, 0, radius: 357))
        for index in 0..<5 {
            let angle = CGFloat.pi * (CGFloat(index) * 0.4 - 0.5)
            path.addEllipse(in: hole(204 * cos(angle), 204 * sin(angle), radius: 100))
        }
        path.addEllipse(in: hole(0, 0, radius: 48))
        let tail = CGRect(x: center.x, y: center.y + 307 * unit, width: 390 * unit, height: 50 * unit)
        var outline = Path()
        outline.addRoundedRect(in: tail, cornerSize: CGSize(width: 25 * unit, height: 25 * unit))
        return path.union(outline, eoFill: true)
    }
}

private struct WatchlistView: View {
    @Environment(Library.self) private var library
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let lists = library.lists
        let entries = lists.entries(in: .watchlist)
        let watching = library.reminders.active.values.sorted { $0.startedAt > $1.startedAt }
        VStack(spacing: 0) {
            if watching.isEmpty { header(count: entries.count) }
            if watching.isEmpty && (lists.loadFailed || entries.isEmpty) {
                emptyState
            } else {
                ScrollView {
                    if !watching.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Watching").font(.title2.bold()).accessibilityAddTraits(.isHeader)
                            ForEach(watching) { reminder in
                                WatchingRow(reminder: reminder)
                            }
                        }
                        .padding(.horizontal, 20).padding(.bottom, 16)
                        header(count: entries.count)
                    }
                    if lists.loadFailed || entries.isEmpty {
                        emptyState
                    } else {
                        PosterGrid(entries: entries).padding(.vertical, 12)
                    }
                }
                .id(lists.watchlistOrder)
            }
        }
    }

    private func header(count: Int) -> some View {
        let stacked = typeSize >= .xxLarge
        let layout = stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
                             : AnyLayout(HStackLayout(spacing: 8))
        return layout {
            HStack(spacing: 8) {
                Image(systemName: "bookmark.fill")
                    .font(.title3).foregroundStyle(Color.blurple).accessibilityHidden(true)
                Text("Watchlist").font(.title2.bold()).accessibilityAddTraits(.isHeader)
                if count > 0 {
                    Text(count, format: .number)
                        .font(.caption.bold()).monospacedDigit()
                        .foregroundStyle(Color.blurple)
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(Color.blurple.opacity(0.15), in: Capsule())
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if count > 0 { orderMenu }
        }
        .padding(.horizontal, 20)
    }

    @ViewBuilder private var emptyState: some View {
        if library.lists.loadFailed {
            ContentUnavailableView("Couldn’t read your movies", systemImage: "exclamationmark.triangle")
        } else {
            ContentUnavailableView("Your watchlist is empty", systemImage: "bookmark",
                                   description: Text("Tap Watchlist on a movie to save it here."))
        }
    }

    private var orderMenu: some View {
        @Bindable var lists = library.lists
        return Menu {
            Picker("Date saved", selection: $lists.watchlistOrder) {
                ForEach(WatchlistOrder.allCases, id: \.self) { order in
                    Text(order.title).tag(order)
                }
            }
        } label: {
            Label(lists.watchlistOrder.title, systemImage: "arrow.up.arrow.down")
                .font(.subheadline.weight(.semibold)).frame(minHeight: 44)
        }
        .accessibilityIdentifier("watchlist-order")
        .accessibilityHint("Sort by date saved")
    }
}

private struct SearchResults<Item: Identifiable & Decodable & Sendable, Content: View>: View {
    let query: String
    let search: (String, Int) async throws -> SearchPage<Item>
    @ViewBuilder let content: ([Item]) -> Content

    var body: some View {
        PagedResults(debounce: query.count >= 2, load: { try await search(query, $0) }) {
            ContentUnavailableView.search(text: query)
        } content: { results in
            content(results)
        }
    }
}
