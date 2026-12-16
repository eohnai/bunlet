import AgentSetup
import EventBridge
import Foundation
import Testing
@testable import NotchPet

struct ConnectionStatusTests {
    @Test(arguments: [false, true], [false, true])
    func warningRespectsQuietTime(inactive: Bool, focused: Bool) {
        #expect(ConnectionWarningState.canPresent(inactive: inactive, focused: focused) == !(inactive || focused))
    }

    @Test(arguments: Agent.allCases)
    func monitorStatesStayIndependentOfAge(_ agent: Agent) {
        var evidence = IntegrationHealthEvidence(agent: agent, receiver: .listening)
        func status(_ health: IntegrationHealthEvidence, enabled: Bool = true,
                    owned: OwnedProviderHooks = .owned, failure: ProviderSetupFailure? = nil) -> ConnectionStatus {
            let snapshot = IntegrationHealth.evaluate(health)
            return .resolve(enabled: enabled, checking: false, ownership: owned, failure: failure,
                            trust: snapshot.trust, receiver: snapshot.receiver, delivered: snapshot.lastDelivery != nil)
        }
        #expect(status(evidence) == .awaiting)
        evidence.lastDelivery = .init(wallMs: 1, monotonicNs: 1)
        #expect(status(evidence) == .connected)
        #expect(status(evidence, owned: .conflict) == .attention)
        #expect(status(evidence, owned: .notOwned) == .attention)
        #expect(status(evidence, failure: .hooksDisabled) == .attention)
        #expect(status(evidence, failure: .managedHooksOnly) == .attention)
        #expect(status(evidence, failure: .helperUnavailable) == .unavailable)
        #expect(status(evidence, failure: .executableNotFound) == .notInstalled)
        #expect(status(evidence, enabled: false, failure: .executableNotFound) == .disabled)
        evidence.receiver = .failed(.receiverUnavailable)
        #expect(status(evidence) == .unavailable)
        #expect(status(evidence, enabled: false) == .disabled)
    }

    @MainActor
    @Test func missingAgentIsNeutralAndSetupNamesTheIntegration() {
        #expect(ConnectionStatus.notInstalled.rawValue == "Not installed")
        #expect(!ConnectionStatus.notInstalled.blocked)
        #expect(ConnectionStatus.notInstalled.color == ConnectionStatus.disabled.color)
        #expect(ProviderSetupController.installedMessage(for: .codex) == "Bunlet’s hooks are installed.")
        #expect(ProviderSetupController.installedMessage(for: .opencode) == "Bunlet’s plugin is installed.")
        var warning = ConnectionWarningState(armed: true)
        let show = warning.update(.notInstalled)
        #expect(!show)
        #expect(!warning.armed)
    }

    @Test func codexTrustOverridesOldDelivery() {
        func status(_ trust: HookTrust) -> ConnectionStatus {
            .resolve(enabled: true, checking: false, ownership: .owned, failure: nil,
                     trust: trust, receiver: .listening, delivered: true)
        }
        #expect(status(.reviewRequired) == .approval)
        #expect(status(.trusted) == .connected)
        #expect(status(.incomplete) == .attention)
        #expect(status(.disabled) == .attention)
    }

    @Test func warnsOnceAndOnlyAfterWorking() {
        var warning = ConnectionWarningState(armed: false)
        func observe(_ status: ConnectionStatus) -> Bool { warning.update(status) }
        #expect(!observe(.unavailable))
        #expect(!observe(.awaiting))
        #expect(!observe(.connected))
        #expect(!observe(.checking))
        #expect(observe(.approval))
        #expect(!observe(.checking))
        #expect(!observe(.approval))
        #expect(!observe(.attention))
        #expect(!observe(.connected))
        #expect(observe(.unavailable))
        #expect(!observe(.connected))
        #expect(!observe(.disabled))
        #expect(!observe(.attention))
    }

    @Test(arguments: Agent.allCases)
    func detectsAtomicReplacementAndCodexReview(_ agent: Agent) throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: root) }
        let context = ProviderSetupContext(configurationDirectory: root, ownershipDirectory: root,
                                           helperURL: root.appendingPathComponent("helper"), executableURL: nil, agent: agent)
        let url = root.appendingPathComponent(agent.hookConfigurationName)
        try Data().write(to: url)
        let before = ConnectionFiles(context)
        try Data().write(to: url, options: .atomic)
        let after = ConnectionFiles(context)
        #expect(before != after)
        try Data().write(to: root.appendingPathComponent("config.toml"))
        #expect((after != ConnectionFiles(context)) == (agent == .codex))
    }

    @MainActor
    @Test func watcherRetriesBusyChecksAndStopsOnPause() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: root) }
        let context = ProviderSetupContext(configurationDirectory: root, ownershipDirectory: root,
                                           helperURL: root.appendingPathComponent("helper"), executableURL: nil)
        let watch = ConnectionWatch()
        var attempts = 0
        let file = root.appendingPathComponent("config.toml")
        var ticks = 0
        let worker = watch.start(context: context, wait: {
            try await MainActor.run {
                ticks += 1
                switch ticks {
                case 1: try Data().write(to: file, options: .atomic)
                case 2: break // Retry the same change.
                default:
                    watch.stop()
                    try Data().write(to: file, options: .atomic)
                }
            }
        }) {
            attempts += 1
            return attempts > 1
        }
        await worker.value
        #expect(attempts == 2)
    }
}
