import EventBridge
import Foundation
import AgentSetup
import Observation

/// View-owned action state, separate from configuration, delivery and live session truth.
@MainActor
@Observable
final class ProviderSetupController {
    let agent: Agent
    var providerName: String { agent.displayName }
    private(set) var operation: ProviderSetupAction?
    private(set) var inspection: ProviderSetupInspection?
    private(set) var deliveryCutoff: UInt64 = 0
    private(set) var statusLineInspection: ProviderSetupInspection?
    private(set) var actionInspection: ProviderSetupInspection?
    private(set) var confirmation: ProviderSetupAction?
    private(set) var message = "Check a provider to inspect setup. Connecting is optional."
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var generation = UUID()
    @ObservationIgnored private var automaticSetupEnabled = false
    @ObservationIgnored private var automaticOperation = false
    @ObservationIgnored private let watch = ConnectionWatch()
    @ObservationIgnored private var desktopDiscovery: Task<Void, Never>?
    @ObservationIgnored private let desktopCheckInterval: Duration
    @ObservationIgnored let contextOverride: ((Bool, ProviderSetupScope) throws -> ProviderSetupContext)?
    @ObservationIgnored private let service: ProviderSetupService
    @ObservationIgnored private let onConnected: () -> Void
    @ObservationIgnored private let onPaused: () -> Void
    @ObservationIgnored private let onActionsConsent: (Bool) -> Void
    /// Whether the user has ever chosen local responses for this agent. Without a choice, Claude Code gets them.
    @ObservationIgnored private let hasActionsChoice: () -> Bool
    @ObservationIgnored private let onInspection: (IntegrationHealthEvidence) -> Void

    init(agent: Agent = .codex, service: ProviderSetupService = ProviderSetupService(),
         onConnected: @escaping () -> Void, onPaused: @escaping () -> Void = {},
         onActionsConsent: @escaping (Bool) -> Void = { _ in },
         hasActionsChoice: @escaping () -> Bool = { true },
         onInspection: @escaping (IntegrationHealthEvidence) -> Void,
         desktopCheckInterval: Duration = .seconds(3),
         contextOverride: ((Bool, ProviderSetupScope) throws -> ProviderSetupContext)? = nil) {
        self.agent = agent
        self.onPaused = onPaused
        self.onActionsConsent = onActionsConsent
        self.hasActionsChoice = hasActionsChoice
        self.service = service
        self.onConnected = onConnected
        self.onInspection = onInspection
        self.desktopCheckInterval = desktopCheckInterval
        self.contextOverride = contextOverride
        message = "Check \(providerName) to inspect setup. Connecting is optional."
    }

    func setAutomaticSetupEnabled(_ enabled: Bool) {
        guard automaticSetupEnabled != enabled else { return }
        automaticSetupEnabled = enabled
        if enabled {
            connectAutomatically()
        } else {
            deliveryCutoff = DispatchTime.now().uptimeNanoseconds
            watch.stop()
            stopDesktopDiscovery()
            if automaticOperation { cancel() }
        }
    }

    /// Settings → Check. For Claude it also looks for a leftover status-line wrapper.
    func check() {
        start(.check) { [weak self] in self?.start(.checkStatusLine) }
    }

    private func connectAutomatically() {
        if let context = try? context(needsExecutable: true) {
            watch.start(context: context) { [weak self] in
                guard let self, !Task.isCancelled, self.automaticSetupEnabled, self.task == nil else { return false }
                self.start(.check, automatically: true)
                return true
            }
        }
        start(.check, automatically: true) { [weak self] in
            guard let self, let inspection = self.inspection else { return }
            if inspection.installationUnavailable == .executableNotFound,
               self.agent.desktopBundleIdentifier != nil {
                self.waitForDesktopRuntime()
                return
            }
            guard inspection.installationUnavailable == nil,
                  Self.canConnectAutomatically(inspection.ownership) else { return }
            // Only a new setup gets approvals by default. An existing one never changes on its own.
            let isNewSetup: Bool = if case .notOwned = inspection.ownership { true } else { false }
            // Connecting an owned setup repairs drift and leaves matching entries alone.
            self.start(.connect, automatically: true) { [weak self] in
                guard let self else { return }
                self.start(.checkStatusLine, automatically: true) { [weak self] in
                    guard let self, isNewSetup, self.respondsByDefault else { return }
                    self.start(.connectActions, automatically: true)
                }
            }
        }
    }

    private func waitForDesktopRuntime() {
        guard automaticSetupEnabled, desktopDiscovery == nil else { return }
        desktopDiscovery = Task { [weak self, desktopCheckInterval] in
            while !Task.isCancelled {
                do { try await Task.sleep(for: desktopCheckInterval) } catch { return }
                guard let self, !Task.isCancelled else { return }
                // Avoid running version and policy probes while the desktop runtime is still missing.
                guard self.task == nil,
                      (try? self.context(needsExecutable: true).executableURL) != nil else { continue }
                self.desktopDiscovery = nil
                self.connectAutomatically()
                return
            }
        }
    }

    private func stopDesktopDiscovery() {
        desktopDiscovery?.cancel()
        desktopDiscovery = nil
    }

    /// Claude Code answers approvals in Bunlet by default, because Claude still shows its own prompt while Bunlet
    /// waits. Codex stops asking in its terminal when Bunlet answers, so Codex stays opt-in.
    var respondsByDefault: Bool { agent == .claude && !hasActionsChoice() }

    static func canConnectAutomatically(_ ownership: OwnedProviderHooks) -> Bool {
        switch ownership {
        case .notOwned, .owned: true
        case .conflict, .recoveryRequired, .replacedOutside: false
        }
    }

    func start(_ action: ProviderSetupAction, automatically: Bool = false, then followUp: (@MainActor () -> Void)? = nil) {
        guard task == nil, !automatically || automaticSetupEnabled, action.scope.applies(to: agent) else { return }
        let current = UUID()
        generation = current
        operation = action
        automaticOperation = automatically
        let removing = action.removes
        // Removing the hooks is a choice to stop, so the next launch must not add them back.
        if action == .disconnect || action == .remove { onPaused() }
        if action == .removeActions || action == .disconnect { onActionsConsent(false) }
        let actionsName = agent == .codex ? "approval hook" : "interactive hooks"
        let targetName = action.scope == .claudeQuota ? "status-line wrapper" : (action.scope == .claudeActions ? actionsName : "lifecycle hooks")
        // Looking for an old wrapper must not replace the lifecycle result that Settings shows.
        if action != .checkStatusLine { message = action.isCheck ? "Checking \(providerName) \(targetName)…" : "Updating owned \(providerName) \(targetName)…" }
        task = Task { @MainActor [weak self] in
            guard let self else { return }
            // A manual Connect of Claude Code also adds approvals unless the user chose otherwise before.
            var addResponses = false
            defer {
                if self.generation == current {
                    self.operation = nil
                    self.task = nil
                    self.automaticOperation = false
                    if !Task.isCancelled {
                        followUp?()
                        if addResponses { self.start(.connectActions) }
                    }
                }
            }
            var disconnectedScopes: [String] = []
            do {
                let context = try self.context(needsExecutable: !removing && action != .checkStatusLine, scope: action.scope)
                ServiceStartLedger.record(.configurationProbe)
                if action.isCheck {
                    let result = await self.service.check(context)
                    try Task.checkCancellation()
                    guard self.generation == current else { return }
                    self.record(result, scope: action.scope)
                    if action.scope == .lifecycle { self.onInspection(result.health) }
                    if action != .checkStatusLine { self.message = Self.summary(result) }
                } else {
                    if action.scope == .lifecycle { self.inspection = nil }
                    else if action.scope == .claudeQuota { self.statusLineInspection = nil }
                    else { self.actionInspection = nil }
                    if action == .disconnect, ProviderSetupScope.claudeActions.applies(to: self.agent) {
                        self.actionInspection = nil
                        let actionContext = try self.context(needsExecutable: false, scope: .claudeActions)
                        let removedActions = try await self.service.executeAndInspect(.remove, context: actionContext)
                        disconnectedScopes.append(self.agent == .codex ? "island approvals" : "local responses")
                        try Task.checkCancellation()
                        self.actionInspection = removedActions.inspection
                        try Task.checkCancellation()
                    }
                    if action == .disconnect, self.agent == .claude {
                        self.statusLineInspection = nil
                        let quotaContext = try self.context(needsExecutable: false, scope: .claudeQuota)
                        let removedQuota = try await self.service.executeAndInspect(.remove, context: quotaContext)
                        disconnectedScopes.append("old status-line wrapper")
                        try Task.checkCancellation()
                        self.statusLineInspection = removedQuota.inspection
                        try Task.checkCancellation()
                    }
                    let result = try await self.service.executeAndInspect(removing ? .remove : .connect, context: context) { [weak self] stage in
                        await self?.showProgress(stage, generation: current)
                    }
                    try Task.checkCancellation()
                    guard self.generation == current else { return }
                    if action == .connectActions { self.onActionsConsent(true) }
                    if action.scope == .lifecycle, !removing {
                        self.stopDesktopDiscovery()
                        if !automatically { self.onConnected() }
                        if action == .connect, !automatically, self.respondsByDefault { addResponses = true }
                    }
                    if action.scope == .lifecycle, !removing {
                        self.message = Self.summary(result.inspection)
                    } else {
                        switch result.change {
                        case .installed:
                            self.message = "Owned \(targetName) installed. Complete \(self.providerName)’s normal hook/workspace review. Runtime support and provider delivery remain unverified."
                        case .removed:
                            self.message = action == .removeStatusLine
                                ? "Bunlet's status-line wrapper removed. A status line that another app wrote was left as it is."
                                : "Owned \(targetName) removed."
                        case .unchanged:
                            self.message = !removing ? "Owned \(targetName) unchanged. Provider delivery is separate from installation."
                                : "No owned \(targetName) needed removal."
                        }
                    }
                    if action == .disconnect {
                        self.message = "Owned integration entries removed where present. This provider remains paused, and its sessions left the list."
                    }
                    self.record(result.inspection, scope: action.scope)
                    if action.scope == .lifecycle { self.onInspection(result.inspection.health) }
                }
            } catch is CancellationError {
                if self.generation == current {
                    self.message = "Stopped observing this operation. If saving had begun, use Check before retrying."
                    if !disconnectedScopes.isEmpty { self.message += " Removal completed for: " + disconnectedScopes.joined(separator: ", ") + ". This provider remains paused." }
                }
            } catch let failure as ProviderSetupFailure {
                if self.generation == current {
                    self.message = Self.explanation(failure, agent: self.agent)
                    if !disconnectedScopes.isEmpty { self.message += " Removal completed for: " + disconnectedScopes.joined(separator: ", ") + ". This provider remains paused. Use Check before retrying." }
                }
            } catch {
                if self.generation == current {
                    self.message = "Setup could not finish. Use Check before retrying; no automatic recovery over uncertain changes is attempted."
                    if !disconnectedScopes.isEmpty { self.message += " Removal completed for: " + disconnectedScopes.joined(separator: ", ") + ". This provider remains paused." }
                }
            }
        }
    }

    private func showProgress(_ stage: ProviderSetupStage, generation: UUID) {
        guard self.generation == generation else { return }
        switch stage {
        case .checking: message = "Checking \(providerName) version and hook policy…"
        case .saving: message = "Saving owned \(providerName) hooks…"
        case .verifying: message = "Verifying saved \(providerName) hooks…"
        }
    }

    func requestConfirmation(_ action: ProviderSetupAction) {
        guard operation == nil else { return }
        confirmation = action
    }

    func dismissConfirmation() { confirmation = nil }

    func cancel() {
        confirmation = nil
        guard task != nil else { return }
        task?.cancel()
        message = "Cancelling observation. An already-started save will finish or leave recovery evidence."
        // Keep the handle until the worker exits: a second click must not race a durable write.
    }

    private func record(_ result: ProviderSetupInspection, scope: ProviderSetupScope) {
        if scope == .lifecycle {
            if result.ownership != .owned || result.installationUnavailable != nil ||
                [.reviewRequired, .disabled, .incomplete].contains(result.health.trust) {
                deliveryCutoff = DispatchTime.now().uptimeNanoseconds
            }
            inspection = result
        }
        else if scope == .claudeQuota { statusLineInspection = result }
        else { actionInspection = result }
    }
}
