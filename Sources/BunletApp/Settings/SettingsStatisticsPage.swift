import EventBridge
import SessionState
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
    let defaults: UserDefaults
    let isActive: Bool
    let monitor: MacMetricsMonitor
    var sessions: () -> [SessionSnapshot] = { [] }
    @AppStorage("overview.developer") private var developer = false
    @State private var period = Period.week
    @State private var confirmReset = false

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            if let tokens {
                VStack(alignment: .leading, spacing: 8) {
                    SettingsGroup(title: "Token usage") {
                        SettingsToggleRow(title: "Count tokens from local sessions",
                                          subtitle: "Reads token counts and model names from local Claude Code and Codex sessions.",
                                          last: true, isOn: Binding(get: { tokens.isOn }, set: { tokens.setOn($0) }))
                    }
                    SettingsFootnote("Bunlet keeps daily totals on this Mac for 90 days. Turning this off stops reading and keeps your totals until you reset them.")
                }
                if tokens.isOn, !tokens.snapshot.unreadable.isEmpty { unreadable(tokens.snapshot.unreadable) }
                if tokens.isOn || !tokens.snapshot.days.isEmpty { totals(tokens) }
            } else {
                SettingsFootnote("Token statistics are not available.")
            }
            MacMetricsSettings(defaults: defaults, isActive: isActive, monitor: monitor)
            SettingsGroup(title: "Developer") {
                SettingsToggleRow(title: "Show builds and reviews", isOn: $developer)
                if developer && isActive {
                    SettingsBlock { DeveloperStatusView(sessions: sessions()) }
                }
                SettingsBlock(last: true) { ProviderHealthView() }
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
        SettingsGroup(title: "Activity") {
            SettingsBlock {
                Picker("Period", selection: $period) {
                    ForEach(Period.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
            }
            SettingsBlock {
                TokenBreakdown(tokens: tokens, days: period.rawValue, now: now, isActive: isActive)
            }
            SettingsBlock(last: true) { table(rows) }
        }
        SettingsFootnote("New includes input, cache writes and output. Cached counts reused context. Counting starts today when you first turn it on. Compressed Codex files are skipped.")
        Button("Reset Bunlet totals…") { confirmReset = true }
            .alert("Reset Bunlet totals?", isPresented: $confirmReset) {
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
