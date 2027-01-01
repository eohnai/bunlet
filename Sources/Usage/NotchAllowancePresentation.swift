import EventBridge
import Foundation

private extension UsageWindow {
    var allowancePercentLeft: Int {
        Int((100 - usedPercent).rounded(.down))
    }
}

public enum AllowanceColor: Equatable, Sendable {
    case green, yellow, red, gray
}

public struct NotchAllowanceEntry: Equatable, Sendable {
    public let provider: Agent
    public let source: UsageSnapshot?
    public let window: UsageWindow?
    /// The window's reset time has passed since the reading (decision 0036). Nothing has been used in the new window
    /// as far as Bunlet knows, so it reads 100% left with no countdown until the next reading.
    public var isReset = false

    public var windowLabel: String {
        window?.durationMinutes == 10_080 ? "7d" : "5h"
    }

    public var percentLeft: Int? {
        guard let window else { return nil }
        return isReset ? 100 : window.allowancePercentLeft
    }

    /// The bar fills to match the displayed number, percent used or percent left.
    public func barFraction(showsUsed: Bool) -> Double? {
        usedFraction.map { showsUsed ? $0 : 1 - $0 }
    }

    /// Where the bar would end at a steady pace. Above it is good for percent left and bad for percent used.
    public func markerFraction(showsUsed: Bool, at nowMs: Int64) -> Double? {
        elapsedFraction(at: nowMs).map { showsUsed ? $0 : 1 - $0 }
    }

    public var usedFraction: Double? {
        window.map { isReset ? 0 : $0.usedPercent / 100 }
    }

    /// The marker represents a steady pace from the start of the limit window.
    public func elapsedFraction(at nowMs: Int64) -> Double? {
        guard !isReset, let reset = window?.resetsAtMs, reset > nowMs,
              let minutes = window?.durationMinutes, minutes > 0 else { return nil }
        let duration = Double(minutes) * 60_000
        let remaining = Double(UInt64(bitPattern: reset) &- UInt64(bitPattern: nowMs))
        guard remaining <= duration else { return nil }
        return (duration - remaining) / duration
    }

    /// Gray only when there is no number to show. An old reading keeps its level color.
    public var color: AllowanceColor {
        guard let percentLeft else { return .gray }
        if percentLeft > 50 { return .green }
        return percentLeft >= 20 ? .yellow : .red
    }

    public var accountUnverified: Bool {
        guard let source else { return false }
        return source.observation.accountID == nil
    }
}

public enum NotchAllowancePresentation {
    /// Fictional readings for the activity bar preview. These never enter the usage store.
    public static func previewEntries(nowMs: Int64) -> [NotchAllowanceEntry] {
        [Agent.claude, .codex, .antigravity].map { provider in
            let remaining: Int64 = provider == .claude ? 185 : 113
            let id = provider == .antigravity ? "gemini-5h" : "five_hour"
            let window = UsageWindow(id: id, usedPercent: provider == .claude ? 24 : 62,
                                     durationMinutes: 300, resetsAtMs: nowMs + remaining * 60_000)
            let reading = UsageObservation(provider: provider.rawValue, sourceID: "preview", accountID: nil,
                                           receivedAtMs: nowMs, measuredAtMs: nowMs, windows: [window], failure: nil)
            return NotchAllowanceEntry(provider: provider, source: UsageSnapshot(observation: reading), window: window)
        }
    }

    public static func countdownText(for window: UsageWindow?, at nowMs: Int64) -> String {
        guard let reset = window?.resetsAtMs else { return "—" }
        guard reset > nowMs else { return "0m" }
        // The positive difference between signed endpoints can exceed Int64.max.
        let remainingMs = UInt64(bitPattern: reset) &- UInt64(bitPattern: nowMs)
        let minutes = remainingMs / 60_000
        if minutes < 60 { return "\(minutes)m" }
        let hours = minutes / 60
        if hours < 24 { return "\(hours)h\(minutes % 60)m" }
        return "\(hours / 24)d\(hours % 24)h"
    }

    /// One line per reported window for the hover popup (decision 0018). Missing data never reads as zero left.
    public static func detailLines(for entry: NotchAllowanceEntry, at nowMs: Int64) -> [String] {
        guard let source = entry.source else { return ["Usage limits unavailable"] }
        let windows = source.observation.windows.sorted {
            ($0.durationMinutes ?? .max, $0.id) < ($1.durationMinutes ?? .max, $1.id)
        }
        var lines = windows.map { window in
            guard let resetMs = window.resetsAtMs else {
                return "\(label(for: window)) \(window.allowancePercentLeft)% left, reset time unknown"
            }
            if resetMs <= nowMs, entry.provider != .codex {
                return "\(label(for: window)) reset since the last reading"
            }
            if resetMs <= nowMs { return "\(label(for: window)) 100% left, reset since the last reading" }
            return "\(label(for: window)) \(window.allowancePercentLeft)% left, resets in \(countdownText(for: window, at: nowMs))"
        }
        if lines.isEmpty { lines.append("No limit windows reported") }
        if let window = entry.window, let forecast = forecast(window, source: source, nowMs: nowMs) {
            lines.append(forecast)
        }
        lines.append(ageText(receivedAtMs: source.observation.receivedAtMs, at: nowMs))
        if let failure = source.failure { lines.append("Last read failed: \(failureText(failure))") }
        return lines
    }

    private static func forecast(_ window: UsageWindow, source: UsageSnapshot, nowMs: Int64) -> String? {
        let reading = source.observation
        let sample = reading.measuredAtMs ?? reading.receivedAtMs
        let minute = 60_000.0
        let age = Double(nowMs) - Double(sample)
        guard source.failure == nil, reading.failure == nil, sample <= reading.receivedAtMs,
              reading.receivedAtMs <= nowMs, age >= 0, age <= 15 * minute,
              let reset = window.resetsAtMs, reset > nowMs, let duration = window.durationMinutes,
              duration == 300 || duration == 10_080, window.usedPercent > 0, window.usedPercent < 100 else { return nil }
        let elapsed = Double(duration) * minute - (Double(reset) - Double(sample))
        guard elapsed >= 15 * minute else { return nil }

        let perHour = window.usedPercent * 60 * minute / elapsed
        let rate = perHour < 0.1 ? "<0.1" : perHour.formatted(.number.precision(.fractionLength(0...1)))
        let pace = "\(label(for: window)) avg. \(rate)%/h"
        let remaining = elapsed * (100 - window.usedPercent) / window.usedPercent - age
        guard remaining > 0 else { return nil }
        if remaining >= Double(reset) - Double(nowMs) { return "\(pace) · Likely lasts to reset" }
        let minutes = Int(remaining / minute)
        let time = minutes < 1 ? "<1m" : minutes < 60 ? "\(minutes)m" : "\(minutes / 60)h \(minutes % 60)m"
        return "\(pace) · May run out in \(time)"
    }

    /// When Bunlet received the reading. A receipt time in the future reads as just now.
    public static func ageText(receivedAtMs: Int64, at nowMs: Int64) -> String {
        let minutes = nowMs > receivedAtMs ? (nowMs - receivedAtMs) / 60_000 : 0
        if minutes < 1 { return "Updated just now" }
        if minutes < 60 { return "Updated \(minutes) min ago" }
        let hours = minutes / 60
        return hours < 24 ? "Updated \(hours) h ago" : "Updated \(hours / 24) d ago"
    }

    static func failureText(_ failure: UsageFailure) -> String {
        switch failure {
        case .awaitingSource: "no limits reported"
        case .accountChanged: "account changed"
        case .signedOut: "signed out"
        case .unsupportedAccount: "account type has no limits"
        case .sourceUnavailable: "source unavailable"
        case .malformed: "unreadable reply"
        case .timedOut: "timed out"
        case .notInstalled: "command-line program not found"
        case .outdated: "agent needs an update"
        }
    }

    /// What Settings says about Claude's limits, with the step that fixes a problem only the user can fix.
    public static func claudeStatus(_ snapshot: UsageSnapshot?, at nowMs: Int64) -> String {
        guard let snapshot else { return "Not read yet." }
        let age = ageText(receivedAtMs: snapshot.observation.receivedAtMs, at: nowMs)
        switch snapshot.failure {
        case nil: return "\(age)."
        case .notInstalled:
            return "Install Claude Code for the terminal and sign in. The Claude app's own copy can't report limits."
        case .signedOut:
            return "Run claude in a terminal and sign in with a plan that has usage limits."
        case .outdated: return "Update Claude Code, then check again."
        case let failure?:
            let last = snapshot.observation.windows.isEmpty ? "" : " \(age)."
            return "The last read failed: \(failureText(failure)).\(last)"
        }
    }

    public static func label(for window: UsageWindow) -> String {
        let duration = durationLabel(for: window)
        guard let group = AntigravityUsageProvider.groupLabel(for: window) else { return duration }
        return "\(group) \(duration)"
    }

    private static func durationLabel(for window: UsageWindow) -> String {
        switch window.durationMinutes {
        case 300: return "5h"
        case 10_080: return "7d"
        case let minutes? where minutes % 1_440 == 0: return "\(minutes / 1_440)d"
        case let minutes? where minutes % 60 == 0: return "\(minutes / 60)h"
        case let minutes?: return "\(minutes)m"
        case nil: return window.id
        }
    }

    /// One entry per provider. The newest source with windows wins, so a new session that has not reported limits yet
    /// does not hide an earlier reading. A source without windows is chosen only when no source has any.
    public static func entries(activeProviders: Set<Agent>, snapshots: [UsageSnapshot],
                               nowMs: Int64) -> [NotchAllowanceEntry] {
        activeProviders.sorted { $0.rawValue < $1.rawValue }.map { provider in
            let source = snapshots.filter { $0.observation.provider == provider.rawValue }.sorted { left, right in
                let leftHasWindows = !left.observation.windows.isEmpty
                if leftHasWindows != !right.observation.windows.isEmpty { return leftHasWindows }
                if left.observation.receivedAtMs != right.observation.receivedAtMs {
                    return left.observation.receivedAtMs > right.observation.receivedAtMs
                }
                return left.observation.sourceID.utf8.lexicographicallyPrecedes(right.observation.sourceID.utf8)
            }.first
            var windows = source?.observation.windows ?? []
            // Only Codex assumes a full balance after reset (decisions 0036 and 0041).
            if provider != .codex { windows.removeAll { $0.resetsAtMs.map { $0 <= nowMs } ?? false } }
            let window = selectedWindow(windows, provider: provider)
            return NotchAllowanceEntry(provider: provider, source: source, window: window,
                                       isReset: window?.resetsAtMs.map { $0 <= nowMs } ?? false)
        }
    }

    private static func selectedWindow(_ windows: [UsageWindow], provider: Agent) -> UsageWindow? {
        let fiveHour = windows.filter { $0.durationMinutes == 300 }
        let matches = fiveHour.isEmpty ? windows.filter { $0.durationMinutes == 10_080 } : fiveHour
        if provider == .antigravity {
            // Each model group has its own budget. Surface whichever is closest to exhaustion.
            return matches.max { ($0.usedPercent, $0.id) < ($1.usedPercent, $1.id) }
        }
        if provider == .codex {
            let codex = matches.filter { $0.id.hasPrefix("codex/") }
            if !codex.isEmpty { return codex.count == 1 ? codex.first : nil }
        }
        // Ambiguous buckets cannot establish one provider-wide allowance.
        return matches.count == 1 ? matches.first : nil
    }
}
