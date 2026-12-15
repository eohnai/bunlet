import Foundation
import Usage

extension TokenStatistics {
    struct ModelTotal {
        let model: String
        let total: Int64
    }

    func models(_ days: Int, endingAt date: Date) -> [ModelTotal] {
        let selected = Set(recent(days, endingAt: date).map(\.day))
        var counts: [String: Int64] = [:]
        for day in snapshot.days where selected.contains(day.day) {
            let models = day.models ?? [:]
            counts.merge(models, uniquingKeysWith: +)
            let remaining = day.total - models.values.reduce(0, +)
            if remaining > 0 { counts["Unattributed", default: 0] += remaining }
        }
        return counts.map { ModelTotal(model: $0.key, total: $0.value) }.sorted {
            $0.total == $1.total ? $0.model < $1.model : $0.total > $1.total
        }
    }

    func rateText(at date: Date) -> String {
        guard isOn, let tps = snapshot.outputRate(at: date) else { return "—" }
        if tps > 0 && tps < 0.01 { return "<0.01" }
        return tps.formatted(.number.precision(.fractionLength(0...2)))
    }

    var pricePerMillion: Double? {
        let text = price.trimmingCharacters(in: .whitespaces)
        let decimal = Locale.current.decimalSeparator ?? "."
        let normalized = text.replacingOccurrences(of: decimal, with: ".")
        guard normalized.utf8.count <= 24, normalized.allSatisfy({ $0.isNumber || $0 == "." }),
              let value = Double(normalized),
              value.isFinite, value > 0 else { return nil }
        return value
    }

    func estimate(for tokens: Int64?) -> Double? {
        guard let tokens, let pricePerMillion else { return nil }
        return Double(tokens) / 1_000_000 * pricePerMillion
    }

    func dayDescription(_ day: Day) -> String {
        guard day.total > 0 else { return "\(day.day) · No data" }
        let count = "\(day.day) · \(day.total.formatted()) tokens"
        guard let estimate = estimate(for: day.total) else { return count }
        let cost = estimate < 0.01 ? "<$0.01" : estimate.formatted(.currency(code: "USD"))
        return "\(count) · Est. \(cost)"
    }
}
