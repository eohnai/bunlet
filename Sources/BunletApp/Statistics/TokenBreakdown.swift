import SwiftUI

struct TokenBreakdown: View {
    @Bindable var tokens: TokenStatistics
    let days: Int
    let now: Date
    let isActive: Bool
    @State private var showAll = false
    @State private var hovered: TokenStatistics.Day?

    var body: some View {
        let history = tokens.recent(days, endingAt: now)
        let models = tokens.models(days, endingAt: now)
        let total = history.reduce(Int64(0)) { $0 + $1.total }
        VStack(alignment: .leading, spacing: 12) {
            activity(history: history, models: models, total: total)
            if !tokens.snapshot.days.isEmpty {
                Divider()
                TokenHeatmap(tokens: tokens, now: now)
            }
            pricing
        }
    }

    private func activity(history: [TokenStatistics.Day], models: [TokenStatistics.ModelTotal], total: Int64) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                metric("Tokens", total > 0 ? StatisticsSettingsPage.format(total) : "—")
                    .help(total.formatted())
                if isActive && tokens.isOn {
                    TimelineView(.periodic(from: .now, by: 5)) { context in
                        metric("Output tok/s", tokens.rateText(at: context.date))
                    }
                    .help("Output reported over the last three minutes, averaged per second")
                }
                if total > 0, let cost = tokens.estimate(for: total) {
                    metric("Est. cost", cost < 0.01 ? "<$0.01" : cost.formatted(.currency(code: "USD")))
                }
            }
            if total == 0 {
                Text("No tokens counted in this period.").foregroundStyle(.secondary)
            } else {
                if days > 1 { chart(history) }
                Divider()
                HStack {
                    Text("Model")
                    Spacer()
                    Text("Tokens")
                }
                .font(.caption).foregroundStyle(.secondary)
                ForEach(models.prefix(showAll ? models.count : 4), id: \.model) { item in
                    HStack {
                        Text(item.model).lineLimit(1).truncationMode(.middle).help(item.model)
                        Spacer()
                        Text(item.total.formatted()).monospacedDigit().fixedSize()
                    }
                }
                if models.count > 4 {
                    Button(showAll ? "Show fewer" : "Show all \(models.count) models") { showAll.toggle() }
                        .buttonStyle(.link)
                }
            }
        }
        .onChange(of: history) { hovered = nil }
    }

    private var pricing: some View {
        DisclosureGroup("Cost estimate") {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("USD per million tokens")
                    Spacer()
                    TextField("Optional", text: $tokens.price).frame(width: 110)
                        .accessibilityLabel("USD per million tokens")
                }
                Text(!tokens.price.isEmpty && tokens.pricePerMillion == nil
                     ? "Enter a positive number without a currency symbol."
                     : "One average price applies to all models and cached tokens. Actual charges may differ.")
                    .font(.caption).foregroundStyle(.secondary)
            }.padding(.top, 8)
        }
    }

    private func metric(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.system(size: 21, weight: .medium)).monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.65).help(value)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func chart(_ history: [TokenStatistics.Day]) -> some View {
        let peak = Double(max(history.map(\.total).max() ?? 0, 1))
        return VStack(spacing: 6) {
            if tokens.pricePerMillion != nil {
                HStack {
                    Text("Daily estimated cost")
                    Spacer()
                    if let cost = tokens.estimate(for: Int64(peak)) {
                        Text("Peak " + (cost < 0.01 ? "<$0.01" : cost.formatted(.currency(code: "USD"))))
                            .monospacedDigit()
                    }
                }
                .font(.caption).foregroundStyle(.secondary)
            }
            HStack(alignment: .bottom, spacing: history.count > 7 ? 3 : 8) {
                ForEach(history, id: \.day) { day in
                    let value = Double(day.total)
                    RoundedRectangle(cornerRadius: 3)
                        .fill(value == 0 ? SettingsStyle.divider : Color.accentColor)
                        .opacity(hovered == nil || hovered == day ? 1 : 0.45)
                        .frame(height: value > 0 ? max(2, 66 * value / peak) : 1)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                        .contentShape(Rectangle())
                        .onHover { inside in
                            if inside { hovered = day } else if hovered == day { hovered = nil }
                        }
                        .accessibilityLabel(tokens.dayDescription(day))
                }
            }
            .frame(height: 66)
            HStack {
                if let first = history.first { Text(first.day.suffix(5)) }
                Spacer()
                if let hovered { Text(tokens.dayDescription(hovered)).monospacedDigit() }
                Spacer()
                Text("Today")
            }
            .font(.caption).foregroundStyle(.secondary)
        }
    }
}
