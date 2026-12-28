import EventBridge
import SwiftUI
import Usage

struct IslandTokenSummary {
    let days: [TokenStatistics.Day]
    let rows: [TokenStatistics.Row]
    let models: [TokenStatistics.ModelTotal]
    let total: Int64?
    let estimate: Double?

    @MainActor init?(tokens: TokenStatistics, period: StatisticsSettingsPage.Period, now: Date) {
        guard tokens.isOn else { return nil }
        let count = period.rawValue
        days = tokens.recent(count, endingAt: now)
        rows = tokens.rows(count, endingAt: now)
        models = tokens.models(count, endingAt: now)
        total = days.allSatisfy { $0.totals.isEmpty } ? nil : days.reduce(0) { $0 + $1.total }
        estimate = tokens.estimate(for: total)
    }

    func hasData(_ agent: Agent) -> Bool { days.contains { $0.totals[agent] != nil } }
}

struct IslandTokens: View {
    let tokens: TokenStatistics
    @Bindable var state: NotchWindowState
    let height: CGFloat
    let active: Bool
    let openStatistics: () -> Void
    @State private var showAll = false
    @FocusState private var focusedModel: String?

    var body: some View {
        VStack(spacing: 0) {
            Divider()
            if tokens.isOn {
                HStack {
                    Picker("Period", selection: $state.tokenPeriod) {
                        ForEach(StatisticsSettingsPage.Period.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented).labelsHidden().fixedSize()
                    Spacer()
                    statisticsButton
                }
                .padding(.vertical, 7)
                if active {
                    TimelineView(.periodic(from: .now, by: 5)) { context in
                        report(at: context.date)
                    }
                } else {
                    report(at: .now)
                }
            } else {
                Spacer()
                Text("Token counting is off").font(BunletFont.title)
                Text("Turn on local counting in Statistics to see usage here.")
                    .foregroundStyle(IslandPalette.secondaryText).padding(.vertical, 6)
                statisticsButton
                Spacer()
            }
        }
        .font(BunletFont.label)
        .padding(.horizontal, 20)
        .frame(height: height)
    }

    @ViewBuilder private func report(at date: Date) -> some View {
        if let summary = IslandTokenSummary(tokens: tokens, period: state.tokenPeriod, now: date) {
            ScrollView {
                details(summary, now: date)
            }
            .scrollBounceBehavior(.basedOnSize)
            .id(state.tokenPeriod)
        }
    }

    private var statisticsButton: some View {
        Button("Open Statistics", action: openStatistics).controlSize(.small)
    }

    private func details(_ summary: IslandTokenSummary, now: Date) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 20) {
                metric("Tokens", summary.total.map(StatisticsSettingsPage.format) ?? "—")
                    .help(summary.total?.formatted() ?? "No data")
                if let estimate = summary.estimate {
                    metric("Est. cost · USD", estimate < 0.01 ? "<$0.01" : estimate.formatted(.currency(code: "USD")))
                }
                Spacer(minLength: 0)
                metric("Last 3 min", tokens.rateText(at: now) + " tok/s")
            }
            if !tokens.snapshot.unreadable.isEmpty {
                let names = TokenStatistics.agents.filter(tokens.snapshot.unreadable.contains).map(\.displayName)
                Text("Incomplete counts for " + names.joined(separator: " and ") + ". See Statistics for details.")
                    .foregroundStyle(IslandPalette.attention)
            }
            if summary.days.count > 1 { DailyTokenBars(days: summary.days) }
            if summary.total == nil {
                Text("No counts for this period.").foregroundStyle(IslandPalette.secondaryText)
            }
            agentTable(summary)
            if summary.rows.contains(where: { $0.total != $0.fresh + $0.cached }) {
                Text("Total includes older counts without a New or Cached breakdown.")
                    .font(BunletFont.caption).foregroundStyle(IslandPalette.mutedText)
            }
            if !summary.models.isEmpty {
                Divider()
                modelList(summary.models)
            }
        }
        .monospacedDigit()
        .padding(.vertical, 6).padding(.bottom, 10)
    }

    private func metric(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(BunletFont.caption).foregroundStyle(IslandPalette.mutedText)
            Text(value).font(.system(size: 18, weight: .medium)).lineLimit(1).minimumScaleFactor(0.7).help(value)
        }
    }

    private func agentTable(_ summary: IslandTokenSummary) -> some View {
        Grid(alignment: .trailing, horizontalSpacing: 20, verticalSpacing: 6) {
            GridRow {
                HStack {
                    Text("Agent")
                    Spacer(minLength: 0)
                }
                Text("New")
                Text("Cached")
                Text("Total")
            }
            .foregroundStyle(IslandPalette.mutedText)
            ForEach(summary.rows) { row in
                GridRow {
                    Text(row.agent.displayName).gridColumnAlignment(.leading)
                    let known = summary.hasData(row.agent)
                    count(known ? row.fresh : nil)
                    count(known ? row.cached : nil)
                    count(known ? row.total : nil).fontWeight(.medium)
                }
            }
        }
    }

    private func count(_ number: Int64?) -> some View {
        Text(number.map(StatisticsSettingsPage.format) ?? "—").help(number?.formatted() ?? "No data")
    }

    private func modelList(_ models: [TokenStatistics.ModelTotal]) -> some View {
        LazyVStack(alignment: .leading, spacing: 6) {
            Text("Models").foregroundStyle(IslandPalette.mutedText)
            ForEach(models.prefix(showAll ? models.count : 4), id: \.model) { item in
                HStack {
                    Text(item.model).lineLimit(focusedModel == item.model ? nil : 1)
                        .truncationMode(.middle).help(item.model)
                        .focusable().focused($focusedModel, equals: item.model)
                    Spacer()
                    Text(item.total.formatted()).fixedSize()
                }
            }
            if models.count > 4 {
                Button(showAll ? "Show fewer" : "Show all \(models.count) models") { showAll.toggle() }
                    .controlSize(.small)
            }
        }
    }
}

private struct DailyTokenBars: View {
    let days: [TokenStatistics.Day]
    @FocusState private var focused: String?
    @State private var hovered: String?
    @State private var selected: String?

    var body: some View {
        let peak = CGFloat(max(1, days.map(\.total).max() ?? 1))
        let current = hovered ?? focused ?? selected
        VStack(spacing: 4) {
            HStack(spacing: 0) {
                ForEach(days) { day in
                    Button { selected = day.day } label: {
                        ZStack(alignment: .bottom) {
                            Color.clear
                            if !day.totals.isEmpty {
                                Rectangle().fill(day.day == current ? IslandPalette.attention : IslandPalette.secondaryText)
                                    .frame(height: max(1, 42 * CGFloat(day.total) / peak))
                                    .padding(.horizontal, 2)
                            }
                        }
                        .frame(maxWidth: .infinity).frame(height: 42).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(label(day))
                    .focused($focused, equals: day.day)
                    .onHover { inside in
                        if inside { hovered = day.day } else if hovered == day.day { hovered = nil }
                    }
                }
            }
            .overlay(alignment: .bottom) { Divider() }
            HStack {
                if let day = days.first(where: { $0.day == current }) {
                    Text(label(day))
                } else {
                    Text(days.first?.day ?? "")
                    Spacer()
                    Text("Daily tokens")
                    Spacer()
                    Text("Today")
                }
            }
            .font(BunletFont.caption).foregroundStyle(IslandPalette.secondaryText)
        }
    }

    private func label(_ day: TokenStatistics.Day) -> String {
        day.day + " · " + (day.totals.isEmpty ? "No data" : day.total.formatted() + " tokens")
    }
}
