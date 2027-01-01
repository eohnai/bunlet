import HookReplies
import AppKit
import Darwin
import EventBridge
import AgentSetup
import Observation
import Pet
import SessionState
import Usage

/// Presentation and optional service lifetime belong to the app, not its views.
@MainActor
@Observable
final class PetAppController: NSObject, NSApplicationDelegate {
    var installed: Set<AppFeature> { features.installed }
    var monitoringEnabled: Bool { features.monitoringEnabled }
    var healthSnapshots: [IntegrationHealthSnapshot] { agents?.healthSnapshots ?? [] }
    private let environment = AppEnvironment.current
    private var defaults: UserDefaults { environment.defaults }
    #if DEBUG
    @ObservationIgnored private var verification: IslandVerification?
    #endif
    @ObservationIgnored private let connectionWarnings = ConnectionWarnings()
    private let sessions = SessionStore()
    private let usage = UsageStore()
    private let updater = BunletUpdater()
    private let actionStore = ActionStore()
    @ObservationIgnored private lazy var localActions: LocalActionController = LocalActionController(store: actionStore, sessions: sessions, endpoint: environment.endpoint, consented: providerMonitoring.actionAgents,
        questionAgents: providerMonitoring.questionAgents)
    private(set) var codexSetup: ProviderSetupController?
    private(set) var claudeSetup: ProviderSetupController?
    private(set) var cursorSetup: ProviderSetupController?
    private(set) var antigravitySetup: ProviderSetupController?
    private(set) var opencodeSetup: ProviderSetupController?
    @ObservationIgnored private(set) lazy var providerMonitoring: ProviderMonitoringModel = ProviderMonitoringModel(defaults: defaults) { [weak self] enabled in
        guard let self else { return }
        self.agents?.setEnabledProviders(enabled)
        self.localActions.setConsent(self.providerMonitoring.actionAgents, questionAgents: self.providerMonitoring.questionAgents)
        self.updateAutomaticSetup(enabled)
    }
    @ObservationIgnored private lazy var navigation = TerminalNavigation(defaults: defaults, sessions: sessions)
    /// Token totals from local transcripts, read only while the user's switch is on (decision 0040).
    @ObservationIgnored private lazy var tokens = TokenStatistics(defaults: defaults, storeURL: environment.tokenStore,
        folders: environment.tokenFolders)
    @ObservationIgnored private lazy var petLibrary = PetLibraryModel(defaults: defaults,
        root: environment.support?.appendingPathComponent("NotchPet/Pets", isDirectory: true)) { [weak self] presentation in
        self?.pet?.setArtwork(presentation)
    }
    @ObservationIgnored private var islandHiddenForPet = false
    /// The pet session panel, opened from the pet's speech bubble.
    @ObservationIgnored private lazy var petSessions = PetSessionPanelController(
        sessions: sessions, settings: preferences, features: features, actions: localActions, navigation: navigation,
        onOpenFeatures: { [weak self] in self?.showFeatures() }, anchor: { [weak self] in self?.pet?.frameOnScreen })
    @ObservationIgnored private lazy var petReactions = PetSessionAdapter(sessions: sessions, listed: { [weak self] all in
        self?.preferences.visibleSessions(all) ?? all
    }) { [weak self] mood, cue in
        self?.pet?.setReaction(mood, cue: cue)
    }
    @ObservationIgnored private lazy var quietSessions = QuietSessionScheduler(sessions: sessions, settings: preferences)
    @ObservationIgnored private weak var pet: PetPanelController?
    @ObservationIgnored private weak var notch: NotchPanelController?
    @ObservationIgnored private weak var agents: AgentServices?
    @ObservationIgnored private var settings: PetSettingsController?
    /// Personal settings (decision 0021), shared by the settings window and the island.
    @ObservationIgnored private(set) lazy var preferences = BunletSettings(defaults: defaults)
    @ObservationIgnored lazy var features = FeatureSettingsModel(apply: { [weak self] installed, monitoring in
        self?.applyRuntimes(installed, monitoring: monitoring) ?? installed
    })
    @ObservationIgnored private lazy var runtimes = FeatureRuntimeOwner(factories: [
        .pet: { [weak self] in
            guard let self else { return nil }
            let panel = PetPanelController(size: PetPreferences(defaults: self.defaults).size, defaults: self.defaults, presentation: self.petLibrary.presentation,
                onDragBegan: { [weak self] in
                    self?.petSessions.closeIfAttached()
                    self?.islandHiddenForPet = true
                    self?.notch?.setHiddenForPet(true)
                }, returnTarget: { [weak self] in self?.notch?.returnTarget },
                onReturn: { [weak self] in
                    self?.islandHiddenForPet = false
                    self?.notch?.setDockHighlight(false)
                    self?.notch?.setHiddenForPet(false)
                }, onDockHover: { [weak self] active in
                    self?.notch?.setDockHighlight(active)
                }, onBadgeClick: { [weak self] in self?.petSessions.toggle() },
                onHide: { [weak self] in self?.petSessions.close() })
            panel.setReaction(self.petReactions.mood, cue: false)
            self.pet = panel
            return panel
        },
        .notch: { [weak self] in
            guard let self else { return nil }
            let panel = NotchPanelController(sessionStore: self.sessions, usageStore: self.usage,
                features: self.features, onOpenFeatures: { [weak self] in self?.showFeatures() }, actions: self.localActions, navigation: self.navigation,
                tokens: self.tokens, settings: self.preferences, onOpenSettings: { [weak self] in self?.showSettings() },
                onOpenStatistics: { [weak self] in self?.settings?.show(page: .statistics) },
                onPillDragOut: { [weak self] in self?.pet?.beginPointerDrag() ?? false })
            panel.hotKeys.isEnabled = self.environment.usesPersonalSetup
            panel.followsMouse = self.environment.usesPersonalSetup
            self.notch = panel
            panel.onTogglePet = { [weak self] in
                guard let pet = self?.pet, let detached = pet.desktopPetMode else { return }
                if detached { pet.returnPet() } else { pet.reveal() }
            }
            return panel
        },
        .agents: { [weak self] in
            guard let self else { return nil }
            let service = AgentServices(sessionStore: self.sessions, usageStore: self.usage,
                                        endpoint: self.environment.endpoint,
                                        usage: self.environment.usesPersonalSetup ? nil
                                            : AgentUsageController(store: self.usage, sessions: self.sessions, reads: [:]),
                                        enabledProviders: self.providerMonitoring.enabledProviders,
                                        actions: self.localActions)
            self.agents = service
            return service
        }
    ])
    @ObservationIgnored private var runtimeMonitoring = false
    private var focusBefore: pid_t = -1

    func applicationDidFinishLaunching(_ notification: Notification) {
        if environment.usesPersonalSetup { updater.start() }
        focusBefore = NSWorkspace.shared.frontmostApplication?.processIdentifier ?? -1
        navigation.start()
        petLibrary.start()
        petReactions.start()
        quietSessions.start()
        tokens.start()
        preferences.macMetrics.start()
        if environment.usesPersonalSetup { installHookLaunchers() }
        features.start()
        settings = PetSettingsController(defaults: defaults, features: features, settings: preferences, updater: updater,
            onRemoveAllHooks: { [weak self] in self?.removeAllHooks() }, onSizeChange: { [weak self] size in
            self?.pet?.setSize(size)
        }, onShowPet: { [weak self] in self?.showPet() }, onShowNotch: { [weak self] in self?.showNotch() },
            readHealth: { [weak self] in self?.healthSnapshots ?? [] },
            readCodex: { [weak self] in self?.codexSetup },
            readClaude: { [weak self] in self?.claudeSetup },
            readCursor: { [weak self] in self?.cursorSetup },
            readAntigravity: { [weak self] in self?.antigravitySetup },
            readOpenCode: { [weak self] in self?.opencodeSetup },
            readMonitoring: { [weak self] in self?.providerMonitoring },
            readQuota: { [weak self] in self?.usage },
            onCheckClaudeLimits: { [weak self] in self?.agents?.readClaudeLimits() },
            readLocalActions: { [weak self] in self?.localActions },
            onReturnPet: { [weak self] in self?.returnPet() },
            readDesktopPetMode: { [weak self] in self?.pet?.desktopPetMode },
            readPetLibrary: { [weak self] in self?.petLibrary },
            readNavigation: { [weak self] in self?.navigation },
            readSessions: { [weak self] in self?.sessions.sessions ?? [] },
            readTokens: { [weak self] in self?.tokens })
        #if DEBUG
        if let folder = VerificationFolder.current, let notch {
            verification = IslandVerification(folder: folder.url, panel: notch, actions: localActions, sessions: sessions)
            verification?.start()
        }
        #endif
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
            guard let self else { return }
            self.pet?.writeEvidence(phase: "launched", agentsEnabled: self.monitoringEnabled,
                                    focusBefore: self.focusBefore)
        }
    }

    /// Points the hook launchers at this copy's helpers before automatic setup checks them (decision 0043).
    /// On failure, setup reports the helper as unavailable.
    private func installHookLaunchers() {
        guard let support = environment.support,
              let helpers = Bundle.main.executableURL?.deletingLastPathComponent() else { return }
        try? HookLaunchers.install(in: support.appendingPathComponent(HookLaunchers.folder), helpers: helpers)
    }

    func showPet() {
        pet?.reveal()
    }

    func returnPet() {
        pet?.returnPet()
    }

    func showNotch() {
        islandHiddenForPet = false
        notch?.show()
    }

    func openSessions() {
        islandHiddenForPet = false
        notch?.openSessions()
    }

    static func quit() {
        NSApplication.shared.terminate(nil)
    }

    /// The setup controller for each agent, while agent services are installed.
    func setup(for agent: Agent) -> ProviderSetupController? {
        switch agent {
        case .codex: codexSetup
        case .claude: claudeSetup
        case .cursor: cursorSetup
        case .antigravity: antigravitySetup
        case .opencode: opencodeSetup
        }
    }

    private var allSetups: [ProviderSetupController] { Agent.allCases.compactMap(setup(for:)) }

    private func updateAutomaticSetup(_ enabled: Set<Agent>) {
        for setup in allSetups {
            setup.setAutomaticSetupEnabled(runtimeMonitoring && enabled.contains(setup.agent))
        }
    }

    private func applyRuntimes(_ installed: Set<AppFeature>, monitoring: Bool) -> Set<AppFeature> {
        if runtimeMonitoring && !monitoring {
            for setup in allSetups { setup.cancel() }
        }
        runtimeMonitoring = monitoring && installed.contains(.agents)
        if installed.contains(.agents), environment.usesPersonalSetup {
            if codexSetup == nil { codexSetup = makeProviderSetup(.codex) }
            if claudeSetup == nil { claudeSetup = makeProviderSetup(.claude) }
            if cursorSetup == nil { cursorSetup = makeProviderSetup(.cursor) }
            if antigravitySetup == nil { antigravitySetup = makeProviderSetup(.antigravity) }
            if opencodeSetup == nil { opencodeSetup = makeProviderSetup(.opencode) }
            updateAutomaticSetup(providerMonitoring.enabledProviders)
        } else {
            updateAutomaticSetup([])
            for setup in allSetups { setup.cancel() }
            codexSetup = nil
            claudeSetup = nil
            cursorSetup = nil
            antigravitySetup = nil
            opencodeSetup = nil
        }
        var active = installed
        if !monitoring { active.remove(.agents) }
        runtimes.apply(active)
        if runtimeMonitoring, environment.usesPersonalSetup {
            connectionWarnings.start(defaults: defaults, read: { [weak self] in
                guard let self else { return [:] }
                let health = self.healthSnapshots
                return Dictionary(uniqueKeysWithValues: self.allSetups.map { setup in
                    let enabled = self.providerMonitoring.isEnabled(setup.agent)
                    return (setup.agent, setup.status(enabled: enabled, health: health.first { $0.agent == setup.agent }))
                })
            }, open: { [weak self] in self?.showFeatures() })
        } else {
            connectionWarnings.stop()
        }
        notch?.setHiddenForPet(islandHiddenForPet)
        // Once the island exists, a returned pet docks inside it.
        pet?.show()
        return runtimes.unavailableFeatures
    }

    private func makeProviderSetup(_ agent: Agent) -> ProviderSetupController {
        ProviderSetupController(agent: agent, onConnected: { [weak self] in
            self?.providerMonitoring.setEnabled(true, for: agent)
        }, onPaused: { [weak self] in
            self?.providerMonitoring.setAnswerQuestions(false, for: agent)
            self?.providerMonitoring.setEnabled(false, for: agent)
        }, onActionsConsent: { [weak self] enabled in
            self?.providerMonitoring.setActionsEnabled(enabled, for: agent)
        }, hasActionsChoice: { [weak self] in
            self?.providerMonitoring.hasActionsChoice(for: agent) ?? true
        }, onInspection: { [weak self] evidence in
            self?.agents?.recordInspection(evidence)
        })
    }

    func showSettings() {
        settings?.show()
    }

    func showFeatures() { settings?.show(page: .agents) }

    /// General → Remove all hook configuration: disconnect every provider, which removes every hook scope Bunlet owns.
    private func removeAllHooks() {
        for setup in allSetups { setup.start(.disconnect) }
    }

    func applicationWillTerminate(_ notification: Notification) {
        connectionWarnings.stop()
        updateAutomaticSetup([])
        for setup in allSetups { setup.cancel() }
        let pet = self.pet
        navigation.stop()
        petLibrary.cancel()
        petReactions.stop()
        quietSessions.stop()
        preferences.keepAwake.stop()
        preferences.macMetrics.stop()
        tokens.stop()
        runtimes.apply([])
        pet?.writeEvidence(phase: "terminated", agentsEnabled: false, focusBefore: focusBefore)
    }
}
