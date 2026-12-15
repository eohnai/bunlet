import AppKit
import Darwin
import EventBridge
import Foundation
import AgentSetup
import Observation
import SessionState
import Usage

/// Optional app-owned usage I/O; SwiftUI only observes the resulting store.
@MainActor
final class AgentUsageController: AppFeatureService {
    typealias Deliver = @MainActor @Sendable (UsageObservation) -> Void
    /// A live Codex read lasts through the refresh interval. Other reads deliver at most once.
    typealias Read = @MainActor (_ live: Bool, _ deliver: Deliver) async -> Void

    private let store: UsageStore
    private let sessions: SessionStore
    /// Agents whose limits Bunlet reads. Tests replace these so that no installed agent is started.
    private let reads: [Agent: Read]
    private var observation: ObservationLoop<Set<Agent>>?
    private var tasks: [Agent: Task<Void, Never>] = [:]
    private var enabledProviders = Set(Agent.allCases)
    private var active: Set<Agent> = []
    /// Avoid relaunching one-shot CLIs early when sessions come and go.
    private var nextRead: [Agent: ContinuousClock.Instant] = [:]

    init(store: UsageStore, sessions: SessionStore, reads: [Agent: Read]? = nil) {
        self.store = store
        self.sessions = sessions
        self.reads = reads ?? [.codex: Self.readCodex, .claude: Self.readClaude, .antigravity: Self.readAntigravity]
    }

    func start() {
        guard observation == nil else { return }
        observation = ObservationLoop({ [sessions] in
            NotchPresentation.activeProviders(sessions.sessions)
        }) { [weak self] active in
            self?.setActive(active)
        }
        // One read at start, so a badge shows before a session reports anything. A session that is already open and
        // quiet sends no event after Bunlet starts. Reading again needs an active session.
        for agent in reads.keys where enabledProviders.contains(agent) && !active.contains(agent) {
            read(agent, repeating: false)
        }
    }

    func stop() {
        observation?.cancel()
        observation = nil
        for agent in reads.keys { cancel(agent) }
        active = []
        nextRead.removeAll()
    }

    func setEnabledProviders(_ providers: Set<Agent>) {
        enabledProviders = providers
        if observation != nil { setActive(NotchPresentation.activeProviders(sessions.sessions)) }
        // The start read runs while an agent is not active, so turning the agent off must cancel it separately.
        for agent in reads.keys where !providers.contains(agent) { cancel(agent) }
    }

    /// Settings → Check. Reads at once, whatever the retry delay.
    func readClaudeNow() {
        guard observation != nil, enabledProviders.contains(.claude) else { return }
        nextRead[.claude] = nil
        read(.claude, repeating: active.contains(.claude))
    }

    private func setActive(_ providers: Set<Agent>) {
        let agents = providers.intersection(enabledProviders)
        let changed = active.symmetricDifference(agents)
        active = agents
        for agent in changed {
            if agents.contains(agent) { read(agent, repeating: true) } else { cancel(agent) }
        }
    }

    private func cancel(_ agent: Agent) {
        tasks[agent]?.cancel()
        store.setReading(false, for: agent)
    }

    /// Reads an agent's limits once, or repeatedly while it stays active. Only one read task per agent exists at a
    /// time, so reads never overlap: becoming active cancels the start read.
    private func read(_ agent: Agent, repeating: Bool) {
        guard let read = reads[agent] else { return }
        let previous = tasks[agent]
        cancel(agent)
        ServiceStartLedger.record(.agentRefresh)
        tasks[agent] = Task { @MainActor [weak self, store] in
            await previous?.value
            var failures = 0
            if let due = self?.nextRead[agent] {
                do { try await Task.sleep(until: due, clock: .continuous) } catch { return }
            }
            while !Task.isCancelled {
                ServiceStartLedger.record(.providerProcess)
                store.setReading(true, for: agent)
                let started = ContinuousClock.now
                var latest: UsageObservation?
                await read(repeating) { observation in
                    guard !Task.isCancelled else { return }
                    store.setReading(false, for: agent)
                    store.apply(observation)
                    if observation.failure == nil { failures = 0 }
                    latest = observation
                }
                guard !Task.isCancelled else { return }
                store.setReading(false, for: agent)
                guard let observation = latest else { return }
                if observation.failure != nil { failures += 1 }
                let delay = Self.delay(after: observation, agent: agent, failures: failures)
                if agent != .codex { self?.nextRead[agent] = failures == 0 ? .now + delay : nil }
                guard repeating else { return }
                let base = agent == .codex && failures == 0 ? started : ContinuousClock.now
                do { try await Task.sleep(until: base + delay, clock: .continuous) } catch { return }
            }
        }
    }

    /// `failures` counts the failed reads in a row, including this one.
    static func delay(after observation: UsageObservation, agent: Agent, failures: Int) -> Duration {
        if agent == .codex {
            return .seconds(failures == 0 ? 120 : [5, 15, 30, 60, 120][min(failures, 5) - 1])
        }
        if let failure = observation.failure {
            return .seconds(failure.needsUser ? 1_800 : [60, 300, 600, 1_200, 1_800][min(max(failures, 1), 5) - 1])
        }
        // Read soon after a limit resets, because the badge drops it then.
        let resets = observation.windows.compactMap(\.resetsAtMs).map { ($0 - observation.receivedAtMs) / 1_000 + 5 }
        return .seconds(min(300, max(60, resets.min() ?? 300)))
    }

    private static func readCodex(live: Bool, deliver: Deliver) async {
        guard let executable = executable(.codex, desktopApplication: NSWorkspace.shared.urlForApplication(withBundleIdentifier:))
        else { return }
        if live {
            await CodexUsageConnection.observe(executableURL: executable, sourceID: "codex-managed", deliver: deliver)
        } else {
            deliver(await CodexUsageConnection.read(executableURL: executable, sourceID: "codex-managed"))
        }
    }

    /// Only the command-line program: the copy inside the Claude app may have no sign-in of its own (decision 0041).
    private static func readClaude(live: Bool, deliver: Deliver) async {
        guard let executable = executable(.claude, desktopApplication: { _ in nil }) else {
            deliver(.failed(.claude, sourceID: ClaudeUsageConnection.sourceID, .notInstalled))
            return
        }
        deliver(await ClaudeUsageConnection.read(executableURL: executable))
    }

    private static func readAntigravity(live: Bool, deliver: Deliver) async {
        guard let executable = executable(.antigravity, desktopApplication: { _ in nil }) else {
            deliver(.failed(.antigravity, sourceID: AntigravityUsageProvider.sourceID, .notInstalled))
            return
        }
        deliver(await AntigravityUsageProvider.read(executableURL: executable))
    }

    private static func executable(_ agent: Agent, desktopApplication: (String) -> URL?) -> URL? {
        let path = getenv("PATH").map { String(cString: $0) }
        guard case .found(let url) = AgentPathLocator.executable(
            agent: agent, policy: .usage, searchPath: path,
            homeDirectory: FileManager.default.homeDirectoryForCurrentUser,
            desktopApplication: desktopApplication) else { return nil }
        return url
    }
}
