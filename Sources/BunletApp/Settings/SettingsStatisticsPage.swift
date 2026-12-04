import EventBridge
import SwiftUI

/// Token totals per agent, and the switch that lets Bunlet read them from local session files (decision 0040).
struct StatisticsSettingsPage: View {
    private enum Period: Int, CaseIterable {
        case today = 1, week = 7, month = 30

        var title: String {
            switch self {
            case .today: "Today"
            case .week: "7 days"
            case .month: "30 days"
            }
        }
    }

    let tokens: TokenStatistics?
    @State private var period = Period.today
    @State private var confirmReset = false

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            if let tokens {
                VStack(alignment: .leading, spacing: 8) {
                    SettingsGroup {
                        SettingsToggleRow(title: "Count tokens from local sessions",
                                          subtitle: "Reads only the token counts in the session files Claude Code and Codex keep on this Mac.",
                                          last: true, isOn: Binding(get: { tokens.isOn }, set: { tokens.setOn($0) }))
                    }
                    SettingsFootnote("Bunlet keeps daily totals. It never keeps or sends your messages. Turning this off stops all reading and leaves the totals here until you reset them.")
                }
                if tokens.isOn, !tokens.snapshot.unreadable.isEmpty { unreadable(tokens.snapshot.unreadable) }
                if tokens.isOn || !tokens.snapshot.days.isEmpty { totals(tokens) }
            } else {
                SettingsFootnote("Statistics are not available.")
            }
        }
    }

    private func unreadable(_ agents: Set<Agent>) -> some View {
        let names = TokenStatistics.agents.filter(agents.contains).map(\.displayName).joined(separator: " and ")
        return SettingsGroup {
            SettingsRow(title: "Some tokens are not being counted",
                        subtitle: "\(names) saved token counts in a form Bunlet does not know. Totals are too low until an update.",
                        last: true) {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange).accessibilityHidden(true)
            }
        }
    }

    @ViewBuilder private func totals(_ tokens: TokenStatistics) -> some View {
        let now = Date()
        let rows = tokens.rows(period.rawValue, endingAt: now)
        SettingsGroup(title: "Tokens") {
            SettingsBlock {
                Picker("Period", selection: $period) {
                    ForEach(Period.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
            }
            SettingsBlock(last: true) { table(rows) }
        }
        SettingsGroup(title: "Last 14 days") {
            SettingsBlock(last: true) { chart(tokens.recent(14, endingAt: now)) }
        }
        SettingsFootnote("New is input, cache writes and output. Cached is context an agent read again from its cache, which is usually most of the total. Counting starts on the day you turn it on. Cursor and compressed Codex files are not counted. Totals stay on this Mac for 90 days.")
        Button("Reset statistics…") { confirmReset = true }
            .alert("Reset token statistics?", isPresented: $confirmReset) {
                Button("Cancel", role: .cancel) {}
                Button("Reset", role: .destructive) { tokens.reset() }
            } message: {
                Text("This clears the daily totals. It does not change anything in Claude Code or Codex.")
            }
    }

    private func table(_ rows: [TokenStatistics.Row]) -> some View {
        Grid(alignment: .trailing, horizontalSpacing: 28, verticalSpacing: 12) {
            GridRow {
                Color.clear.frame(height: 1).gridCellUnsizedAxes(.vertical)
                ForEach(["New", "Cached", "Total"], id: \.self) { Text($0) }
            }
            .font(.system(size: 11))
            .foregroundStyle(SettingsStyle.subtitle)
            ForEach(rows) { row in
                GridRow {
                    HStack(spacing: 8) {
                        Circle().fill(Self.color(row.agent)).frame(width: 8, height: 8).accessibilityHidden(true)
                        Text(row.agent.displayName).font(.system(size: 13)).foregroundStyle(SettingsStyle.text)
                        Spacer(minLength: 0)
                    }
                    value(row.fresh)
                    value(row.cached)
                    value(row.total, color: SettingsStyle.text)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(row.total == 0 ? "\(row.agent.displayName), no tokens counted" :
                    "\(row.agent.displayName), \(Self.format(row.fresh)) new, \(Self.format(row.cached)) cached, \(Self.format(row.total)) total")
            }
        }
    }

    /// Missing coverage shows a dash, never zero.
    private func value(_ tokens: Int64, color: Color = SettingsStyle.subtitle) -> some View {
        Text(tokens > 0 ? Self.format(tokens) : "—")
            .font(.system(size: 13)).monospacedDigit().foregroundStyle(color)
            .frame(minWidth: 56, alignment: .trailing)
    }

    private func chart(_ days: [TokenStatistics.Day]) -> some View {
        let peak = max(1, days.map(\.total).max() ?? 1)
        return HStack(alignment: .bottom, spacing: 6) {
            ForEach(days) { day in
                VStack(spacing: 4) {
                    bar(day, peak: peak)
                    Text(String(day.day.suffix(2))).font(.system(size: 10)).foregroundStyle(SettingsStyle.subtitle)
                }
                .frame(maxWidth: .infinity)
                .help(description(day))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(description(day))
            }
        }
        .frame(height: 120, alignment: .bottom)
    }

    @ViewBuilder private func bar(_ day: TokenStatistics.Day, peak: Int64) -> some View {
        if day.total == 0 {
            RoundedRectangle(cornerRadius: 1).fill(SettingsStyle.divider).frame(height: 2)
        } else {
            VStack(spacing: 1) {
                ForEach(TokenStatistics.agents.filter { day.totals[$0, default: 0] > 0 }, id: \.self) { agent in
                    Self.color(agent).frame(height: max(2, 96 * CGFloat(Double(day.totals[agent, default: 0]) / Double(peak))))
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 3))
        }
    }

    private func description(_ day: TokenStatistics.Day) -> String {
        let parts = TokenStatistics.agents.compactMap { agent in
            day.totals[agent].flatMap { $0 > 0 ? "\(agent.displayName) \(Self.format($0))" : nil }
        }
        return "\(day.day): " + (parts.isEmpty ? "no tokens counted" : parts.joined(separator: ", "))
    }

    private static func color(_ agent: Agent) -> Color {
        agent == .claude ? IslandPalette.claude : IslandPalette.codex
    }

    /// 950, 12.3K, 4.5M, 1.2B.
    static func format(_ tokens: Int64) -> String {
        let value = Double(tokens)
        switch tokens {
        case ..<1_000: return "\(tokens)"
        case ..<1_000_000: return String(format: "%.1fK", value / 1_000)
        case ..<1_000_000_000: return String(format: "%.1fM", value / 1_000_000)
        default: return String(format: "%.1fB", value / 1_000_000_000)
        }
    }
}
