import EventBridge
import Foundation
import Usage

/// What this launch may read and change. A verification copy must not reach the user's preferences, agents or socket.
@MainActor
struct AppEnvironment {
    let defaults: UserDefaults
    /// The Application Support folder, or a temporary stand-in.
    let support: URL?
    let endpoint: BridgeEndpoint
    let tokenStore: URL
    let tokenFolders: [Agent: URL]
    /// Covers hook launchers, agent setup, quota reads, warnings, updates and global shortcuts.
    let usesPersonalSetup: Bool

    static let current: AppEnvironment = {
        #if DEBUG
        if let folder = VerificationFolder.current { return folder.environment }
        #endif
        return personal
    }()

    private static var personal: AppEnvironment {
        AppEnvironment(
            defaults: getenv("NOTCH_PET_PREFERENCES_SUITE")
                .flatMap { UserDefaults(suiteName: String(cString: $0)) } ?? .standard,
            support: FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first,
            endpoint: .standard, tokenStore: TokenStatistics.standardStore,
            tokenFolders: TokenStatistics.standardFolders, usesPersonalSetup: true)
    }
}
