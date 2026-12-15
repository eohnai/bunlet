import EventBridge
import Foundation
import os

/// Adds up tokens from local transcripts (decision 0040). Saves daily totals, read positions and hashed response IDs.
/// It opens no file until `start` is called, and nothing it saves holds text, a path, a project or a session name.
public actor TranscriptTokenCounter {
    /// Pause can arrive on the main actor while this actor is reading a file.
    public struct ReadInterval: Sendable {
        private let active = OSAllocatedUnfairLock(initialState: true)

        public init() {}

        public func cancel() { active.withLock { $0 = false } }

        fileprivate var isActive: Bool { active.withLock { $0 } }
    }

    private struct Counted: Codable {
        var usage: TokenUsage
        let timestampMs: Int64
    }

    private struct Stored: Codable {
        var version = 1
        var startMs: Int64?
        var paused: Bool?
        var days: [TokenDay] = []
        var responses: [String: Counted] = [:]
        var files: [String: TranscriptPosition] = [:]
        var unreadable: Set<Agent> = []
    }

    public static let retentionDays = 90
    static let retentionMs = Int64(retentionDays) * 86_400_000
    static let responseLimit = 50_000
    static let fileLimit = 4_096
    private static let storeLimit = 16 * 1024 * 1024

    private let storeURL: URL
    private let calendar: Calendar
    private var stored: Stored
    private var recentOutput: [Int64: Int64] = [:]
    private var needsSave = false

    public init(storeURL: URL, calendar: Calendar = .current) {
        self.storeURL = storeURL
        self.calendar = calendar
        stored = Self.load(storeURL) ?? Stored()
    }

    public var snapshot: TokenSnapshot {
        var value = TokenSnapshot(days: stored.days, unreadable: stored.unreadable)
        value.recentOutput = recentOutput
        return value
    }

    public var isStarted: Bool { stored.startMs != nil }

    /// Only the first opt-in includes earlier activity today. Older stores may have totals but no pause marker.
    public func start(nowMs: Int64) {
        guard stored.startMs == nil else { return }
        let now = Date(timeIntervalSince1970: Double(nowMs) / 1000)
        let today = Self.dayString(now, calendar: calendar)
        let midnight = Int64(calendar.startOfDay(for: now).timeIntervalSince1970 * 1000)
        let resuming = stored.paused == true || stored.days.contains { $0.day == today }
        stored.startMs = resuming ? nowMs : midnight
        stored.paused = nil
        write()
    }

    /// Forgets read positions and response IDs. Daily totals stay until `reset`.
    public func stop() {
        recentOutput = [:]
        stored.startMs = nil
        stored.paused = true
        stored.responses = [:]
        stored.files = [:]
        stored.unreadable = []
        write()
    }

    /// Clears the totals. Response IDs stay, so responses counted before the reset are not added again.
    public func reset() {
        recentOutput = [:]
        stored.days = []
        write()
    }

    /// Keeps the daily totals counted from the status line before decision 0040.
    public func addEarlier(_ totals: [String: Int64]) {
        for (day, total) in totals where total > 0 {
            update(day: day, agent: .claude) { $0.unsplit = min(TokenUsage.limit, $0.unsplit + total) }
        }
        write()
    }

    /// Saves counts read since the last save. Until then a restart reads the same lines again, with the same result.
    public func save() {
        if needsSave { write() }
    }

    /// Reads every transcript under `root` that changed since counting started, such as after Bunlet was closed.
    @discardableResult
    public func catchUp(agent: Agent, root: URL, nowMs: Int64,
                       interval: ReadInterval = ReadInterval()) -> TokenSnapshot {
        guard interval.isActive, let startMs = stored.startMs else { return snapshot }
        return read(TranscriptFile.find(in: root, modifiedSinceMs: startMs), agent: agent, root: root,
                    nowMs: nowMs, interval: interval)
    }

    /// Reads what was added to these transcripts since the last time. Call `save` later to keep the result.
    @discardableResult
    public func read(_ files: [URL], agent: Agent, root: URL, nowMs: Int64,
                       interval: ReadInterval = ReadInterval()) -> TokenSnapshot {
        guard interval.isActive, let startMs = stored.startMs else { return snapshot }
        recentOutput = recentOutput.filter { $0.key > nowMs / 1000 - 180 }
        var changed = false
        for file in files {
            guard interval.isActive else { break }
            let key = TranscriptParser.hash("\(agent.rawValue):\(TranscriptFile.realPath(file.path) ?? file.path)")
            let saved = stored.files[key]
            guard let position = TranscriptFile.read(file, root: root, agent: agent, from: saved, onLine: { line in
                guard interval.isActive else { return }
                switch line {
                case .ignored: break
                case .unreadable: stored.unreadable.insert(agent)
                case .response(let response):
                    stored.unreadable.remove(agent)
                    add(response, agent: agent, startMs: startMs, nowMs: nowMs)
                }
            }), interval.isActive, position != saved else { continue }
            stored.files[key] = position
            changed = true
        }
        if changed {
            prune(nowMs: nowMs)
            needsSave = true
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
        let day = Self.dayString(Date(timeIntervalSince1970: Double(timestampMs) / 1000), calendar: calendar)
        update(day: day, agent: agent) { entry in
            let before = entry.total
            entry.usage = entry.usage.merging(growth) { min(TokenUsage.limit, $0 + $1) }
            let added = entry.total - before
            if added > 0, let model = response.model, entry.models?[model] != nil || (entry.models?.count ?? 0) < 32 {
                if entry.models == nil { entry.models = [:] }
                entry.models?[model, default: 0] += added
            }
        }
        let second = response.timestampMs / 1000
        if second > nowMs / 1000 - 180, second <= nowMs / 1000 {
            recentOutput[second, default: 0] += growth.output
        }
    }

    private func update(day: String, agent: Agent, _ change: (inout TokenDay) -> Void) {
        if let index = stored.days.firstIndex(where: { $0.day == day && $0.agent == agent }) {
            change(&stored.days[index])
        } else {
            var entry = TokenDay(day: day, agent: agent, usage: TokenUsage())
            change(&entry)
            stored.days.append(entry)
            stored.days.sort { ($0.day, $0.agent.rawValue) < ($1.day, $1.agent.rawValue) }
        }
    }

    /// Calendar changes and launches can expire data without a single transcript edit.
    public func expireHistory(nowMs: Int64) {
        let count = stored.days.count + stored.responses.count + stored.files.count
        prune(nowMs: nowMs)
        if count != stored.days.count + stored.responses.count + stored.files.count { write() }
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
        let now = Date(timeIntervalSince1970: Double(nowMs) / 1000)
        if let first = calendar.date(byAdding: .day, value: 1 - Self.retentionDays, to: now) {
            let cutoff = Self.dayString(first, calendar: calendar)
            stored.days.removeAll { $0.day < cutoff }
        }
    }

    public static func dayString(_ date: Date, calendar: Calendar) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    // MARK: Storage

    private static func load(_ url: URL) -> Stored? {
        guard let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size <= storeLimit,
              let data = try? Data(contentsOf: url), var stored = try? JSONDecoder().decode(Stored.self, from: data),
              stored.version == 1, stored.days.allSatisfy({ $0.usage.isValid && (0...TokenUsage.limit).contains($0.unsplit) }),
              stored.responses.values.allSatisfy({ $0.usage.isValid }) else { return nil }
        var agentsByDay: [String: Set<Agent>] = [:]
        for index in stored.days.indices {
            let day = stored.days[index]
            guard agentsByDay[day.day, default: []].insert(day.agent).inserted else { return nil }
            guard let models = stored.days[index].models else { continue }
            if models.count > 32 || !models.allSatisfy({ TranscriptParser.modelName($0.key) != nil &&
                (0...stored.days[index].total).contains($0.value) }) || models.values.reduce(0, +) > stored.days[index].total {
                stored.days[index].models = nil
            }
        }
        return stored
    }

    private func write() {
        guard let data = try? JSONEncoder().encode(stored) else { return }
        let folder = storeURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true,
                                                 attributes: [.posixPermissions: 0o700])
        guard (try? data.write(to: storeURL, options: .atomic)) != nil else { return }
        needsSave = false
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: storeURL.path)
    }
}
