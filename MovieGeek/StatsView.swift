import SwiftUI

struct StatsView: View {
    @Environment(Library.self) private var library
    @State private var year: Int?

    var body: some View {
        let lists = library.lists
        let stats = ViewingStats(history: lists.entries(in: .watched), year: year)
        NavigationStack {
            Group {
                if lists.loadFailed {
                    ContentUnavailableView("Couldn’t read your movies", systemImage: "exclamationmark.triangle")
                } else if stats.viewings.isEmpty {
                    ContentUnavailableView("No stats yet", systemImage: "chart.bar.fill",
                                           description: Text("Log your first viewing to see your movie stats here."))
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 24) {
                            PeriodPicker(years: stats.years, year: $year)
                            Overview(stats: stats)
                            StatsChart.activity(stats)
                            TopFilms(entries: stats.ranked)
                            RatingsSection(stats: stats)
                        }
                        .padding(.horizontal, 20).padding(.top, 6).padding(.bottom, 30)
                        .frame(maxWidth: 800)
                        .frame(maxWidth: .infinity)
                    }
                }
            }
            .navigationTitle("Stats")
            .background {
                LinearGradient(colors: [Color.blurple.opacity(0.12), .clear],
                               startPoint: .top, endPoint: .center)
                    .background(Color.cinema).ignoresSafeArea()
            }
            .navigationDestination(for: ViewingStats.Selection.self) { selection in
                StatsResults(selection: selection, year: year)
            }
            .onChange(of: stats.years) {
                if let year, !stats.years.contains(year) { self.year = nil }
            }
        }
    }
}

private struct PeriodPicker: View {
    let years: [Int]
    @Binding var year: Int?

    var body: some View {
        ViewThatFits(in: .horizontal) {
            if years.count <= 4 {
                HStack(spacing: 4) {
                    option(nil)
                    ForEach(years, id: \.self) { option($0) }
                }
            }
            HStack(spacing: 4) {
                option(nil)
                moreYears
            }
        }
        .padding(4)
        .background(.white.opacity(0.08), in: .rect(cornerRadius: 16))
    }

    private func option(_ value: Int?) -> some View {
        Button { year = value } label: {
            Text(value.map(String.init) ?? "All time")
                .font(.subheadline.weight(.semibold))
                .fixedSize(horizontal: true, vertical: false)
                .padding(.horizontal, 8)
                .frame(maxWidth: .infinity, minHeight: 36)
                .background(year == value ? Color.indigo : .clear, in: .rect(cornerRadius: 12))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(year == value ? .isSelected : [])
        .accessibilityIdentifier("stats-year-\(value.map(String.init) ?? "all")")
    }

    private var moreYears: some View {
        Menu {
            Picker("Year watched", selection: $year) {
                Text("All time").tag(Int?.none)
                ForEach(years, id: \.self) { value in
                    Text(String(value)).tag(Optional(value))
                }
            }
        } label: {
            HStack(spacing: 4) {
                Text(year.map(String.init) ?? "Year")
                Image(systemName: "chevron.down").font(.caption.bold())
            }
            .font(.subheadline.weight(.semibold))
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity, minHeight: 36)
            .background(year != nil ? Color.indigo : .clear, in: .rect(cornerRadius: 12))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("stats-years")
    }
}

private struct Overview: View {
    let stats: ViewingStats
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let stacked = typeSize.isAccessibilitySize
        let layout = stacked ? AnyLayout(VStackLayout(spacing: 12)) : AnyLayout(HStackLayout(spacing: 0))
        layout {
            metric("Viewings", stats.viewings.count.formatted(), .viewings, "viewings")
            Divider()
            metric("Unique films", stats.unique.count.formatted(), .unique, "unique")
            Divider()
            metric("Avg. rating", stats.average?.formatted(.number.precision(.fractionLength(1))) ?? "—", .rated, "average")
                .disabled(stats.rated.isEmpty)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func metric(_ title: String, _ value: String, _ selection: ViewingStats.Selection, _ id: String) -> some View {
        NavigationLink(value: selection) {
            VStack(spacing: 4) {
                Text(value)
                    .font(.system(.title, design: .rounded, weight: .bold))
                    .monospacedDigit().lineLimit(1).minimumScaleFactor(0.65)
                Text(title).font(.subheadline).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityValue(value)
        .accessibilityIdentifier("stats-\(id)")
    }
}

private struct TopFilms: View {
    let entries: [MovieEntry]
    @ScaledMetric private var width: CGFloat = 102

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Your top 5").font(.title2.bold()).accessibilityAddTraits(.isHeader)
                Spacer()
                if !entries.isEmpty {
                    NavigationLink("See all", value: ViewingStats.Selection.ranked)
                        .font(.subheadline.weight(.semibold))
                        .accessibilityIdentifier("stats-ranking")
                }
            }
            if entries.isEmpty {
                Text("Rate a movie to see your favourites here.")
                    .font(.subheadline).foregroundStyle(.secondary)
            } else {
                ScrollView(.horizontal) {
                    LazyHStack(alignment: .top, spacing: 14) {
                        ForEach(Array(entries.prefix(5).enumerated()), id: \.element.id) { index, entry in
                            if let score = entry.viewing?.rating {
                                poster(entry.movie, rank: index + 1, score: score)
                            }
                        }
                    }
                }
                .scrollIndicators(.hidden)
                .scrollClipDisabled()
                .id(entries.first?.id)
            }
        }
    }

    private func poster(_ movie: Movie, rank: Int, score: Int) -> some View {
        NavigationLink {
            MovieDetail(movie: movie)
        } label: {
            VStack(alignment: .leading, spacing: 7) {
                MoviePoster(movie: movie, saved: true, showsReelPlaceholder: true)
                    .aspectRatio(2/3, contentMode: .fit)
                    .overlay(alignment: .topLeading) {
                        Text("\(rank)").font(.subheadline.bold())
                            .frame(minWidth: 26, minHeight: 26)
                            .background(.black.opacity(0.8), in: Circle())
                            .padding(6)
                    }
                    .clipShape(.rect(cornerRadius: 12))
                    .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(.white.opacity(0.12)) }
                Text(movie.title).lineLimit(2, reservesSpace: true).font(.subheadline.weight(.semibold))
                Label("\(score)/10", systemImage: "star.fill")
                    .font(.caption.bold()).foregroundStyle(Color.blurple)
            }
            .frame(width: min(width, 200))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Number \(rank), \(movie.title), rated \(score) out of 10")
        .accessibilityIdentifier("stats-top-\(movie.id)")
    }
}

private struct RatingsSection: View {
    let stats: ViewingStats

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            StatsChart.ratings(stats)
            if !stats.rated.isEmpty {
                let sevens = stats.distribution[7, default: 0]
                NavigationLink(value: ViewingStats.Selection.rating(7)) {
                    HStack(spacing: 12) {
                        Text("7").font(.system(.title2, design: .rounded, weight: .bold))
                            .frame(minWidth: 40, minHeight: 40)
                            .background(Color.blurple, in: Circle())
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Blue Seven").font(.headline)
                            Text("\(sevens) of \(stats.rated.count) ratings")
                                .font(.subheadline).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(stats.sevenShare, format: .percent.precision(.fractionLength(0)))
                            .font(.title3.bold()).foregroundStyle(Color.blurple)
                        if sevens > 0 {
                            Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(.secondary)
                        }
                    }
                    .padding(14)
                    .background(Color.blurple.opacity(0.13), in: .rect(cornerRadius: 18))
                }
                .buttonStyle(.plain)
                .disabled(sevens == 0)
                .accessibilityIdentifier("stats-blue-seven")
            }
        }
    }
}

private struct StatsResults: View {
    let selection: ViewingStats.Selection
    let year: Int?
    @Environment(Library.self) private var library

    private var title: String {
        switch selection {
        case .viewings: "Viewings"
        case .unique: "Unique films"
        case .rated: "Rated viewings"
        case .ranked: "Highest rated"
        case .year(let value): String(value)
        case .month(let value): ViewingStats.calendar.standaloneMonthSymbols[value - 1]
        case .rating(let score): "Rated \(score)/10"
        }
    }

    var body: some View {
        let stats = ViewingStats(history: library.lists.entries(in: .watched), year: year)
        let entries = stats.entries(for: selection)
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                if entries.isEmpty {
                    ContentUnavailableView("No matching viewings", systemImage: "film")
                }
                ForEach(entries) { entry in
                    if let viewing = entry.viewing {
                        WatchedRow(entry: entry, viewing: viewing, count: 1)
                        Divider().padding(.leading, 88)
                    }
                }
            }
            .padding(.horizontal, 20)
            .frame(maxWidth: 800)
            .frame(maxWidth: .infinity)
        }
        .background(Color.cinema)
        .navigationTitle(title)
        .navigationSubtitle(year.map(String.init) ?? "All time")
        .navigationBarTitleDisplayMode(.inline)
    }
}
