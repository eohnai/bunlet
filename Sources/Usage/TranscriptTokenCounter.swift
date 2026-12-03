import EventBridge
import Foundation

/// One agent's tokens on one local calendar day, `yyyy-MM-dd`.
public struct TokenDay: Codable, Equatable, Sendable {
    public let day: String
    public let agent: Agent
    public internal(set) var usage: TokenUsage
}

public struct TokenSnapshot: Equatable, Sendable {
    /// Ascending by day, then agent.
    public let days: [TokenDay]
    /// Agents whose newest counts could not be read, so a missing total must not look like zero.
    public let unreadable: Set<Agent>
}

/// Adds up tokens from local transcripts (decision 0040). Saves daily totals, read positions and hashed response IDs.
/// It opens no file until `start` is called, and nothing it saves holds text, a path, a project or a session name.
public actor TranscriptTokenCounter {
    private struct Counted: Codable {
        var usage: TokenUsage
        let timestampMs: Int64
    }

    private struct Stored: Codable {
        var version = 1
        var startMs: Int64?
        var days: [TokenDay] = []
        var responses: [String: Counted] = [:]
        var files: [String: TranscriptPosition] = [:]
        var unreadable: Set<Agent> = []
    }

    static let retentionMs = Int64(TokenLedger.retentionDays) * 86_400_000
    static let responseLimit = 50_000
    static let fileLimit = 4_096
    private static let storeLimit = 16 * 1024 * 1024

    private let storeURL: URL
    private let calendar: Calendar
    private var stored: Stored

    public init(storeURL: URL, calendar: Calendar = .current) {
        self.storeURL = storeURL
        self.calendar = calendar
        stored = Self.load(storeURL) ?? Stored()
    }

    public var snapshot: TokenSnapshot {
        TokenSnapshot(days: stored.days, unreadable: stored.unreadable)
    }

    public var isStarted: Bool { stored.startMs != nil }

    /// Counts from the start of today. If today already has counts, the IDs that kept them from counting twice were
    /// deleted by `stop`, so counting continues from this moment instead.
    public func start(nowMs: Int64) {
        guard stored.startMs == nil else { return }
        let now = Date(timeIntervalSince1970: Double(nowMs) / 1000)
        let today = TokenLedger.dayString(now, calendar: calendar)
        let midnight = Int64(calendar.startOfDay(for: now).timeIntervalSince1970 * 1000)
        stored.startMs = stored.days.contains { $0.day == today } ? nowMs : midnight
        save()
    }

    /// Forgets read positions and response IDs. Daily totals stay until `reset`.
    public func stop() {
        stored.startMs = nil
        stored.responses = [:]
        stored.files = [:]
        stored.unreadable = []
        save()
    }

    /// Clears the totals. Response IDs stay, so responses counted before the reset are not added again.
    public func reset() {
        stored.days = []
        save()
    }

    /// Reads every transcript under `root` that changed since counting started, such as after Bunlet was closed.
    @discardableResult
    public func catchUp(agent: Agent, root: URL, nowMs: Int64) -> TokenSnapshot {
        guard let startMs = stored.startMs else { return snapshot }
        return read(TranscriptFile.find(in: root, modifiedSinceMs: startMs), agent: agent, root: root, nowMs: nowMs)
    }

    /// Reads what was added to these transcripts since the last time.
    @discardableResult
    public func read(_ files: [URL], agent: Agent, root: URL, nowMs: Int64) -> TokenSnapshot {
        guard let startMs = stored.startMs else { return snapshot }
        var changed = false
        for file in files {
            let key = TranscriptParser.hash("\(agent.rawValue):\(file.path)")
            let saved = stored.files[key]
            guard let position = TranscriptFile.read(file, root: root, agent: agent, from: saved, onLine: { line in
                switch line {
                case .ignored: break
                case .unreadable: stored.unreadable.insert(agent)
                case .response(let response):
                    stored.unreadable.remove(agent)
                    add(response, agent: agent, startMs: startMs, nowMs: nowMs)
                }
            }), position != saved else { continue }
            stored.files[key] = position
            changed = true
        }
        if changed {
            prune(nowMs: nowMs)
            save()
        }
        return snapshot
    }

    /// Agents can write one response more than once with growing counts, so only the growth over what was counted is added.
    private func add(_ response: TokenResponse, agent: Agent, startMs: Int64, nowMs: Int64) {
        guard response.timestampMs >= startMs, response.timestampMs <= nowMs + 86_400_000 else { return }
        let previous = stored.responses[response.id]
        let highest = response.usage.merging(previous?.usage ?? TokenUsage(), max)
        let growth = highest.merging(previous?.usage ?? TokenUsage(), -)
        guard growth.total > 0 else { return }
        let timestampMs = previous?.timestampMs ?? response.timestampMs
        stored.responses[response.id] = Counted(usage: highest, timestampMs: timestampMs)
        let day = TokenLedger.dayString(Date(timeIntervalSince1970: Double(timestampMs) / 1000), calendar: calendar)
        if let index = stored.days.firstIndex(where: { $0.day == day && $0.agent == agent }) {
            stored.days[index].usage = stored.days[index].usage.merging(growth) { min(TokenTotals.limit, $0 + $1) }
        } else {
            stored.days.append(TokenDay(day: day, agent: agent, usage: growth))
            stored.days.sort { ($0.day, $0.agent.rawValue) < ($1.day, $1.agent.rawValue) }
        }
    }

    private func prune(nowMs: Int64) {
        let oldest = nowMs - Self.retentionMs
        stored.responses = stored.responses.filter { $0.value.timestampMs >= oldest }
        if stored.responses.count > Self.responseLimit {
            let kept = stored.responses.sorted { $0.value.timestampMs > $1.value.timestampMs }.prefix(Self.responseLimit)
            stored.responses = Dictionary(uniqueKeysWithValues: kept.map { ($0.key, $0.value) })
        }
        stored.files = stored.files.filter { $0.value.modifiedMs >= oldest }
        if stored.files.count > Self.fileLimit {
            let kept = stored.files.sorted { $0.value.modifiedMs > $1.value.modifiedMs }.prefix(Self.fileLimit)
            stored.files = Dictionary(uniqueKeysWithValues: kept.map { ($0.key, $0.value) })
        }
        let first = TokenLedger.dayString(Date(timeIntervalSince1970: Double(oldest) / 1000), calendar: calendar)
        stored.days.removeAll { $0.day <= first }
    }

    // MARK: Storage

    private static func load(_ url: URL) -> Stored? {
        guard let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size <= storeLimit,
              let data = try? Data(contentsOf: url), let stored = try? JSONDecoder().decode(Stored.self, from: data),
              stored.version == 1, stored.days.allSatisfy({ $0.usage.isValid }),
              stored.responses.values.allSatisfy({ $0.usage.isValid }) else { return nil }
        return stored
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(stored) else { return }
        let folder = storeURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true,
                                                 attributes: [.posixPermissions: 0o700])
        guard (try? data.write(to: storeURL, options: .atomic)) != nil else { return }
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: storeURL.path)
    }
}
