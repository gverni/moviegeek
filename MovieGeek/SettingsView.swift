import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @Environment(Library.self) private var library
    @State private var changingToken = false
    @State private var confirmingDisconnect = false
    @State private var importing = false
    @State private var reading = false
    @State private var preview: MovieImport?
    @State private var importedCount: Int?
    @State private var exporting = false
    @State private var document: MovieCSV?
    @State private var filename = ""
    @State private var failure: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Button { changingToken = true } label: {
                        HStack {
                            Label("Change API token", systemImage: "key.fill")
                            Spacer()
                            Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(.tertiary)
                        }
                    }
                    .foregroundStyle(.primary)
                    Button("Disconnect", role: .destructive) { confirmingDisconnect = true }
                        .confirmationDialog("Remove the saved TMDB token?", isPresented: $confirmingDisconnect,
                                            titleVisibility: .visible) {
                            Button("Disconnect and remove token", role: .destructive) {
                                do { try library.disconnect() }
                                catch { failure = error.localizedDescription }
                            }
                        } message: {
                            Text("Your movie lists will stay on this device.")
                        }
                } header: {
                    Text("TMDB")
                } footer: {
                    Text("Your API Read Access Token is stored in Keychain on this device.")
                }

                Section {
                    if library.lists.loadFailed {
                        Label("Couldn’t read your movies", systemImage: "exclamationmark.triangle")
                    } else {
                        Button { importing = true } label: {
                            HStack {
                                Label("Import MovieGeek CSV", systemImage: "square.and.arrow.down")
                                Spacer()
                                if reading { ProgressView() }
                            }
                        }
                        .disabled(reading)
                        .accessibilityIdentifier("import-csv")
                    }
                } header: {
                    Text("Import movies")
                } footer: {
                    Text("Select one or both MovieGeek files. Review new entries before saving. Existing entries stay as they are.")
                }

                Section {
                    exportButton(.watched)
                    exportButton(.watchlist)
                } header: {
                    Text("Export movies")
                } footer: {
                    Text("Save separate CSV files with your dates, notes and ratings. Watched includes one row per viewing.")
                }

                Section {
                    Link(destination: URL(string: "https://www.themoviedb.org")!) {
                        Image("TMDB").renderingMode(.original).resizable().scaledToFit()
                            .frame(width: 104).accessibilityLabel("The Movie Database")
                    }
                    .frame(maxWidth: .infinity)
                    .listRowBackground(Color.clear)
                } footer: {
                    Text("This product uses the TMDB API but is not endorsed or certified by TMDB.")
                        .multilineTextAlignment(.center).frame(maxWidth: .infinity)
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.cinema.ignoresSafeArea())
            .navigationTitle("Settings")
            .sheet(isPresented: $changingToken) { TokenView(mode: .settings) }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.commaSeparatedText],
                          allowsMultipleSelection: true) { result in
                Task {
                    reading = true
                    defer { reading = false }
                    do {
                        let urls = try result.get()
                        guard !urls.isEmpty else { return }
                        let entries = try await MovieCSV.read(urls)
                        preview = library.lists.preview(entries)
                    } catch CocoaError.userCancelled {
                    } catch {
                        failure = error.localizedDescription
                    }
                }
            }
            .sheet(item: $preview) { plan in
                ImportPreview(plan: plan) {
                    do {
                        importedCount = try library.lists.apply(plan)
                        preview = nil
                    } catch {
                        preview = nil
                        failure = error.localizedDescription
                    }
                }
            }
            .alert("Import complete", isPresented: Binding(
                get: { importedCount != nil }, set: { if !$0 { importedCount = nil } }
            )) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(importedCount == 1 ? "Added 1 entry." : "Added \(importedCount ?? 0) entries.")
            }
            .fileExporter(isPresented: $exporting, document: document,
                          contentType: .commaSeparatedText, defaultFilename: filename) { result in
                document = nil
                if case .failure(let error) = result, (error as? CocoaError)?.code != .userCancelled {
                    failure = error.localizedDescription
                }
            }
            .alert("Couldn’t complete the request", isPresented: Binding(
                get: { failure != nil }, set: { if !$0 { failure = nil } }
            )) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(failure ?? "")
            }
        }
    }

    private func exportButton(_ list: MovieList) -> some View {
        let entries = library.lists.entries(in: list)
        let count = entries.count
        let subtitle = list == .watched
            ? (count == 1 ? "1 viewing" : "\(count) viewings")
            : (count == 1 ? "1 movie" : "\(count) movies")
        return Button {
            filename = "MovieGeek-\(list.title)"
            document = MovieCSV(list: list, entries: entries)
            exporting = true
        } label: {
            HStack(spacing: 14) {
                Image(systemName: list.icon + ".fill").frame(width: 24).foregroundStyle(Color.blurple)
                VStack(alignment: .leading, spacing: 4) {
                    Text(list.title)
                    Text(subtitle)
                        .font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "square.and.arrow.up").foregroundStyle(Color.blurple)
            }
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Export \(list.title)")
        .accessibilityValue(subtitle)
        .accessibilityIdentifier("export-\(list.rawValue)")
        .disabled(entries.isEmpty)
    }
}

private struct ImportPreview: View {
    let plan: MovieImport
    let save: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                let watched = plan.additions.filter { $0.viewing != nil }.count
                Section {
                    LabeledContent("New viewings", value: "\(watched)")
                    LabeledContent("New bookmarks", value: "\(plan.additions.count - watched)")
                    LabeledContent("Duplicates skipped", value: "\(plan.skipped)")
                } footer: {
                    Text("MovieGeek keeps existing reviews, ratings and bookmarks. Each unique viewing counts separately.")
                }
                if plan.additions.isEmpty {
                    ContentUnavailableView("Nothing new to import", systemImage: "checkmark.circle")
                } else {
                    Section("Ready to add") {
                        ForEach(plan.additions) { entry in
                            HStack(spacing: 14) {
                                Image(systemName: entry.list.icon + ".fill")
                                    .foregroundStyle(Color.blurple).frame(width: 22)
                                    .accessibilityLabel(entry.list.title)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(entry.movie.title).font(.headline)
                                    HStack {
                                        if let viewing = entry.viewing {
                                            Text(viewing.dateLabel)
                                            if let score = viewing.rating {
                                                Label("\(score)/10", systemImage: "star.fill")
                                                    .foregroundStyle(Color.blurple)
                                            }
                                        } else if let saved = entry.savedAt {
                                            Text("Saved \(saved.formatted(date: .abbreviated, time: .omitted))")
                                        }
                                    }
                                    .font(.subheadline).foregroundStyle(.secondary)
                                    if !entry.note.isEmpty {
                                        Text(entry.note).font(.footnote).lineLimit(2)
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.cinema.ignoresSafeArea())
            .navigationTitle("Review import")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", systemImage: "xmark") { dismiss() }
                }
            }
            .safeAreaInset(edge: .bottom) {
                if !plan.additions.isEmpty {
                    Button(action: save) {
                        Text("Import \(plan.additions.count) \(plan.additions.count == 1 ? "entry" : "entries")")
                            .font(.headline).frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glassProminent).controlSize(.large)
                    .accessibilityIdentifier("confirm-import")
                    .padding()
                }
            }
        }
    }
}
