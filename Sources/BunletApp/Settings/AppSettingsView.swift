import AgentSetup
import SessionState
import SwiftUI
import Usage

/// Consolidated native macOS Settings pages. Legacy saved raw values migrate via `fromSaved(_:)`.
enum AppSettingsPage: String, Hashable, CaseIterable {
    case general, agents, display, notifications, pet, shortcuts, statistics, about

    var title: String {
        switch self {
        case .general: "General"
        case .agents: "Agents"
        case .display: "Island & Display"
        case .notifications: "Alerts & Sound"
        case .pet: "Pet"
        case .shortcuts: "Shortcuts"
        case .statistics: "Statistics"
        case .about: "About"
        }
    }

    var icon: String {
        switch self {
        case .general: "gearshape"
        case .agents: "cpu"
        case .display: "macwindow"
        case .notifications: "bell.badge"
        case .pet: "hare.fill"
        case .shortcuts: "keyboard"
        case .statistics: "chart.bar"
        case .about: "info.circle"
        }
    }

    /// Maps saved page identifiers — including legacy names from earlier releases — to a current page.
    static func fromSaved(_ rawValue: String?) -> AppSettingsPage {
        guard let rawValue else { return .general }
        switch rawValue {
        case "sound": return .notifications
        case "petsAndIcons": return .pet
        default: return AppSettingsPage(rawValue: rawValue) ?? .general
        }
    }
}

enum SettingsWindowSize {
    static let initial = CGSize(width: 840, height: 600)
    static let minimum = CGSize(width: 680, height: 520)
}

struct AppSettingsActions {
    var resizePet: (Double) -> Void
    var close: () -> Void
    var showPet: () -> Void
    var returnPet: () -> Void
    var showNotch: () -> Void
    var health: () -> [IntegrationHealthSnapshot]
    var selectPage: (AppSettingsPage) -> Void
    var removeAllHooks: () -> Void
    var quit: () -> Void
    var updater: BunletUpdater
    var desktopPetMode: () -> Bool? = { nil }
    var codex: () -> ProviderSetupController? = { nil }
    var claude: () -> ProviderSetupController? = { nil }
    var cursor: () -> ProviderSetupController? = { nil }
    var antigravity: () -> ProviderSetupController? = { nil }
    var opencode: () -> ProviderSetupController? = { nil }
    var monitoring: () -> ProviderMonitoringModel? = { nil }
    var quota: () -> UsageStore? = { nil }
    var checkClaudeLimits: () -> Void = {}
    var localActions: () -> LocalActionController? = { nil }
    var petLibrary: () -> PetLibraryModel? = { nil }
    var navigation: () -> TerminalNavigation? = { nil }
    var sessions: () -> [SessionSnapshot] = { [] }
    var tokens: () -> TokenStatistics? = { nil }
}

struct AppSettingsView: View {
    let features: FeatureSettingsModel
    let settings: BunletSettings
    let defaults: UserDefaults
    let actions: AppSettingsActions
    let isVisible: Bool
    let isSleeping: Bool
    @State private var page: AppSettingsPage

    init(features: FeatureSettingsModel, settings: BunletSettings, defaults: UserDefaults, actions: AppSettingsActions,
         page: AppSettingsPage, isVisible: Bool, isSleeping: Bool) {
        self.features = features
        self.settings = settings
        self.defaults = defaults
        self.actions = actions
        self.isVisible = isVisible
        self.isSleeping = isSleeping
        _page = State(initialValue: page)
    }

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            Rectangle().fill(SettingsStyle.divider).frame(width: 1)
            VStack(spacing: 0) {
                Color.clear.frame(height: 36)
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        Text(page.title)
                            .font(.system(size: 22, weight: .semibold))
                            .foregroundStyle(SettingsStyle.text)
                        VStack(alignment: .leading, spacing: 24) {
                            if !features.unavailableFeatures.isEmpty {
                                SettingsGroup {
                                    SettingsRow(title: "Part of Bunlet could not start",
                                                subtitle: "Retry, or quit and reopen Bunlet.", last: true) {
                                        Button("Retry", action: features.retryUnavailable)
                                    }
                                }
                            }
                            content
                        }
                    }
                    .padding(.horizontal, 26)
                    .padding(.bottom, 28)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .background(SettingsStyle.content)
        }
        .background(SettingsStyle.window)
        .ignoresSafeArea()
        .frame(minWidth: SettingsWindowSize.minimum.width, minHeight: SettingsWindowSize.minimum.height)
        .onAppear { actions.selectPage(page) }
        .onChange(of: page) { _, value in actions.selectPage(value) }
        .onExitCommand(perform: actions.close)
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            // The native window places its traffic lights over this strip.
            Color.clear.frame(height: 58)
            VStack(alignment: .leading, spacing: 3) {
                ForEach([AppSettingsPage.general, .agents, .display, .notifications, .pet],
                        id: \.self, content: navItem)
                sectionHeader("Advanced")
                navItem(.shortcuts)
                navItem(.statistics)
                sectionHeader("Bunlet")
                navItem(.about)
            }
            Spacer()
        }
        .padding(.horizontal, 12)
        .frame(width: 196)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(SettingsSidebarMaterial())
    }

    private func sectionHeader(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(SettingsStyle.sectionHeader)
            .padding(.leading, 8)
            .padding(.top, 12)
            .padding(.bottom, 4)
    }

    private func navItem(_ target: AppSettingsPage) -> some View {
        SidebarItem(page: target, selected: page == target) { page = target }
    }

    @ViewBuilder private var content: some View {
        switch page {
        case .general: GeneralSettingsPage(settings: settings, actions: actions)
        case .agents: AgentsSettingsPage(actions: actions)
        case .display: DisplaySettingsPage(settings: settings, actions: actions)
        case .notifications: NotificationsSettingsPage(settings: settings)
        case .pet:
            PetsAndIconsSettingsPage(defaults: defaults, actions: actions, isActive: isVisible && !isSleeping, media: settings.media)
        case .shortcuts: ShortcutsSettingsPage(settings: settings)
        case .statistics:
            StatisticsSettingsPage(tokens: actions.tokens(), defaults: defaults, isActive: isVisible && !isSleeping,
                                   monitor: settings.macMetrics, sessions: actions.sessions)
        case .about: AboutSettingsPage(updater: actions.updater)
        }
    }
}

private struct SidebarItem: View {
    let page: AppSettingsPage
    let selected: Bool
    let select: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: select) {
            HStack(spacing: 8) {
                sidebarIcon
                    .frame(width: 22, alignment: .center)
                Text(page.title)
                    .font(.system(size: 13, weight: selected ? .semibold : .regular))
                    .foregroundStyle(SettingsStyle.text)
                Spacer()
            }
            .padding(.horizontal, 8)
            .frame(height: 30)
            .background(selected ? SettingsStyle.selectionFill : (hovering ? SettingsStyle.hoverFill : .clear),
                        in: RoundedRectangle(cornerRadius: 7))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .accessibilityLabel(page.title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    @ViewBuilder
    private var sidebarIcon: some View {
        if page == .pet {
            BunletMarkView(color: selected ? Color.accentColor : SettingsStyle.icon,
                           size: 16, eyeColor: SettingsStyle.window)
        } else {
            Image(systemName: page.icon)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(selected ? Color.accentColor : SettingsStyle.icon)
                .accessibilityHidden(true)
        }
    }
}
