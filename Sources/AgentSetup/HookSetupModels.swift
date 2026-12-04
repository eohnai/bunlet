import EventBridge
import Foundation

public struct HookSetupTarget: Codable, Equatable, Sendable {
    public let configurationPath: String
    public let parentDevice: UInt64
    public let parentInode: UInt64
    public let helperPath: String

    public init(configurationPath: String, parentDevice: UInt64, parentInode: UInt64, helperPath: String) {
        self.configurationPath = configurationPath
        self.parentDevice = parentDevice
        self.parentInode = parentInode
        self.helperPath = helperPath
    }

    /// Whether a saved target names this folder and helper. macOS can number a disk differently after a restart,
    /// so a saved device number is not compared. The path and the folder's inode still identify it.
    func sameLocation(as other: HookSetupTarget) -> Bool {
        configurationPath == other.configurationPath && parentInode == other.parentInode && helperPath == other.helperPath
    }

    /// Whether a record whose entries run a helper inside an app may move to this target's launcher, which has the same
    /// name and is not inside an app. Older Bunlet versions wrote the app's own path, so an update or a moved copy
    /// needs no Remove and Connect (decision 0043). Entries never move from one app to another.
    func accepts(movingFrom recorded: HookSetupTarget) -> Bool {
        let from = URL(fileURLWithPath: recorded.helperPath)
        let to = URL(fileURLWithPath: helperPath)
        return configurationPath == recorded.configurationPath && parentInode == recorded.parentInode &&
            helperPath != recorded.helperPath && from.lastPathComponent == to.lastPathComponent &&
            Self.insideApp(from) && !Self.insideApp(to)
    }

    /// The target to check a saved record against: the record's own helper when its entries may move here.
    func checking(_ recorded: HookSetupTarget) -> HookSetupTarget {
        guard accepts(movingFrom: recorded) else { return self }
        return HookSetupTarget(configurationPath: configurationPath, parentDevice: parentDevice,
                               parentInode: parentInode, helperPath: recorded.helperPath)
    }

    private static func insideApp(_ helper: URL) -> Bool {
        let folder = helper.deletingLastPathComponent()
        return folder.lastPathComponent == "MacOS" && folder.deletingLastPathComponent().lastPathComponent == "Contents" &&
            folder.deletingLastPathComponent().deletingLastPathComponent().pathExtension == "app"
    }
}

extension HookSetupTarget {
    /// The target saved in an ownership record, read before the record's full validation.
    static func recorded(in ownership: Data) throws -> HookSetupTarget {
        try JSONDecoder().decode(HookOwnershipHeader.self, from: ownership).target
    }
}

/// Explicit producer evidence. A pure planner cannot establish any of these facts itself.
public enum HookSetupSupport: Equatable, Sendable {
    case unverified
    /// A documented release binding; this does not assert runtime qualification or effective enablement.
    case documented(version: String, helperAvailable: Bool)
    case verified(version: String, hooksEnabled: Bool, helperAvailable: Bool)
}

public struct HookSetupInput: Sendable {
    public let agent: Agent
    public let configuration: Data?
    public let ownership: Data?
    public let target: HookSetupTarget
    public let support: HookSetupSupport
    public let installationID: UUID

    public init(agent: Agent, configuration: Data?, ownership: Data?, target: HookSetupTarget,
                support: HookSetupSupport, installationID: UUID) {
        self.agent = agent
        self.configuration = configuration
        self.ownership = ownership
        self.target = target
        self.support = support
        self.installationID = installationID
    }
}

public struct HookSetupOwnership: Codable, Equatable, Sendable {
    public let version: Int
    public let agent: Agent
    public let installationID: UUID
    public let target: HookSetupTarget
    public let groups: [String: Data]
    public let createdConfiguration: Bool
    public let createdHooksContainer: Bool
    public let createdEvents: [String]
}

struct HookOwnershipHeader: Decodable {
    let target: HookSetupTarget
}

public enum HookSetupPlan: Equatable, Sendable {
    case update(configuration: Data, ownership: Data)
    case unchanged
    case unavailable(HookPlanningFailure)
    case conflict(HookPlanningFailure)
}

struct HookManagedCommand: Codable, Equatable, Sendable {
    let type: String
    let command: String
    let timeout: Int
}

struct HookManagedGroup: Codable, Equatable, Sendable {
    let hooks: [HookManagedCommand]
    let matcher: String?

    init(hooks: [HookManagedCommand], matcher: String? = nil) {
        self.hooks = hooks
        self.matcher = matcher
    }
}
