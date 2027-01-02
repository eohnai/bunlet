import AppKit
import EventBridge
import ImageIO
import Pet
import SwiftUI
import Testing
import Usage
@testable import NotchPet
@testable import SessionState

@MainActor
struct SettingsLayoutTests {
    @Test(arguments: AppSettingsPage.allCases, [false, true])
    func rendersEachPageAtBothWindowWidths(page: AppSettingsPage, minimum: Bool) throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let view = AppSettingsView(features: fixture.features, settings: fixture.settings, defaults: fixture.defaults,
                                   actions: fixture.actions, page: page, isVisible: true, isSleeping: false)
        try render(view, name: page.rawValue, minimum: minimum)
        #expect(fixture.providers.values.allSatisfy { $0.operation == nil && $0.inspection == nil })
    }

    @Test(arguments: [false, true])
    func rendersImportedPetAtBothWindowWidths(minimum: Bool) async throws {
        let fixture = try Fixture(desktopPetVisible: true)
        defer { fixture.cleanUp() }
        let source = fixture.petDirectory.appendingPathComponent("source", isDirectory: true)
        try FileManager.default.createDirectory(at: source, withIntermediateDirectories: true)
        let name = "A custom rabbit with a long imported artwork name"
        let manifest = """
            {"version": 1, "name": "\(name)", "animations": {"idle": {"frames": ["idle"], "frameDurationMs": 150}}}
            """
        try Data(manifest.utf8).write(to: source.appendingPathComponent("manifest.json"))
        let bundled = try #require(PetArtwork.presentation())
        let frame = try #require(bundled.animation(for: .idle).frames.first)
        let artwork = try #require(PetArtwork.url(for: frame))
        let imageSource = try #require(CGImageSourceCreateWithURL(artwork as CFURL, nil))
        let image = try #require(CGImageSourceCreateThumbnailAtIndex(imageSource, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 128
        ] as CFDictionary))
        let png = try #require(NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]))
        try png.write(to: source.appendingPathComponent("idle.png"))
        let pack = try PetPackLibrary.importPack(from: source, to: fixture.petRoot)
        fixture.library.select(pack.choice.id)
        // The renders in this suite hold the main actor for many seconds on a CI machine, so this only bounds a real hang.
        let deadline = ContinuousClock.now + .seconds(60)
        while fixture.library.busy, ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        try #require(fixture.library.presentation?.name == name)
        let view = AppSettingsView(features: fixture.features, settings: fixture.settings, defaults: fixture.defaults,
                                   actions: fixture.actions, page: .pet, isVisible: true, isSleeping: false)
        try render(view, name: "pets-imported", minimum: minimum)
    }

    @Test(arguments: [Agent.claude, .codex, .cursor, .antigravity, .opencode], [false, true])
    func rendersEachAgentDetailAtBothWindowWidths(agent: Agent, minimum: Bool) throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let controller = try #require(fixture.providers[agent])
        let view = ScrollView {
            ProviderSetupView(controller: controller, health: nil, monitoring: fixture.monitoring,
                              quota: fixture.quota, localActions: nil)
                .padding(24)
        }
        .padding(.leading, 196)
        .background(SettingsStyle.content)
        .background(SettingsStyle.window)
        try render(view, name: "connection-\(agent.rawValue)", minimum: minimum)
    }

    @Test func rendersSoundPickerAtMinimumWidth() throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        fixture.settings.soundEnabled = true
        let view = AppSettingsView(features: fixture.features, settings: fixture.settings, defaults: fixture.defaults,
                                   actions: fixture.actions, page: .notifications, isVisible: true, isSleeping: false)
        try render(view, name: "sound-custom", minimum: true, appearance: .aqua)
    }

    @Test func rendersGeneralInLightAppearance() throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let view = AppSettingsView(features: fixture.features, settings: fixture.settings, defaults: fixture.defaults,
                                   actions: fixture.actions, page: .general, isVisible: true, isSleeping: false)
        try render(view, name: "general-light", minimum: false, appearance: .aqua)
    }

    /// The approval row keeps the island's dark colors, so its light text stays readable in light Settings.
    @Test func rendersAWaitingApprovalInLightAppearance() throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let row = SessionRowTests.session("a", kind: .approvalNeeded, pending: [
            SessionRequest(eventID: "event-a", turnID: "turn", toolUseID: "call", toolName: "Bash", kind: .approvalNeeded)
        ])
        let (store, _) = try SessionRowTests.approvalStore(for: row)
        fixture.monitoring.setActionsEnabled(true, for: .claude)
        let controller = try #require(fixture.providers[.claude])
        let view = ScrollView {
            ProviderSetupView(controller: controller, health: nil, monitoring: fixture.monitoring,
                              quota: fixture.quota, localActions: LocalActionController(store: store, sessions: SessionStore()))
                .padding(24)
        }
        .background(SettingsStyle.content)
        try render(view, name: "approval-light", minimum: false, appearance: .aqua)
    }

    private func render(_ view: some View, name: String, minimum: Bool, appearance: NSAppearance.Name = .darkAqua) throws {
        _ = NSApplication.shared
        let size = minimum ? SettingsWindowSize.minimum : SettingsWindowSize.initial
        let host = NSHostingView(rootView: view)
        host.appearance = NSAppearance(named: appearance)
        host.sizingOptions = []
        host.frame = CGRect(origin: .zero, size: size)
        host.layoutSubtreeIfNeeded()
        let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: bitmap)
        #expect(bitmap.size == size)
        if let folder = ProcessInfo.processInfo.environment["BUNLET_SETTINGS_RENDER_DIRECTORY"] {
            let prefix = URL(fileURLWithPath: folder).appendingPathComponent("\(name)-\(Int(size.width))")
            try #require(bitmap.representation(using: .png, properties: [:])).write(to: prefix.appendingPathExtension("png"))

            host.frame.size.height = 1100
            host.layoutSubtreeIfNeeded()
            let full = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: full)
            try #require(full.representation(using: .png, properties: [:])).write(to: prefix.appendingPathExtension("full.png"))
        }
    }

    @MainActor
    private struct Fixture {
        let suite = "bunlet-settings-layout-\(UUID().uuidString)"
        let defaults: UserDefaults
        let settings: BunletSettings
        let monitoring: ProviderMonitoringModel
        let petDirectory: URL
        let petRoot: URL
        let library: PetLibraryModel
        let providers: [Agent: ProviderSetupController]
        let features = FeatureSettingsModel { _, _ in [] }
        let quota = UsageStore()
        let actions: AppSettingsActions

        init(desktopPetVisible: Bool = false) throws {
            let defaults = try #require(UserDefaults(suiteName: suite))
            self.defaults = defaults
            // Foundation shortens /private/tmp to the /tmp symlink, which pack validation rejects.
            petDirectory = URL(fileURLWithPath: "/System/Volumes/Data/private/tmp", isDirectory: true)
                .appendingPathComponent(suite, isDirectory: true)
            petRoot = petDirectory.appendingPathComponent("Pets", isDirectory: true)
            settings = BunletSettings(defaults: defaults)
            let monitoring = ProviderMonitoringModel(defaults: defaults) { _ in }
            self.monitoring = monitoring
            let providers = Dictionary(uniqueKeysWithValues: [Agent.claude, .codex, .cursor, .antigravity, .opencode].map { agent in
                (agent, ProviderSetupController(agent: agent, onConnected: {}, onInspection: { _ in }))
            })
            self.providers = providers
            let navigation = TerminalNavigation(defaults: defaults, sessions: SessionStore())
            let library = PetLibraryModel(defaults: defaults, root: petRoot, onChange: { _ in })
            self.library = library
            let statistics = TokenStatistics(defaults: defaults, folders: [:])
            let quota = self.quota
            actions = AppSettingsActions(resizePet: { _ in }, close: {}, showPet: {}, returnPet: {},
                                         showNotch: {}, health: { [] }, selectPage: { _ in }, removeAllHooks: {},
                                         quit: {}, updater: BunletUpdater(), desktopPetMode: { desktopPetVisible },
                                         codex: { providers[.codex] },
                                         claude: { providers[.claude] }, cursor: { providers[.cursor] },
                                         antigravity: { providers[.antigravity] }, opencode: { providers[.opencode] },
                                         monitoring: { monitoring }, quota: { quota }, petLibrary: { library },
                                         navigation: { navigation }, tokens: { statistics })
        }

        func cleanUp() {
            defaults.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: petDirectory)
        }
    }
}
