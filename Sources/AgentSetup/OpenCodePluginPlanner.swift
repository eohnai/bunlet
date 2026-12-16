import EventBridge
import Foundation

/// Owns the whole of `~/.config/opencode/plugins/bunlet.js` (decision 0048). Connect creates the file only when it is
/// absent; Remove deletes it only when it still holds the exact bytes in the record. Any other file of that name, or an
/// edited copy, is a conflict and stays untouched.
public enum OpenCodePluginPlanner {
    static let pluginKey = "plugin"

    public static func plan(_ input: HookSetupInput) -> HookSetupPlan {
        guard input.agent == .opencode else { return .unavailable(.unsupportedProvider) }
        if let failure = ProviderHookPolicy.installationFailure(input.support, agent: .opencode) {
            return .unavailable(failure)
        }
        do {
            try HookSetupPlanner.validateTarget(input.target)
            let script = try OpenCodePlugin.source(helper: input.target.helperPath)
            if let record = input.ownership {
                let recorded = input.target.checking(try HookSetupTarget.recorded(in: record))
                let owner = try validatedOwnership(record, target: recorded)
                guard owner.installationID == input.installationID, let current = input.configuration else {
                    throw HookPlanningFailure.ownershipConflict
                }
                try verifyInstalled(current, ownership: record, target: recorded)
                if current == script { return .unchanged }
                return .update(configuration: script, ownership: try ownership(script, input: input))
            }
            // A file of this name that Bunlet has no record of belongs to someone else.
            guard input.configuration == nil else { throw HookPlanningFailure.ownershipConflict }
            return .update(configuration: script, ownership: try ownership(script, input: input))
        } catch let failure as HookPlanningFailure {
            return failure == .resourceLimit || failure == .unsafeTarget ? .unavailable(failure) : .conflict(failure)
        } catch {
            return .conflict(.malformedConfiguration)
        }
    }

    /// An owned removal returns empty configuration, which the transaction carries out by deleting the file.
    public static func remove(configuration: Data?, ownership: Data?, target: HookSetupTarget) -> HookSetupPlan {
        do {
            try HookSetupPlanner.validateTarget(target)
            guard let ownership else {
                // Without a record, only a file that runs Bunlet's helper is a problem to report.
                let helperName = Data(URL(fileURLWithPath: target.helperPath).lastPathComponent.utf8)
                guard let configuration, configuration.range(of: helperName) != nil else { return .unchanged }
                throw HookPlanningFailure.ownershipConflict
            }
            guard let configuration else { throw HookPlanningFailure.ownershipConflict }
            try verifyInstalled(configuration, ownership: ownership, target: target)
            return .update(configuration: Data(), ownership: Data())
        } catch {
            return .conflict(.ownershipConflict)
        }
    }

    static func validatedOwnership(_ data: Data, target: HookSetupTarget) throws -> HookSetupOwnership {
        try HookSetupPlanner.validateTarget(target)
        let document = try HookConfigurationJSON(data: data)
        let owner = try JSONDecoder().decode(HookSetupOwnership.self, from: data)
        let script = try OpenCodePlugin.source(helper: target.helperPath)
        guard let saved = owner.groups[pluginKey], owner.groups.count == 1 else { throw HookPlanningFailure.ownershipConflict }
        let legacy = try OpenCodePlugin.legacyCount(saved, helper: target.helperPath)
        guard document.rawValue(at: [.key("version")]) == Data("1".utf8), owner.version == 1,
              owner.agent == .opencode, owner.target.sameLocation(as: target), saved == script || legacy != nil,
              owner.createdConfiguration, !owner.createdHooksContainer, owner.createdEvents.isEmpty else {
            throw HookPlanningFailure.ownershipConflict
        }
        return owner
    }

    static func verifyInstalled(_ configuration: Data, ownership: Data, target: HookSetupTarget) throws {
        let owner = try validatedOwnership(ownership, target: target)
        guard owner.groups[pluginKey] == configuration else { throw HookPlanningFailure.ownershipConflict }
    }

    /// The connection check reads only whether the file is Bunlet's; it never runs or parses the script.
    static func readConfiguration(_ data: Data) -> IntegrationConfigurationEvidence {
        guard data.starts(with: Data(OpenCodePlugin.marker.utf8)) else { return .unavailable(.unsupportedShape) }
        return .recognizedShape(eventCount: OpenCodePlugin.eventCount, commandCount: 1)
    }

    private static func ownership(_ script: Data, input: HookSetupInput) throws -> Data {
        let owner = HookSetupOwnership(version: 1, agent: .opencode, installationID: input.installationID,
                                       target: input.target, groups: [pluginKey: script], createdConfiguration: true,
                                       createdHooksContainer: false, createdEvents: [])
        let data = try JSONEncoder().encode(owner)
        guard data.count <= HookEnvelopeV1.rawHookLimit else { throw HookPlanningFailure.resourceLimit }
        return data
    }
}
