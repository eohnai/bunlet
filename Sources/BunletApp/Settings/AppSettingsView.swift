import AgentSetup
import SwiftUI
import Usage

/// Settings pages from decision 0037. Raw values are saved as the last selected page.
enum AppSettingsPage: String, Hashable, CaseIterable {
    case general, agents, notifications, display, petsAndIcons, sound, shortcuts, statistics, about

    var title: String {
        switch self {
        case .general: "General"
        case .agents: "Agents"
        case .notifications: "Notifications"
        case .display: "Display"
        case .petsAndIcons: "Pets and Icons"
        case .sound: "Sound"
        case .shortcuts: "Shortcuts"
        case .statistics: "Statistics"
        case .about: "About"
        }
    }

    var icon: String {
        switch self {
        case .general: "gearshape"
        case .agents: "face.smiling"
        case .notifications: "paperplane"
        case .display: "display"
        case .petsAndIcons: "cat"
        case .sound: "bell"
        case .shortcuts: "keyboard"
        case .statistics: "chart.bar"
        case .about: "info.circle"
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
    var monitoring: () -> ProviderMonitoringModel? = { nil }
    var quota: () -> UsageStore? = { nil }
    var checkClaudeLimits: () -> Void = {}
    var localActions: () -> LocalActionController? = { nil }
    var petLibrary: () -> PetLibraryModel? = { nil }
    var navigation: () -> TerminalNavigation? = { nil }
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
            VStack(spacing: 0) {
                Color.clear.frame(height: 40)
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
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
                    .padding(.horizontal, 24)
                    .padding(.bottom, 24)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .background(SettingsStyle.content)
        }
        .background(SettingsStyle.window)
        .ignoresSafeArea()
        .frame(minWidth: SettingsWindowSize.minimum.width, minHeight: SettingsWindowSize.minimum.height)
        .preferredColorScheme(.dark)
        .onAppear { actions.selectPage(page) }
        .onChange(of: page) { _, value in actions.selectPage(value) }
        .onExitCommand(perform: actions.close)
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            // The native window places its traffic lights over this strip.
            Color.clear.frame(height: 64)
            VStack(alignment: .leading, spacing: 4) {
                ForEach([AppSettingsPage.general, .agents, .notifications, .display, .petsAndIcons, .sound],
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
        .frame(width: 190)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(SettingsStyle.sidebar)
    }

    private func sectionHeader(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(SettingsStyle.sectionHeader)
            .padding(.leading, 8)
            .padding(.top, 8)
            .padding(.bottom, 4)
    }

    private func navItem(_ target: AppSettingsPage) -> some View {
        SidebarItem(page: target, selected: page == target) { page = target }
    }

    @ViewBuilder private var content: some View {
        switch page {
        case .general: GeneralSettingsPage(settings: settings, actions: actions)
        case .agents: AgentsSettingsPage(actions: actions)
        case .notifications: NotificationsSettingsPage(settings: settings)
        case .display: DisplaySettingsPage(settings: settings, actions: actions)
        case .petsAndIcons: PetsAndIconsSettingsPage(defaults: defaults, actions: actions)
        case .sound: SoundSettingsPage(settings: settings)
        case .shortcuts: ShortcutsSettingsPage(settings: settings)
        case .statistics: StatisticsSettingsPage(tokens: actions.tokens())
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
            HStack(spacing: 0) {
                Image(systemName: page.icon)
                    .font(.system(size: 16))
                    .foregroundStyle(SettingsStyle.icon)
                    .frame(width: 28)
                    .accessibilityHidden(true)
                Text(page.title)
                    .font(.system(size: 13, weight: selected ? .medium : .regular))
                    .foregroundStyle(SettingsStyle.text)
                Spacer()
            }
            .padding(.horizontal, 8)
            .frame(height: 32)
            .background(SettingsStyle.tint.opacity(selected ? 0.06 : (hovering ? 0.04 : 0)),
                        in: RoundedRectangle(cornerRadius: 8))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .accessibilityLabel(page.title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
