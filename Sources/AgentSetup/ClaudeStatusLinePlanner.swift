import EventBridge
import Foundation

struct StatusLineOwnership: Codable {
    let version: Int
    let kind: String
    let agent: Agent
    let installationID: UUID
    let target: HookSetupTarget
    let original: Data?
    let installed: Data
}

/// Removes the status-line wrapper that Bunlet installed before decision 0041. Nothing installs one any more.
/// Only the statusLine value is owned. Other settings, including lifecycle hooks, stay untouched.
enum ClaudeStatusLinePlanner {
    static let commandLimit = 16_384
    static let fieldLimit = 65_536
    private static let field: [JSONPathComponent] = [.key("statusLine")]

    static func remove(configuration: Data?, ownership: Data?, target: HookSetupTarget) -> HookSetupPlan {
        do {
            try HookSetupPlanner.validateTarget(target)
            let document = try HookConfigurationJSON(data: configuration ?? Data("{}".utf8))
            guard let ownership else {
                try rejectLookalike(document.rawValue(at: field), helper: target.helperPath)
                return .unchanged
            }
            let owner = try validatedOwnership(ownership, target: target)
            if let configuration, replacedOutside(configuration: configuration, ownership: ownership, target: target) {
                // Nothing of Bunlet's is left in the file, so only the record goes.
                return .update(configuration: configuration, ownership: Data())
            }
            try verifyInstalled(document.data, ownership: ownership, target: target)
            let candidate: Data
            if let original = owner.original { candidate = try HookGroupEdits.setting(.key("statusLine"), value: original, in: document) }
            else { candidate = try HookGroupEdits.removing([.key("statusLine")], at: [], in: document) }
            return .update(configuration: candidate, ownership: Data())
        } catch { return .conflict(.ownershipConflict) }
    }

    static func validatedOwnership(_ data: Data, target: HookSetupTarget) throws -> StatusLineOwnership {
        try HookSetupPlanner.validateTarget(target)
        let document = try HookConfigurationJSON(data: data)
        let owner = try JSONDecoder().decode(StatusLineOwnership.self, from: data)
        let required = Set(["version", "kind", "agent", "installationID", "target", "installed"].map(JSONPathComponent.key))
        let actual = Set(document.members(at: []) ?? [])
        guard required.isSubset(of: actual), actual.isSubset(of: required.union([.key("original")])),
              Set(document.members(at: [.key("target")]) ?? []) == Set(["configurationPath", "parentDevice", "parentInode", "helperPath"].map(JSONPathComponent.key)),
              document.rawValue(at: [.key("version")]) == Data("1".utf8),
              owner.version == 1, owner.kind == "claudeStatusLine", owner.agent == .claude, owner.target.sameLocation(as: target),
              owner.installed == (try installedValue(original: owner.original, target: target)) else {
            throw HookPlanningFailure.ownershipConflict
        }
        return owner
    }

    /// True when a valid record's wrapper is gone and nothing that looks like Bunlet's helper took its place, which is
    /// what happens when another app or the user rewrites `statusLine`. Without this, the stale record would block Remove.
    static func replacedOutside(configuration: Data?, ownership: Data, target: HookSetupTarget) -> Bool {
        guard let configuration, let document = try? HookConfigurationJSON(data: configuration),
              let owner = try? validatedOwnership(ownership, target: target) else { return false }
        let current = document.rawValue(at: field)
        guard current != owner.installed else { return false }
        return (try? rejectLookalike(current, helper: target.helperPath)) != nil
    }

    static func verifyInstalled(_ configuration: Data, ownership: Data, target: HookSetupTarget) throws {
        let owner = try validatedOwnership(ownership, target: target)
        let document = try HookConfigurationJSON(data: configuration)
        guard document.rawValue(at: field) == owner.installed else { throw HookPlanningFailure.ownershipConflict }
    }

    /// The exact value Bunlet used to install. A record is valid only if it names this value.
    static func installedValue(original: Data?, target: HookSetupTarget) throws -> Data {
        try HookSetupPlanner.validateTarget(target)
        let quote: (String) -> String = { "'" + $0.replacingOccurrences(of: "'", with: "'\"'\"'") + "'" }
        var command = quote(target.helperPath)
        let document: HookConfigurationJSON
        if let original {
            guard original.count <= fieldLimit else { throw HookPlanningFailure.resourceLimit }
            document = try HookConfigurationJSON(data: original)
            guard (document.members(at: [])?.count ?? 33) <= 32,
                  document.rawValue(at: [.key("type")]) == Data("\"command\"".utf8),
                  let raw = document.rawValue(at: [.key("command")]),
                  let previous = try? JSONDecoder().decode(String.self, from: raw),
                  previous.utf8.count <= commandLimit, !previous.utf8.contains(0) else {
                throw HookPlanningFailure.unsupportedShape
            }
            command += " --command " + quote(previous)
        } else {
            document = try HookConfigurationJSON(data: Data("{\"type\":\"command\"}".utf8))
        }
        let result = try HookGroupEdits.setting(.key("command"), value: JSONEncoder().encode(command), in: document)
        guard result.count <= fieldLimit else { throw HookPlanningFailure.resourceLimit }
        return result
    }

    private static func rejectLookalike(_ value: Data?, helper: String) throws {
        guard let value else { return }
        let document = try HookConfigurationJSON(data: value)
        if let raw = document.rawValue(at: [.key("command")]),
           let command = try? JSONDecoder().decode(String.self, from: raw),
           command.contains(URL(fileURLWithPath: helper).lastPathComponent) {
            throw HookPlanningFailure.ownershipConflict
        }
    }
}
