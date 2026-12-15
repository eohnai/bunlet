import AgentSetup
import AppKit
import CryptoKit
import Darwin
import EventBridge
import Foundation

extension ProviderSetupController {
    func context(needsExecutable: Bool, scope: ProviderSetupScope = .lifecycle) throws -> ProviderSetupContext {
        if let contextOverride { return try contextOverride(needsExecutable, scope) }
        let manager = FileManager.default
        let override = try agent.configurationOverrideVariable.flatMap { try environmentValue($0, limit: 4096) }
        let executable: URL?
        if needsExecutable {
            let searchPath = try environmentValue("PATH", limit: 16_384)
            switch AgentPathLocator.executable(agent: agent, policy: .health, searchPath: searchPath,
                                              homeDirectory: manager.homeDirectoryForCurrentUser,
                                              desktopApplication: NSWorkspace.shared.urlForApplication(withBundleIdentifier:)) {
            case .found(let url): executable = url
            case .notFound, .invalidSearchPath: executable = nil
            }
        } else {
            executable = nil
        }
        guard let directory = AgentPathLocator.configurationDirectory(agent: agent, override: override,
                  homeDirectory: manager.homeDirectoryForCurrentUser),
              let executableDirectory = Bundle.main.executableURL?.deletingLastPathComponent(),
              let support = manager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            throw ProviderSetupFailure.unsafePath
        }
        let identity = SHA256.hash(data: Data(directory.path.utf8)).map { String(format: "%02x", $0) }.joined()
        // Hooks run a launcher, so they survive a move or another copy of Bunlet (decision 0043). The old status-line
        // wrapper is only removed, and its record names the app's own helper.
        let helper = scope == .claudeQuota
            ? executableDirectory.appendingPathComponent("NotchPetStatusLine")
            : support.appendingPathComponent(HookLaunchers.folder)
                .appendingPathComponent(scope == .lifecycle ? "NotchPetHook" : "NotchPetActionHook")
        return ProviderSetupContext(configurationDirectory: directory,
            ownershipDirectory: support.appendingPathComponent(Self.ownershipFolder(agent)).appendingPathComponent(identity),
            helperURL: helper, executableURL: executable, agent: agent, scope: scope)
    }

    private func environmentValue(_ key: String, limit: Int) throws -> String? {
        guard let value = getenv(key) else { return nil }
        guard strnlen(value, limit + 1) <= limit else { throw ProviderSetupFailure.resourceLimit }
        return String(cString: value)
    }
}
