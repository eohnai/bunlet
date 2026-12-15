import SwiftUI

struct TokenHeatmap: View {
    let tokens: TokenStatistics
    let now: Date
    @State private var selected: String?

    var body: some View {
        let days = tokens.recent(84, endingAt: now)
        let peak = days.map(\.total).max() ?? 0
        let day = days.first { $0.day == selected } ?? days.last
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Last 12 weeks").fontWeight(.medium)
                Spacer()
                if let day {
                    Text(tokens.dayDescription(day)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.8)
                }
            }
            HStack(spacing: 4) {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(0..<7) { offset in
                        let date = Calendar.current.date(byAdding: .day, value: offset - 6, to: now) ?? now
                        Text(date, format: .dateTime.weekday(.abbreviated)).frame(height: 14)
                    }
                }.padding(.trailing, 3)
                ForEach(0..<12) { week in
                    VStack(spacing: 4) {
                        ForEach(days.dropFirst(week * 7).prefix(7)) { day in
                            let intensity = day.total > 0 ? 0.2 + 0.8 * sqrt(Double(day.total) / Double(peak)) : 0
                            RoundedRectangle(cornerRadius: 3)
                                .fill(day.total == 0 ? SettingsStyle.divider : Color.accentColor.opacity(intensity))
                                .frame(height: 14)
                                .overlay {
                                    if selected == day.day { RoundedRectangle(cornerRadius: 3).strokeBorder(.primary) }
                                }
                                .onHover { inside in
                                    if inside { selected = day.day } else if selected == day.day { selected = nil }
                                }
                                .accessibilityLabel(tokens.dayDescription(day))
                        }
                    }
                }
            }
            Text("Stronger color means more tokens. Gray means no data.")
                .fixedSize(horizontal: false, vertical: true)
        }
        .font(.caption)
        .foregroundStyle(.secondary)
    }
}
