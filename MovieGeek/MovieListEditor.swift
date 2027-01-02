import SwiftUI

struct MovieListActions: View {
    let movie: Movie
    let runtime: Int?
    let loadingRuntime: Bool
    @Environment(Library.self) private var library
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var editor: MovieList?
    @State private var selection: MovieEntry?

    var body: some View {
        let layout = typeSize >= .xxLarge ? AnyLayout(VStackLayout(spacing: 10))
                                         : AnyLayout(HStackLayout(spacing: 12))
        let bookmarked = library.lists.entry(for: movie, in: .watchlist) != nil
        let history = library.lists.history(for: movie)
        layout {
            Button { editor = .watchlist } label: {
                Label("Watchlist", systemImage: bookmarked ? "bookmark.fill" : "bookmark")
                    .font(.headline).lineLimit(1).minimumScaleFactor(0.8)
                    .foregroundStyle(bookmarked ? Color.blurple : .white)
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .glassEffect(.regular.interactive())
            .accessibilityLabel(bookmarked ? MovieList.watchlist.editLabel : MovieList.watchlist.addLabel)
            .accessibilityValue(bookmarked ? "Saved" : "")
            WatchingButton(movie: movie, runtime: runtime, loadingRuntime: loadingRuntime,
                           watched: !history.isEmpty) { editor = .watched }
        }
        .sheet(item: $editor) { list in
            MovieListEditor(movie: movie, list: list,
                            existing: list == .watchlist ? library.lists.entry(for: movie, in: list) : nil,
                            startedAt: library.reminders.active[movie.id]?.startedAt)
        }

        if !history.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                Label("Viewing history", systemImage: "clock.arrow.circlepath")
                    .font(.headline).padding(.bottom, 6)
                ForEach(history) { entry in
                    if let viewing = entry.viewing {
                        Button { selection = entry } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 5) {
                                    HStack {
                                        Text(viewing.dateLabel).font(.subheadline.weight(.semibold))
                                        if let score = viewing.rating {
                                            Label("\(score)/10", systemImage: "star.fill")
                                                .foregroundStyle(Color.blurple).font(.caption.bold())
                                        }
                                    }
                                    if !entry.note.isEmpty {
                                        Text(entry.note).font(.subheadline).lineLimit(2).foregroundStyle(.secondary)
                                    }
                                }
                                Spacer()
                                Image(systemName: "pencil").foregroundStyle(Color.blurple)
                            }
                            .padding(.vertical, 12).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint("Edit or delete this viewing")
                        .accessibilityIdentifier("edit-viewing")
                        if entry.id != history.last?.id { Divider() }
                    }
                }
            }
            .padding(.horizontal, 16).padding(.top, 14).padding(.bottom, 4)
            .background(.white.opacity(0.055), in: .rect(cornerRadius: 18))
            .sheet(item: $selection) { entry in
                MovieListEditor(movie: movie, list: .watched, existing: entry)
            }
        }
    }
}

struct MovieListEditor: View {
    let movie: Movie
    let list: MovieList
    let existing: MovieEntry?
    var isEditing: Bool { existing != nil }
    private let watchlistNote: String?
    @Environment(Library.self) private var library
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @FocusState private var writing: Bool
    @State private var text: String
    @State private var date: Date
    @State private var rating: Int?
    @State private var confirmRemoval = false
    @State private var saveFailed = false

    init(movie: Movie, list: MovieList, existing: MovieEntry?, startedAt: Date? = nil) {
        self.movie = movie
        self.list = list
        self.existing = existing
        watchlistNote = existing?.watchlistNote
        _text = State(initialValue: existing?.note ?? "")
        _date = State(initialValue: existing?.viewing?.date ?? startedAt ?? .now)
        _rating = State(initialValue: existing?.viewing?.rating)
    }

    private var saveTitle: String {
        if isEditing { return "Save changes" }
        return list == .watchlist ? "Save to watchlist" : "Save as watched"
    }

    private var placeholder: String {
        list == .watchlist
            ? "Who recommended it? Maybe a friend, a podcast or a review you read…"
            : "What stood out? A scene, a performance or how it made you feel…"
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    HStack(spacing: 16) {
                        MoviePoster(movie: movie)
                            .frame(width: 60, height: 90)
                            .clipShape(.rect(cornerRadius: 9))
                        VStack(alignment: .leading, spacing: 5) {
                            Text(movie.title).font(.title2.bold())
                            if let year = movie.year { Text(year).foregroundStyle(.white.opacity(0.68)) }
                        }
                    }
                    if list == .watched {
                        DatePicker("Date watched", selection: $date, displayedComponents: .date)
                            .font(.headline)
                        StarPicker(rating: $rating)
                    }
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(list == .watchlist ? "Why I want to watch it" : "My review").font(.headline)
                            Spacer()
                            Text("Optional").font(.subheadline).foregroundStyle(.white.opacity(0.68))
                        }
                        TextField(list == .watchlist ? "Watchlist note" : "Review", text: $text,
                                  prompt: Text(placeholder).foregroundStyle(.white.opacity(0.62)), axis: .vertical)
                            .focused($writing)
                            .lineLimit(4...8)
                            .padding(15)
                            .background(.white.opacity(0.075), in: .rect(cornerRadius: 16))
                            .overlay {
                                RoundedRectangle(cornerRadius: 16)
                                    .strokeBorder(writing ? Color.blurple : .white.opacity(0.08))
                            }
                            .accessibilityLabel(list == .watchlist ? "Watchlist note" : "Review")
                            .accessibilityIdentifier("movie-note")
                    }
                    if let watchlistNote {
                        VStack(alignment: .leading, spacing: 6) {
                            Label("Original watchlist note", systemImage: "bookmark.fill")
                                .font(.subheadline.bold()).foregroundStyle(Color.blurple)
                            Text(watchlistNote).font(.subheadline).textSelection(.enabled)
                        }
                    }
                    if isEditing {
                        Button(list.removeLabel, role: .destructive) { confirmRemoval = true }
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .confirmationDialog(list == .watched ? "Delete this viewing and its review?" : "Remove \(movie.title) and its saved details?",
                                                isPresented: $confirmRemoval, titleVisibility: .visible) {
                                Button(list.removeLabel, role: .destructive) { commit(removing: true) }
                            }
                    }
                }
                .padding(.horizontal, 22).padding(.vertical, 12)
            }
            .scrollDismissesKeyboard(.interactively)
            .safeAreaInset(edge: .bottom) {
                Button { commit(removing: false) } label: {
                    Label(saveTitle, systemImage: isEditing ? "checkmark" : list.icon + ".fill")
                        .font(.headline).frame(maxWidth: .infinity)
                }
                .buttonStyle(.glassProminent).controlSize(.large)
                .padding(.horizontal, 22).padding(.vertical, 10)
            }
            .background {
                RadialGradient(colors: [Color.blurple.opacity(0.14), .clear],
                               center: .topLeading, startRadius: 0, endRadius: 370)
                    .background(Color.cinema).ignoresSafeArea()
            }
            .navigationTitle(isEditing ? list.editLabel : list.addLabel)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", systemImage: "xmark") { dismiss() }
                }
            }
            .alert("Couldn’t update your movies", isPresented: $saveFailed) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("Your changes haven’t been saved. Please try again.")
            }
        }
        .presentationDetents(detents)
        .presentationDragIndicator(.visible)
    }

    private var detents: Set<PresentationDetent> {
        // Keep longer review forms at full height while the keyboard opens.
        if typeSize.isAccessibilitySize || (list == .watched && isEditing) { return [.large] }
        return [.height(list == .watched ? 615 : (isEditing ? 504 : 440)), .large]
    }

    private func commit(removing: Bool) {
        do {
            if removing {
                if let existing { try library.lists.remove(existing) }
            } else {
                let viewing = list == .watched ? Viewing(date: date, rating: rating) : nil
                var item = movie
                item.posterPath = library.posters.path(for: movie, lists: library.lists)
                try library.lists.save(MovieEntry(id: existing?.id ?? UUID(), movie: item, note: text, viewing: viewing))
                if !isEditing && list == .watched {
                    library.reminders.cancel(movieID: movie.id)
                }
            }
            dismiss()
        } catch {
            saveFailed = true
        }
    }
}

private struct StarPicker: View {
    @Binding var rating: Int?
    @State private var confirmingSeven = false
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text("My rating").font(.headline)
                Spacer()
                if let rating {
                    Text("\(rating)/10").font(.headline).monospacedDigit().foregroundStyle(Color.blurple)
                    Button("Clear rating", systemImage: "xmark.circle.fill") { self.rating = nil }
                        .labelStyle(.iconOnly).foregroundStyle(.white.opacity(0.68))
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                        .padding(.vertical, -11).padding(.trailing, -11)
                } else {
                    Text("Optional").font(.subheadline).foregroundStyle(.white.opacity(0.68))
                }
            }
            let columns = typeSize.isAccessibilitySize ? 5 : 10
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(minimum: 0), spacing: 0), count: columns)) {
                ForEach(Viewing.scores, id: \.self) { score in
                    let filled = score <= (rating ?? 0)
                    Button {
                        if score == 7 {
                            confirmingSeven = true
                        } else {
                            rating = rating == score ? nil : score
                        }
                    } label: {
                        VStack(spacing: 5) {
                            Image(systemName: filled ? "star.fill" : "star")
                                .resizable().scaledToFit().frame(maxWidth: 26, maxHeight: 26)
                            Text(score, format: .number).font(.caption.weight(.medium)).monospacedDigit()
                        }
                        .foregroundStyle(filled ? Color.blurple : .white.opacity(0.64))
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(score) out of 10")
                    .accessibilityIdentifier("rating-\(score)")
                    .accessibilityAddTraits(rating == score ? .isSelected : [])
                }
            }
        }
        .alert("Are you sure it's a 7?", isPresented: $confirmingSeven) {
            Button("Choose 6") { rating = 6 }
            Button("Keep 7") { rating = 7 }
            Button("Choose 8") { rating = 8 }
        } message: {
            Text("Seven is often the safe choice. Take a moment to think about how you really felt.\n\nWas it good but nothing special, or was it genuinely great?")
        }
    }
}
