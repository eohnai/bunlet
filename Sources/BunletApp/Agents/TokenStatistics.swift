import Combine
import EventBridge
import Foundation
import AgentSetup
import Observation
import Usage

/// Token totals from local transcripts, and the switch that allows reading them (decision 0040). Off by default.
@MainActor
@Observable
final class TokenStatistics {
    struct Day: Equatable, Identifiable {
        var id: String { day }
        let day: String
        let totals: [Agent: Int64]
        var total: Int64 { totals.values.reduce(0, +) }
    }

    struct Row: Equatable, Identifiable {
        var id: Agent { agent }
        let agent: Agent
        let fresh: Int64
        let cached: Int64
        let total: Int64
    }

    static let agents: [Agent] = [.claude, .codex]
    static let switchKey = "statistics.countLocalTokens"
    private static let earlierKey = "statistics.tokens.v1"

    private typealias ReadInterval = TranscriptTokenCounter.ReadInterval
    @ObservationIgnored private var interval = ReadInterval()

    private enum Command {
        case on(Date, ReadInterval), off, reset, save, expire
        case changed(Agent, TranscriptWatcher.Change, ReadInterval)
    }

    var price: String { didSet { defaults.set(price, forKey: "statistics.pricePerMillion") } }
    private(set) var isOn: Bool
    private(set) var snapshot: TokenSnapshot
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let storeURL: URL
    @ObservationIgnored private let folders: [Agent: URL]
    @ObservationIgnored private let calendar: Calendar
    @ObservationIgnored private let readDelay: TimeInterval
    @ObservationIgnored private let saveDelay: Duration
    @ObservationIgnored private var watchers: [TranscriptWatcher] = []
    @ObservationIgnored private var commands: AsyncStream<Command>.Continuation?
    @ObservationIgnored private var saveTask: Task<Void, Never>?
    @ObservationIgnored private var dayChanges: AnyCancellable?

    init(defaults: UserDefaults, storeURL: URL = TokenStatistics.standardStore,
         folders: [Agent: URL] = TokenStatistics.standardFolders, calendar: Calendar = .current,
         readDelay: TimeInterval = 3, saveDelay: Duration = .seconds(60), snapshot: TokenSnapshot = TokenSnapshot()) {
        self.defaults = defaults
        price = defaults.string(forKey: "statistics.pricePerMillion") ?? ""
        self.snapshot = snapshot
        self.storeURL = storeURL
        self.folders = folders
        self.calendar = calendar
        self.readDelay = readDelay
        self.saveDelay = saveDelay
        isOn = defaults.bool(forKey: Self.switchKey)
    }

    nonisolated static var standardStore: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/NotchPet/Statistics/tokens-v1.json")
    }

    nonisolated static var standardFolders: [Agent: URL] {
        var folders: [Agent: URL] = [:]
        for (agent, name) in [(Agent.claude, "projects"), (.codex, "sessions")] {
            let override = agent.configurationOverrideVariable.flatMap { getenv($0) }.map { String(cString: $0) }
            folders[agent] = AgentPathLocator.configurationDirectory(
                agent: agent, override: override, homeDirectory: FileManager.default.homeDirectoryForCurrentUser)?
                .appendingPathComponent(name, isDirectory: true)
        }
        return folders
    }

    /// Loads the saved totals. Transcripts are opened only if the switch is on.
    func start() {
        guard commands == nil else { return }
        let (stream, continuation) = AsyncStream<Command>.makeStream()
        commands = continuation
        let storeURL = storeURL, calendar = calendar
        // One loop runs every command in order, so switching off always comes after reads that began earlier.
        Task { [weak self] in
            let counter = await Task.detached(priority: .utility) {
                TranscriptTokenCounter(storeURL: storeURL, calendar: calendar)
            }.value
            await self?.keepEarlierTotals(in: counter)
            for await command in stream { await self?.run(command, counter) }
            await counter.save()
        }
        // macOS posts this on a background thread, and the closure belongs to the main actor.
        dayChanges = NotificationCenter.default.publisher(for: .NSCalendarDayChanged)
            .receive(on: DispatchQueue.main).sink { _ in continuation.yield(.expire) }
        continuation.yield(.expire)
        continuation.yield(isOn ? .on(.now, interval) : .off)
        if isOn { watch() }
    }

    /// Anything not saved yet is read again at the next launch.
    func stop() {
        interval.cancel()
        interval = ReadInterval()
        watchers = []
        dayChanges = nil
        saveTask?.cancel()
        saveTask = nil
        commands?.finish()
        commands = nil
    }

    func setOn(_ on: Bool) {
        guard on != isOn else { return }
        interval.cancel()
        interval = ReadInterval()
        let command: Command = on ? .on(.now, interval) : .off
        isOn = on
        defaults.set(on, forKey: Self.switchKey)
        commands?.yield(command)
        if on, commands != nil { watch() } else { watchers = [] }
    }

    func reset() { commands?.yield(.reset) }

    private func watch() {
        let commands = commands, interval = interval
        watchers = folders.compactMap { agent, folder in
            TranscriptWatcher(folder: folder, delay: readDelay) { commands?.yield(.changed(agent, $0, interval)) }
        }
    }

    private func run(_ command: Command, _ counter: TranscriptTokenCounter) async {
        let nowMs = Int64(Date().timeIntervalSince1970 * 1000)
        switch command {
        case .expire:
            await counter.expireHistory(nowMs: nowMs)
        case .on(let enabledAt, let interval):
            await counter.start(nowMs: Int64(enabledAt.timeIntervalSince1970 * 1000))
            for (agent, folder) in folders {
                await counter.catchUp(agent: agent, root: folder, nowMs: nowMs, interval: interval)
            }
            scheduleSave()
        case .off:
            if await counter.isStarted { await counter.stop() }
        case .reset:
            await counter.reset()
        case .save:
            await counter.save()
        case .changed(let agent, let change, let interval):
            guard let folder = folders[agent] else { return }
            switch change {
            case .files(let files): await counter.read(files, agent: agent, root: folder, nowMs: nowMs, interval: interval)
            case .rescan: await counter.catchUp(agent: agent, root: folder, nowMs: nowMs, interval: interval)
            }
            scheduleSave()
        }
        let updated = await counter.snapshot
        if updated != snapshot { snapshot = updated }
    }

    private func scheduleSave() {
        guard saveTask == nil else { return }
        saveTask = Task { [weak self, saveDelay] in
            do { try await Task.sleep(for: saveDelay) } catch { return }
            self?.saveTask = nil
            self?.commands?.yield(.save)
        }
    }

    /// Totals from the status line were kept in preferences before decision 0040. They move into the saved file once.
    private func keepEarlierTotals(in counter: TranscriptTokenCounter) async {
        struct Earlier: Decodable {
            struct Day: Decodable {
                let day: String
                let input: Int64
                let output: Int64
            }
            let days: [Day]
        }
        guard let data = defaults.data(forKey: Self.earlierKey) else { return }
        if data.count <= 262_144, let earlier = try? JSONDecoder().decode(Earlier.self, from: data) {
            let limit: Int64 = 1_000_000_000_000
            let days = earlier.days.filter { (0...limit).contains($0.input) && (0...limit).contains($0.output) }
            await counter.addEarlier(Dictionary(days.map { ($0.day, $0.input + $0.output) }, uniquingKeysWith: +))
        }
        defaults.removeObject(forKey: Self.earlierKey)
    }

    // MARK: Totals

    /// Every agent's tokens on one day, including cached context.
    func total(on date: Date) -> Int64 {
        recent(1, endingAt: date).first?.total ?? 0
    }

    /// The last `count` days ending at `date`, oldest first, with empty days filled in.
    func recent(_ count: Int, endingAt date: Date) -> [Day] {
        names(count, endingAt: date).map { name in
            Day(day: name, totals: Dictionary(uniqueKeysWithValues: snapshot.days.filter { $0.day == name }
                .map { ($0.agent, $0.total) }))
        }
    }

    /// One row per agent for the last `count` days.
    func rows(_ count: Int, endingAt date: Date) -> [Row] {
        let names = Set(names(count, endingAt: date))
        return Self.agents.map { agent in
            let days = snapshot.days.filter { $0.agent == agent && names.contains($0.day) }
            return Row(agent: agent, fresh: days.reduce(0) { $0 + $1.usage.fresh },
                       cached: days.reduce(0) { $0 + $1.usage.cacheRead }, total: days.reduce(0) { $0 + $1.total })
        }
    }

    private func names(_ count: Int, endingAt date: Date) -> [String] {
        (0..<max(0, count)).reversed().compactMap { offset in
            calendar.date(byAdding: .day, value: -offset, to: date).map {
                TranscriptTokenCounter.dayString($0, calendar: calendar)
            }
        }
    }
}
