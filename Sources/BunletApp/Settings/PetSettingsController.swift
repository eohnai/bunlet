import AppKit
import Combine
import AgentSetup
import Pet
import SessionState
import SwiftUI
import Usage

@MainActor
final class PetSettingsController {
    private let window: PetSettingsWindow
    private let defaults: UserDefaults
    private let features: FeatureSettingsModel
    private let settings: BunletSettings
    private let updater: BunletUpdater
    private let onRemoveAllHooks: () -> Void
    private let onSizeChange: (Double) -> Void
    private let onShowPet: () -> Void
    private let onShowNotch: () -> Void
    private let readHealth: () -> [IntegrationHealthSnapshot]
    private let readCodex: () -> ProviderSetupController?
    private let readClaude: () -> ProviderSetupController?
    private let readMonitoring: () -> ProviderMonitoringModel?
    private let readQuota: () -> UsageStore?
    private let onCheckClaudeLimits: () -> Void
    private var subscriptions: Set<AnyCancellable> = []
    private let readNavigation: () -> TerminalNavigation?
    private let readPetLibrary: () -> PetLibraryModel?
    private let readDesktopPetMode: () -> Bool?
    private let onReturnPet: () -> Void
    private let readLocalActions: () -> LocalActionController?
    private let readSessions: () -> [SessionSnapshot]
    private let readTokens: () -> TokenStatistics?
    private let readCursor: () -> ProviderSetupController?
    private let readAntigravity: () -> ProviderSetupController?
    private let readOpenCode: () -> ProviderSetupController?

    init(defaults: UserDefaults, features: FeatureSettingsModel, settings: BunletSettings, updater: BunletUpdater,
         onRemoveAllHooks: @escaping () -> Void, onSizeChange: @escaping (Double) -> Void,
         onShowPet: @escaping () -> Void, onShowNotch: @escaping () -> Void,
         readHealth: @escaping () -> [IntegrationHealthSnapshot],
         readCodex: @escaping () -> ProviderSetupController? = { nil },
         readClaude: @escaping () -> ProviderSetupController? = { nil },
         readCursor: @escaping () -> ProviderSetupController? = { nil },
         readAntigravity: @escaping () -> ProviderSetupController? = { nil },
         readOpenCode: @escaping () -> ProviderSetupController? = { nil },
         readMonitoring: @escaping () -> ProviderMonitoringModel? = { nil },
         readQuota: @escaping () -> UsageStore? = { nil },
         onCheckClaudeLimits: @escaping () -> Void = {},
         readLocalActions: @escaping () -> LocalActionController? = { nil },
         onReturnPet: @escaping () -> Void = {},
         readDesktopPetMode: @escaping () -> Bool? = { nil },
         readPetLibrary: @escaping () -> PetLibraryModel? = { nil },
         readNavigation: @escaping () -> TerminalNavigation? = { nil },
         readSessions: @escaping () -> [SessionSnapshot] = { [] },
         readTokens: @escaping () -> TokenStatistics? = { nil }) {
        self.readSessions = readSessions
        self.readTokens = readTokens
        self.readCursor = readCursor
        self.readAntigravity = readAntigravity
        self.readOpenCode = readOpenCode
        self.defaults = defaults
        self.features = features
        self.settings = settings
        self.updater = updater
        self.onRemoveAllHooks = onRemoveAllHooks
        self.onSizeChange = onSizeChange
        self.onShowPet = onShowPet
        self.onShowNotch = onShowNotch
        self.readHealth = readHealth
        self.readCodex = readCodex
        self.readClaude = readClaude
        self.readMonitoring = readMonitoring
        self.readQuota = readQuota
        self.onCheckClaudeLimits = onCheckClaudeLimits
        self.readLocalActions = readLocalActions
        self.onReturnPet = onReturnPet
        self.readDesktopPetMode = readDesktopPetMode
        self.readPetLibrary = readPetLibrary
        self.readNavigation = readNavigation
        // The sidebar runs under the traffic-light buttons, as in the reference settings window.
        window = PetSettingsWindow(contentRect: NSRect(origin: .zero, size: SettingsWindowSize.initial),
                                   styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                                   backing: .buffered, defer: false)
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isMovableByWindowBackground = true
        window.title = "Bunlet Settings"
        window.contentMinSize = SettingsWindowSize.minimum
        window.isReleasedWhenClosed = false
        window.tabbingMode = .disallowed
        window.backgroundColor = .windowBackgroundColor
        Publishers.Merge(NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification),
                         NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didWakeNotification))
            .receive(on: DispatchQueue.main).sink { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self, self.window.isVisible else { return }
                    self.clampPlacement()
                }
            }.store(in: &subscriptions)
    }

    func show(page requested: AppSettingsPage? = nil, activate: Bool = true) {
        if !window.isVisible || requested != nil {
            let page = requested ?? AppSettingsPage.fromSaved(defaults.string(forKey: "settings.selectedPane"))
            let actions = AppSettingsActions(resizePet: { [weak self] size in
                guard let self else { return }
                var preferences = PetPreferences(defaults: self.defaults)
                preferences.size = size
                self.onSizeChange(preferences.size)
            }, close: { [weak self] in self?.close() }, showPet: onShowPet, returnPet: onReturnPet,
                showNotch: onShowNotch, health: readHealth,
                selectPage: { [weak self] page in self?.defaults.set(page.rawValue, forKey: "settings.selectedPane") },
                removeAllHooks: onRemoveAllHooks, quit: PetAppController.quit, updater: updater,
                desktopPetMode: readDesktopPetMode, codex: readCodex, claude: readClaude,
                cursor: readCursor, antigravity: readAntigravity, opencode: readOpenCode, monitoring: readMonitoring,
                quota: readQuota, checkClaudeLimits: onCheckClaudeLimits, localActions: readLocalActions, petLibrary: readPetLibrary, navigation: readNavigation,
                sessions: readSessions, tokens: readTokens)
            window.contentView = NSHostingView(rootView: PetWindowPlayback(window: window) { [features, settings, defaults] visible, sleeping in
                AppSettingsView(features: features, settings: settings, defaults: defaults, actions: actions, page: page,
                                isVisible: visible, isSleeping: sleeping)
            })
        }
        if !window.isVisible { window.center() }
        clampPlacement()
        window.orderFrontRegardless()
        if activate {
            NSApplication.shared.activate(ignoringOtherApps: true)
            window.makeKeyAndOrderFront(nil)
        }
    }

    private func clampPlacement() {
        let screens = NSScreen.screens
        let visible = window.screen.flatMap { old in screens.first(where: { $0 === old }) } ?? NSScreen.main
        guard let visible else { return }
        window.setFrame(PetPlacement.clamped(window.frame, in: visible.visibleFrame), display: true)
    }

    func close() {
        window.close()
    }
}
