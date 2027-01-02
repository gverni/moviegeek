import Charts
import SwiftUI

struct StatsChart: View {
    private struct Column: Identifiable {
        let id: Int
        let label: String
        let name: String
        let count: Int
        let selection: ViewingStats.Selection
    }

    private let title: String
    private let columns: [Column]
    private let identifier: String
    private let minimumWidth: CGFloat
    @Environment(\.dynamicTypeSize) private var typeSize

    static func activity(_ stats: ViewingStats) -> Self {
        if stats.year != nil {
            let calendar = ViewingStats.calendar
            let labels = calendar.veryShortStandaloneMonthSymbols
            let names = calendar.standaloneMonthSymbols
            let months = (1...12).map { month in
                Column(id: month, label: labels[month - 1], name: names[month - 1],
                       count: stats.activity[month, default: 0], selection: .month(month))
            }
            return Self(title: "Watching activity", columns: months, identifier: "month", minimumWidth: 26)
        }
        let years = stats.years.reversed().map { year in
            Column(id: year, label: String(year), name: String(year),
                   count: stats.activity[year, default: 0], selection: .year(year))
        }
        return Self(title: "Watching activity", columns: years, identifier: "year", minimumWidth: 54)
    }

    static func ratings(_ stats: ViewingStats) -> Self {
        let scores = Viewing.scores.map { score in
            Column(id: score, label: String(score), name: "\(score) out of 10",
                   count: stats.distribution[score, default: 0], selection: .rating(score))
        }
        return Self(title: "Your ratings", columns: scores, identifier: "rating", minimumWidth: 30)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(title).font(.title2.bold()).accessibilityAddTraits(.isHeader)
            if columns.allSatisfy({ $0.count == 0 }) {
                Text("No ratings in this period. Unrated viewings still count towards activity.")
                    .font(.subheadline).foregroundStyle(.secondary)
            } else {
                let width = typeSize.isAccessibilitySize ? max(minimumWidth, 62) : minimumWidth
                GeometryReader { geometry in
                    let slot = max(geometry.size.width / CGFloat(columns.count), width)
                    ScrollView(.horizontal) {
                        plot(slot: slot).frame(width: slot * CGFloat(columns.count))
                    }
                    .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
                    .scrollIndicators(.hidden)
                    .defaultScrollAnchor(identifier == "year" ? .trailing : .leading)
                }
                .frame(height: 146)
            }
        }
    }

    private func plot(slot: CGFloat) -> some View {
        let maximum = columns.map(\.count).max() ?? 1
        return ZStack {
            Chart {
                ForEach(0..<4, id: \.self) { index in
                    RuleMark(y: .value("Guide", Double(maximum) * Double(index) / 3))
                        .foregroundStyle(.white.opacity(0.09))
                }
                ForEach(Array(columns.enumerated()), id: \.element.id) { index, column in
                    let color = barColor(column)
                    BarMark(x: .value("Position", Double(index) + 0.5),
                            y: .value("Viewings", Double(column.count)),
                            width: .fixed(min(46, slot * 0.68)))
                        .foregroundStyle(LinearGradient(colors: [color, color.opacity(0.67)],
                                                       startPoint: .top, endPoint: .bottom))
                        .cornerRadius(5)
                        .annotation(position: .top, spacing: 3) {
                            if column.count > 0 {
                                Text(column.count, format: .number)
                                    .font(.caption2.weight(.semibold)).monospacedDigit()
                                    .lineLimit(1).minimumScaleFactor(0.6)
                                    .frame(width: slot)
                                    .foregroundStyle(.secondary)
                            }
                        }
                }
            }
            .chartXScale(domain: 0...Double(columns.count), range: .plotDimension(padding: 0))
            .chartYScale(domain: 0...Double(maximum))
            .chartXAxis(.hidden)
            .chartYAxis(.hidden)
            .frame(height: 100)
            .accessibilityHidden(true)

            // Each label and the full column above it are one accessible tap target.
            HStack(spacing: 0) {
                ForEach(columns) { column in
                    NavigationLink(value: column.selection) {
                        Text(column.label)
                            .font(.caption.weight(.medium)).monospacedDigit()
                            .foregroundStyle(column.selection == .rating(7) ? Color.blurple : .white.opacity(0.74))
                            .frame(width: slot, height: 146, alignment: .bottom)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(column.count == 0)
                    .accessibilityLabel(column.name)
                    .accessibilityValue(column.count == 1 ? "1 viewing" : "\(column.count) viewings")
                    .accessibilityIdentifier("stats-\(identifier)-bar-\(column.id)")
                }
            }
        }
        .frame(height: 146)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    private func barColor(_ column: Column) -> Color {
        if case .rating(let score) = column.selection, score != 7 {
            return Color(red: 0.53, green: 0.55, blue: 0.71)
        }
        return Color.blurple
    }
}
