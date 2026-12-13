import EventBridge
import Foundation

/// Antigravity's `~/.gemini/config/hooks.json`: top-level named hook objects, e.g.
/// `{"bunlet": {"SessionStart": [{"command": "…", "timeout": 5, "type": "command"}], "PostToolUse": [{"hooks": [...], "matcher": "*"}]}}`.
/// Bunlet owns only the `"bunlet"` key, preserves all sibling entries byte for byte, and rejects lookalike collisions.
public enum AntigravityHookPlanner {
    public static let hookKey = "bunlet"
    private static let flatEvents: Set<String> = ["SessionStart", "PreInvocation", "PostInvocation", "Stop"]
    private static let toolEvents: Set<String> = ["PreToolUse", "PostToolUse"]

    struct Handler: Codable, Equatable {
        let command: String
        let timeout: Int
        let type: String
    }

    struct MatcherGroup: Codable, Equatable {
        let hooks: [Handler]
        let matcher: String
    }

    /// Managed hook written by Bunlet. Omits `PreToolUse` because Antigravity requires a `decision` there
    /// (`"allow"` would bypass permission prompts and `{}` denies tool calls); optional `PreToolUse` stays
    /// decodable only so legacy 0.3.0/0.3.1 installs repair and uninstall cleanly.
    struct ManagedHook: Codable, Equatable {
        let PostToolUse: [MatcherGroup]
        let PreInvocation: [Handler]
        let PreToolUse: [MatcherGroup]?
        let SessionStart: [Handler]
        let Stop: [Handler]
    }

    static func definitions(_ helper: String, includeLegacyPreToolUse: Bool = false) throws -> [String: Data] {
        let command = "'" + helper.replacingOccurrences(of: "'", with: "'\"'\"'") + "' --agent antigravity"
        let handler = Handler(command: command, timeout: 5, type: "command")
        let group = MatcherGroup(hooks: [handler], matcher: "*")
        let hook = ManagedHook(PostToolUse: [group], PreInvocation: [handler],
                               PreToolUse: includeLegacyPreToolUse ? [group] : nil,
                               SessionStart: [handler], Stop: [handler])
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return [hookKey: try encoder.encode(hook)]
    }

    public static func plan(_ input: HookSetupInput) -> HookSetupPlan {
        guard input.agent == .antigravity else { return .unavailable(.unsupportedProvider) }
        if let failure = ProviderHookPolicy.installationFailure(input.support, agent: .antigravity) {
            return .unavailable(failure)
        }
        do {
            try HookSetupPlanner.validateTarget(input.target)
            let groups = try definitions(input.target.helperPath)
            let helperName = URL(fileURLWithPath: input.target.helperPath).lastPathComponent
            let document = try HookConfigurationJSON(data: input.configuration ?? Data("{}".utf8))
            if let record = input.ownership {
                let recorded = input.target.checking(try HookSetupTarget.recorded(in: record))
                let owner = try validatedOwnership(record, target: recorded)
                guard owner.installationID == input.installationID else { throw HookPlanningFailure.ownershipConflict }
                try verifyInstalled(document.data, ownership: record, target: recorded)
                if recorded.helperPath == input.target.helperPath, owner.groups == groups { return .unchanged }
                guard case .update(let cleaned, _) = remove(configuration: document.data, ownership: record, target: recorded) else {
                    throw HookPlanningFailure.ownershipConflict
                }
                let base = try HookConfigurationJSON(data: cleaned)
                try rejectCollisions(base, helperName: helperName, ownedKey: nil)
                let moved = HookSetupOwnership(version: 1, agent: .antigravity, installationID: input.installationID,
                                               target: input.target, groups: groups,
                                               createdConfiguration: owner.createdConfiguration,
                                               createdHooksContainer: false, createdEvents: [hookKey])
                let data = try JSONEncoder().encode(moved)
                guard data.count <= HookEnvelopeV1.rawHookLimit else { throw HookPlanningFailure.resourceLimit }
                return .update(configuration: try inserting(groups, into: base), ownership: data)
            }
            try rejectCollisions(document, helperName: helperName, ownedKey: nil)
            let candidate = try inserting(groups, into: document)
            let owner = HookSetupOwnership(version: 1, agent: .antigravity, installationID: input.installationID,
                                           target: input.target, groups: groups,
                                           createdConfiguration: input.configuration == nil,
                                           createdHooksContainer: false, createdEvents: [hookKey])
            let data = try JSONEncoder().encode(owner)
            guard data.count <= HookEnvelopeV1.rawHookLimit else { throw HookPlanningFailure.resourceLimit }
            return .update(configuration: candidate, ownership: data)
        } catch let failure as HookPlanningFailure {
            return failure == .resourceLimit ? .unavailable(failure) : .conflict(failure)
        } catch {
            return .conflict(.malformedConfiguration)
        }
    }

    public static func remove(configuration: Data?, ownership: Data?, target: HookSetupTarget) -> HookSetupPlan {
        do {
            try HookSetupPlanner.validateTarget(target)
            let helperName = URL(fileURLWithPath: target.helperPath).lastPathComponent
            guard let ownership else {
                let document = try HookConfigurationJSON(data: configuration ?? Data("{}".utf8))
                try rejectCollisions(document, helperName: helperName, ownedKey: nil)
                return .unchanged
            }
            guard let configuration else { throw HookPlanningFailure.ownershipConflict }
            _ = try validatedOwnership(ownership, target: target)
            try verifyInstalled(configuration, ownership: ownership, target: target)
            let current = try HookConfigurationJSON(data: configuration)
            let candidate = try HookGroupEdits.removing([.key(hookKey)], at: [], in: current)
            return .update(configuration: candidate, ownership: Data())
        } catch {
            return .conflict(.ownershipConflict)
        }
    }

    static func validatedOwnership(_ data: Data, target: HookSetupTarget) throws -> HookSetupOwnership {
        try HookSetupPlanner.validateTarget(target)
        let document = try HookConfigurationJSON(data: data)
        let owner = try JSONDecoder().decode(HookSetupOwnership.self, from: data)
        let current = try definitions(target.helperPath)
        let legacy = try definitions(target.helperPath, includeLegacyPreToolUse: true)
        guard document.rawValue(at: [.key("version")]) == Data("1".utf8), owner.version == 1,
              owner.agent == .antigravity, owner.target.sameLocation(as: target),
              owner.groups == current || owner.groups == legacy,
              !owner.createdHooksContainer, owner.createdEvents == [hookKey] else {
            throw HookPlanningFailure.ownershipConflict
        }
        return owner
    }

    static func verifyInstalled(_ configuration: Data, ownership: Data, target: HookSetupTarget) throws {
        let owner = try validatedOwnership(ownership, target: target)
        let document = try HookConfigurationJSON(data: configuration)
        let helperName = URL(fileURLWithPath: target.helperPath).lastPathComponent
        guard let expected = owner.groups[hookKey], matches(document, at: [.key(hookKey)], expected: expected) else {
            throw HookPlanningFailure.ownershipConflict
        }
        try rejectCollisions(document, helperName: helperName, ownedKey: hookKey)
    }

    static func readBundleVersion(_ bundleURL: URL) -> IntegrationVersionEvidence {
        let plistURL = bundleURL.appendingPathComponent("Contents/Info.plist")
        guard let values = try? plistURL.resourceValues(forKeys: [.fileSizeKey]),
              let size = values.fileSize, size <= 1_048_576,
              let data = try? Data(contentsOf: plistURL),
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let version = plist["CFBundleShortVersionString"] as? String else {
            return .unavailable(.unreadable)
        }
        return Agent.antigravity.isVersion(version) ? .reported(version) : .unavailable(.invalidOutput)
    }

    static func readConfiguration(_ root: [String: Any]) -> IntegrationConfigurationEvidence {
        var seenEvents: Set<String> = []
        var commands = 0
        for rawHook in root.values {
            guard let hook = rawHook as? [String: Any] else { return .unavailable(.unsupportedShape) }
            for (eventName, rawValue) in hook {
                if eventName == "enabled" {
                    guard rawValue is Bool else { return .unavailable(.unsupportedShape) }
                    continue
                }
                if flatEvents.contains(eventName) {
                    guard let handlers = rawValue as? [[String: Any]],
                          handlers.allSatisfy({ ($0["type"] == nil || $0["type"] as? String == "command") && $0["command"] is String }) else {
                        return .unavailable(.unsupportedShape)
                    }
                    seenEvents.insert(eventName)
                    commands += handlers.count
                } else if toolEvents.contains(eventName) {
                    guard let groups = rawValue as? [[String: Any]] else { return .unavailable(.unsupportedShape) }
                    seenEvents.insert(eventName)
                    for group in groups {
                        guard group["matcher"] == nil || group["matcher"] is String,
                              let handlers = group["hooks"] as? [[String: Any]],
                              handlers.allSatisfy({ ($0["type"] == nil || $0["type"] as? String == "command") && $0["command"] is String }) else {
                            return .unavailable(.unsupportedShape)
                        }
                        commands += handlers.count
                    }
                } else {
                    return .unavailable(.unsupportedShape)
                }
            }
        }
        return .recognizedShape(eventCount: seenEvents.count, commandCount: commands)
    }

    /// Rejects any unowned `"bunlet"` key or any command in another named hook referencing Bunlet's helper.
    private static func rejectCollisions(_ document: HookConfigurationJSON, helperName: String, ownedKey: String?) throws {
        guard document.rawValue(at: [])?.first == 123, let hooks = document.members(at: []), hooks.count <= 256 else {
            throw HookPlanningFailure.unsupportedShape
        }
        for member in hooks {
            guard case .key(let name) = member else { throw HookPlanningFailure.unsupportedShape }
            if name == ownedKey { continue }
            if name == hookKey { throw HookPlanningFailure.ownershipConflict }
            let hookPath: [JSONPathComponent] = [.key(name)]
            guard document.rawValue(at: hookPath)?.first == 123, let fields = document.members(at: hookPath),
                  fields.count <= 32 else { throw HookPlanningFailure.unsupportedShape }
            for field in fields {
                guard case .key(let eventName) = field else { throw HookPlanningFailure.unsupportedShape }
                if eventName == "enabled" {
                    let raw = document.rawValue(at: hookPath + [field])
                    guard raw == Data("true".utf8) || raw == Data("false".utf8) else { throw HookPlanningFailure.unsupportedShape }
                    continue
                }
                let eventPath = hookPath + [field]
                if flatEvents.contains(eventName) {
                    try checkFlatHandlers(document, at: eventPath, helperName: helperName)
                } else if toolEvents.contains(eventName) {
                    try checkToolGroups(document, at: eventPath, helperName: helperName)
                } else {
                    throw HookPlanningFailure.unsupportedShape
                }
            }
        }
    }

    private static func checkFlatHandlers(_ document: HookConfigurationJSON, at path: [JSONPathComponent],
                                          helperName: String) throws {
        guard document.rawValue(at: path)?.first == 91, let entries = document.members(at: path),
              entries.count <= 256 else { throw HookPlanningFailure.unsupportedShape }
        for entry in entries {
            let entryPath = path + [entry]
            guard document.rawValue(at: entryPath)?.first == 123,
                  let raw = document.rawValue(at: entryPath + [.key("command")]),
                  let command = try? JSONDecoder().decode(String.self, from: raw) else {
                throw HookPlanningFailure.unsupportedShape
            }
            if command.contains(helperName) { throw HookPlanningFailure.ownershipConflict }
        }
    }

    private static func checkToolGroups(_ document: HookConfigurationJSON, at path: [JSONPathComponent],
                                        helperName: String) throws {
        guard document.rawValue(at: path)?.first == 91, let groups = document.members(at: path),
              groups.count <= 256 else { throw HookPlanningFailure.unsupportedShape }
        for group in groups {
            let groupPath = path + [group]
            guard document.rawValue(at: groupPath)?.first == 123 else { throw HookPlanningFailure.unsupportedShape }
            if let matcherRaw = document.rawValue(at: groupPath + [.key("matcher")]),
               (try? JSONDecoder().decode(String.self, from: matcherRaw)) == nil {
                throw HookPlanningFailure.unsupportedShape
            }
            try checkFlatHandlers(document, at: groupPath + [.key("hooks")], helperName: helperName)
        }
    }

    private static func matches(_ document: HookConfigurationJSON, at path: [JSONPathComponent], expected: Data) -> Bool {
        guard let raw = document.rawValue(at: path), let members = document.members(at: path),
              let found = try? JSONDecoder().decode(ManagedHook.self, from: raw),
              let wanted = try? JSONDecoder().decode(ManagedHook.self, from: expected) else { return false }
        var expectedKeys: Set<JSONPathComponent> = [
            .key("PostToolUse"), .key("PreInvocation"), .key("SessionStart"), .key("Stop")
        ]
        if wanted.PreToolUse != nil { expectedKeys.insert(.key("PreToolUse")) }
        return Set(members) == expectedKeys && found == wanted
    }

    private static func inserting(_ groups: [String: Data], into document: HookConfigurationJSON) throws -> Data {
        guard document.rawValue(at: [])?.first == 123,
              let root = document.range(at: []), let members = document.members(at: []),
              let payload = groups[hookKey] else { throw HookPlanningFailure.malformedConfiguration }
        let encodedKey = String(decoding: try JSONEncoder().encode(hookKey), as: UTF8.self)
        let text = (members.isEmpty ? "" : ",") + encodedKey + ":" + String(decoding: payload, as: UTF8.self)
        let bytes = Data(text.utf8)
        guard document.data.count + bytes.count <= HookEnvelopeV1.rawHookLimit else {
            throw HookPlanningFailure.resourceLimit
        }
        var candidate = document.data
        candidate.insert(contentsOf: bytes, at: root.upperBound - 1)
        _ = try HookConfigurationJSON(data: candidate)
        return candidate
    }
}
