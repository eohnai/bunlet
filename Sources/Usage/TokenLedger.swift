import Foundation
import Observation

/// Daily token totals from observed Claude responses (decisions 0025 and 0039).
/// Each session's request counter identifies the latest response across status-line redraws.
@MainActor
@Observable
public final class TokenLedger {
    public struct Day: Codable, Equatable, Sendable, Identifiable {
        public var id: String { day }
        /// Local calendar day, `yyyy-MM-dd`.
        public let day: String
        public var input: Int64
        public var output: Int64
        public var total: Int64 { input + output }
    }

    private struct Seen: Codable, Equatable {
        // Missing for sessions tracked before request counters were stored.
        let requestCount: Int64?
        let atMs: Int64
    }

    private struct Stored: Codable {
        let version: Int
        var days: [Day]
        var seen: [String: Seen]
    }

    public static let retentionDays = 90
    public static let sourceLimit = 256
    static let sourceRetentionMs = Int64(retentionDays) * 86_400_000
    /// Claude Code restarts its request counter when a session is resumed. A lower counter this long after the last
    /// counted response is a resumed session. Sooner, it is a late status-line run from before that response.
    static let restartGapMs: Int64 = 10_000
    static let key = "statistics.tokens.v1"

    /// Ascending by day.
    public private(set) var days: [Day] = []
    @ObservationIgnored private var seen: [String: Seen] = [:]
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let calendar: Calendar

    public init(defaults: UserDefaults, calendar: Calendar = .current) {
        self.defaults = defaults
        self.calendar = calendar
        if let data = defaults.data(forKey: Self.key), data.count <= 262_144,
           let stored = try? JSONDecoder().decode(Stored.self, from: data),
           (1...2).contains(stored.version) {
            days = stored.days.filter {
                (0...TokenTotals.limit).contains($0.input) && (0...TokenTotals.limit).contains($0.output)
            }.sorted { $0.day < $1.day }
            seen = stored.seen
        }
    }

    /// Counts one observed response per new request counter, including after a resumed session restarts it.
    public func record(_ observation: UsageObservation) {
        guard observation.provider == "claude", let totals = observation.tokens, totals.isValid,
              let requestCount = totals.requestCount, totals.input > 0 || totals.output > 0 else { return }

        let source = observation.sourceID
        let previous = seen[source]
        if let previous {
            guard observation.receivedAtMs >= previous.atMs else { return }
            if let lastRequest = previous.requestCount {
                guard requestCount != lastRequest else { return }
                guard requestCount > lastRequest || observation.receivedAtMs - previous.atMs >= Self.restartGapMs else { return }
            }
        }
        seen[source] = Seen(requestCount: requestCount, atMs: observation.receivedAtMs)

        // Seed a legacy session's first counter because its latest response may already be in the daily totals.
        if previous == nil || previous?.requestCount != nil {
            let date = Date(timeIntervalSince1970: Double(observation.receivedAtMs) / 1000)
            let day = Self.dayString(date, calendar: calendar)
            if let index = days.firstIndex(where: { $0.day == day }) {
                days[index].input = min(TokenTotals.limit, days[index].input + totals.input)
                days[index].output = min(TokenTotals.limit, days[index].output + totals.output)
            } else {
                days.append(Day(day: day, input: totals.input, output: totals.output))
                days.sort { $0.day < $1.day }
            }
        }
        prune(nowMs: observation.receivedAtMs)
        save()
    }

    public func total(on date: Date) -> Int64 {
        let day = Self.dayString(date, calendar: calendar)
        return days.first { $0.day == day }?.total ?? 0
    }

    /// The last `count` days ending at `date`, oldest first, with empty days filled in.
    public func recent(_ count: Int, endingAt date: Date) -> [Day] {
        (0..<max(0, count)).reversed().compactMap { offset in
            guard let day = calendar.date(byAdding: .day, value: -offset, to: date) else { return nil }
            let name = Self.dayString(day, calendar: calendar)
            return days.first { $0.day == name } ?? Day(day: name, input: 0, output: 0)
        }
    }

    public func reset() {
        days = []
        // Keep the request counters so redraws of previously counted responses stay excluded.
        save()
    }

    static func dayString(_ date: Date, calendar: Calendar) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    private func prune(nowMs: Int64) {
        seen = seen.filter { nowMs - $0.value.atMs < Self.sourceRetentionMs }
        if seen.count > Self.sourceLimit {
            let kept = seen.sorted { $0.value.atMs > $1.value.atMs }.prefix(Self.sourceLimit)
            seen = Dictionary(uniqueKeysWithValues: kept.map { ($0.key, $0.value) })
        }
        if let cutoff = calendar.date(byAdding: .day, value: -(Self.retentionDays - 1),
                                      to: Date(timeIntervalSince1970: Double(nowMs) / 1000)) {
            let first = Self.dayString(cutoff, calendar: calendar)
            days.removeAll { $0.day < first }
        }
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(Stored(version: 2, days: days, seen: seen)) else { return }
        defaults.set(data, forKey: Self.key)
    }
}
