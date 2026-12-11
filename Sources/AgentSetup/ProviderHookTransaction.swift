import Darwin
import Foundation
import EventBridge

public enum ProviderSetupOperation: String, Codable, Sendable {
    case connect, remove
}

public enum ProviderSetupChange: Equatable, Sendable {
    case installed, removed, unchanged
}

public enum ProviderSetupScope: CaseIterable, Equatable, Sendable {
    /// `claudeActions` keeps its name for existing records; Codex uses it for approvals since decision 0025.
    case lifecycle, claudeQuota, claudeActions

    public func applies(to agent: Agent) -> Bool {
        switch self {
        case .lifecycle: true
        case .claudeQuota: agent == .claude
        case .claudeActions: agent == .claude || agent == .codex
        }
    }

    public static func scopes(for agent: Agent) -> [ProviderSetupScope] { allCases.filter { $0.applies(to: agent) } }

    var ownershipName: String {
        switch self {
        case .lifecycle: "ownership-v1.json"
        case .claudeQuota: "quota-ownership-v1.json"
        case .claudeActions: "actions-ownership-v1.json"
        }
    }

    var journalName: String {
        switch self {
        case .lifecycle: "pending-v1.json"
        case .claudeQuota: "quota-pending-v1.json"
        case .claudeActions: "actions-pending-v1.json"
        }
    }
}

public struct ProviderSetupContext: Sendable {
    public let agent: Agent
    public let scope: ProviderSetupScope
    public let configurationDirectory: URL
    public let ownershipDirectory: URL
    public let helperURL: URL
    public let executableURL: URL?

    public init(configurationDirectory: URL, ownershipDirectory: URL, helperURL: URL, executableURL: URL?, agent: Agent = .codex, scope: ProviderSetupScope = .lifecycle) {
        self.scope = scope
        self.agent = agent
        self.configurationDirectory = configurationDirectory
        self.ownershipDirectory = ownershipDirectory
        self.helperURL = helperURL
        self.executableURL = executableURL
    }
}

/// One transaction implementation, with provider identity fixed for its complete recovery lifetime.
struct ProviderHookTransaction {
    let agent: Agent
    let scope: ProviderSetupScope
    private var ownershipName: String { scope.ownershipName }
    private var journalName: String { scope.journalName }
    private var configurationName: String { ProviderHookPolicy.configurationName(agent) }

    init(agent: Agent, scope: ProviderSetupScope = .lifecycle) {
        self.agent = agent
        self.scope = scope
    }

    func run(_ operation: ProviderSetupOperation, context: ProviderSetupContext,
             support: HookSetupSupport) throws -> ProviderSetupChange {
        try Task.checkCancellation()
        guard context.agent == agent, context.scope == scope, scope.applies(to: agent) else { throw ProviderSetupFailure.ownershipConflict }
        if operation == .remove, !(try HookFileDirectory.exists(context.configurationDirectory)) {
            if try HookFileDirectory.exists(context.ownershipDirectory) {
                let records = try HookFileDirectory(context.ownershipDirectory, privateDirectory: true)
                guard try records.read(ownershipName, privateFile: true).data == nil,
                      try records.read(journalName, privateFile: true).data == nil else { throw ProviderSetupFailure.ownershipConflict }
            }
            return .unchanged
        }
        let configuration = try HookFileDirectory(context.configurationDirectory, create: operation == .connect)
        // Remove without an owned record requires no new directories or lock files.
        if operation == .remove, !(try HookFileDirectory.exists(context.ownershipDirectory)) {
            let current = try configuration.read(configurationName)
            let target = target(configuration, helper: context.helperURL.path)
            guard case .unchanged = remove(configuration: current.data, ownership: nil, target: target) else {
                throw ProviderSetupFailure.ownershipConflict
            }
            return .unchanged
        }
        let records = try HookFileDirectory(context.ownershipDirectory, create: operation == .connect, privateDirectory: true)
        let lock = try records.lock()
        defer {
            _ = flock(lock, LOCK_UN)
            close(lock)
        }
        // Every scope of one agent edits the same configuration file, so finish their interrupted saves first.
        for otherScope in ProviderSetupScope.scopes(for: agent) where otherScope != scope {
            try ProviderHookTransaction(agent: agent, scope: otherScope).recover(configuration: configuration, records: records)
        }
        try recover(configuration: configuration, records: records)
        try Task.checkCancellation()
        let previous = try configuration.read(configurationName)
        let previousOwner = try records.read(ownershipName, privateFile: true)
        let setupTarget: HookSetupTarget
        let plan: HookSetupPlan
        if operation == .connect {
            try Self.validateHelper(context.helperURL)
            setupTarget = target(configuration, helper: context.helperURL.path)
            let installationID: UUID
            if let owner = previousOwner.data {
                installationID = try validateOwner(owner, target: setupTarget.checking(try HookSetupTarget.recorded(in: owner)))
            } else {
                installationID = UUID()
            }
            plan = makePlan(HookSetupInput(agent: agent, configuration: previous.data,
                ownership: previousOwner.data, target: setupTarget, support: support, installationID: installationID))
        } else {
            if let bytes = previousOwner.data {
                _ = try HookConfigurationJSON(data: bytes)
                let owner = try JSONDecoder().decode(HookOwnershipHeader.self, from: bytes)
                setupTarget = target(configuration, helper: owner.target.helperPath)
            } else {
                setupTarget = target(configuration, helper: context.helperURL.path)
            }
            plan = remove(configuration: previous.data, ownership: previousOwner.data, target: setupTarget)
        }
        let candidate: Data
        let nextOwnership: Data?
        switch plan {
        case .unchanged:
            return .unchanged
        case .update(let hooks, let owner):
            candidate = hooks
            nextOwnership = operation == .remove ? nil : owner
        case .conflict:
            throw ProviderSetupFailure.ownershipConflict
        case .unavailable(let failure):
            switch failure {
            case .unverifiedVersion, .unsupportedVersion: throw ProviderSetupFailure.unqualifiedVersion
            case .hooksDisabled: throw ProviderSetupFailure.hooksDisabled
            case .helperUnavailable: throw ProviderSetupFailure.helperUnavailable
            case .unsafeTarget: throw ProviderSetupFailure.unsafePath
            case .resourceLimit: throw ProviderSetupFailure.resourceLimit
            case .unsupportedShape, .ownershipConflict, .malformedConfiguration, .unsupportedProvider:
                throw ProviderSetupFailure.ownershipConflict
            }
        }
        guard candidate != previous.data || nextOwnership != previousOwner.data else { return .unchanged }
        // Empty configuration means delete the file, which only an owned removal of a whole-file agent may ask for.
        let deletes = candidate.isEmpty
        guard !deletes || (operation == .remove && Self.ownsWholeFile(agent) && previous.data != nil) else {
            throw ProviderSetupFailure.ownershipConflict
        }
        let transactionID = UUID()
        let temporaryName = ".notch-pet-\(transactionID.uuidString).tmp"
        let prepared = deletes ? nil
            : try configuration.prepare(candidate, name: temporaryName, preserving: previous, originalName: configurationName)
        var journalPublished = false
        defer {
            // Once intent is durable, only recovery may remove this transaction's candidate.
            if let prepared, !journalPublished {
                configuration.discardTemporary(temporaryName, expected: prepared)
            } else if let prepared, let intent = try? records.read(journalName, privateFile: true), intent.data == nil {
                configuration.discardTemporary(temporaryName, expected: prepared)
            }
        }
        let journal = HookJournal(version: 1, operation: operation, transactionID: transactionID,
            target: setupTarget, previousConfiguration: previous.digest,
            candidateConfiguration: HookFileSnapshot.hash(candidate), previousOwnership: previousOwner.data,
            previousOwnershipDigest: previousOwner.digest, nextOwnership: nextOwnership,
            nextOwnershipDigest: nextOwnership.map(HookFileSnapshot.hash), temporaryName: temporaryName)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let journalData = try encoder.encode(journal)
        guard journalData.count <= HookFileDirectory.byteLimit else { throw ProviderSetupFailure.resourceLimit }
        try configuration.recheckIdentity()
        try records.recheckIdentity()
        guard previous.same(as: try configuration.read(configurationName)),
              previousOwner.same(as: try records.read(ownershipName, privateFile: true)),
              try records.read(journalName, privateFile: true).data == nil else { throw ProviderSetupFailure.changed }
        try Task.checkCancellation()
        // From this point cancellation cannot interrupt durable finalization. The UI can stop observing.
        // Mark before publication: a directory-sync failure can leave a published journal.
        journalPublished = true
        try records.replace(journalData, name: journalName)
        guard previous.same(as: try configuration.read(configurationName)),
              previousOwner.same(as: try records.read(ownershipName, privateFile: true)) else { throw ProviderSetupFailure.changed }
        if let prepared {
            guard try configuration.read(temporaryName).data == candidate else { throw ProviderSetupFailure.changed }
            try configuration.publish(temporaryName, as: configurationName, expected: prepared)
        } else {
            try configuration.remove(configurationName)
        }
        try finalize(journal, configuration: configuration, records: records)
        return operation == .connect ? .installed : .removed
    }

    private func makePlan(_ input: HookSetupInput) -> HookSetupPlan {
        ProviderSetupPlanners.plan(input, scope: scope)
    }

    private func remove(configuration: Data?, ownership: Data?, target: HookSetupTarget) -> HookSetupPlan {
        ProviderSetupPlanners.remove(configuration: configuration, ownership: ownership, target: target, agent: agent, scope: scope)
    }

    func validateOwner(_ data: Data, target: HookSetupTarget) throws -> UUID {
        try ProviderSetupPlanners.validatedOwner(data, target: target, agent: agent, scope: scope)
    }

    private func verifyInstalled(_ configuration: Data, ownership: Data, target: HookSetupTarget) throws {
        try ProviderSetupPlanners.verifyInstalled(configuration, ownership: ownership, target: target, agent: agent, scope: scope)
    }

    func target(_ directory: HookFileDirectory, helper: String) -> HookSetupTarget {
        HookSetupTarget(configurationPath: directory.url.appendingPathComponent(configurationName).path,
                        parentDevice: directory.device, parentInode: directory.inode, helperPath: helper)
    }

    static func validateHelper(_ url: URL) throws {
        guard url.isFileURL else { throw ProviderSetupFailure.helperUnavailable }
        let directory = try HookFileDirectory(url.deletingLastPathComponent(), allowRootOwner: true)
        var info = stat()
        guard fstatat(directory.descriptor, url.lastPathComponent, &info, AT_SYMLINK_NOFOLLOW) == 0,
              info.st_mode & S_IFMT == S_IFREG, info.st_mode & 0o111 != 0,
              info.st_mode & 0o022 == 0, info.st_uid == getuid() || info.st_uid == 0 else {
            throw ProviderSetupFailure.helperUnavailable
        }
    }

    private func recover(configuration: HookFileDirectory, records: HookFileDirectory) throws {
        guard let data = try records.read(journalName, privateFile: true).data else {
            // Without durable intent a temporary basename alone proves no ownership.
            // Leave crash-orphaned storage inert; never adopt it as a configuration.
            return
        }
        do {
            let journal = try readJournal(data, configuration: configuration)
            let current = try configuration.read(configurationName)
            let owner = try records.read(ownershipName, privateFile: true)
            if current.digest == journal.previousConfiguration, owner.data == journal.previousOwnership {
                try cleanCandidate(journal, configuration: configuration)
                try records.remove(journalName)
                return
            }
            guard isCandidate(current, journal),
                  owner.data == journal.previousOwnership || owner.data == journal.nextOwnership else {
                throw ProviderSetupFailure.recoveryRequired
            }
            try finalize(journal, configuration: configuration, records: records)
        } catch {
            throw ProviderSetupFailure.recoveryRequired
        }
    }

    private func finalize(_ journal: HookJournal, configuration: HookFileDirectory,
                                 records: HookFileDirectory) throws {
        try configuration.recheckIdentity()
        try records.recheckIdentity()
        let current = try configuration.read(configurationName)
        guard isCandidate(current, journal) else { throw ProviderSetupFailure.recoveryRequired }
        if let hooks = current.data, let next = journal.nextOwnership {
            try verifyInstalled(hooks, ownership: next, target: journal.target)
        } else if let hooks = current.data {
            // No recognizable old helper invocation may survive a completed owned removal.
            guard case .unchanged = remove(configuration: hooks, ownership: nil, target: journal.target) else {
                throw ProviderSetupFailure.recoveryRequired
            }
        }
        let owner = try records.read(ownershipName, privateFile: true)
        guard owner.data == journal.previousOwnership || owner.data == journal.nextOwnership else {
            throw ProviderSetupFailure.recoveryRequired
        }
        if current.data != nil { try configuration.synchronizeFile(configurationName, expected: current) }
        try HookFileDirectory.synchronize(configuration.descriptor)
        if owner.data != journal.nextOwnership {
            if let next = journal.nextOwnership { try records.replace(next, name: ownershipName) }
            else if owner.data != nil { try records.remove(ownershipName) }
        }
        guard (try configuration.read(configurationName)).same(as: current),
              try records.read(ownershipName, privateFile: true).data == journal.nextOwnership else {
            throw ProviderSetupFailure.recoveryRequired
        }
        let finalOwner = try records.read(ownershipName, privateFile: true)
        if finalOwner.data != nil { try records.synchronizeFile(ownershipName, expected: finalOwner) }
        try HookFileDirectory.synchronize(records.descriptor)
        try cleanCandidate(journal, configuration: configuration)
        try records.remove(journalName)
    }

    private func cleanCandidate(_ journal: HookJournal, configuration: HookFileDirectory) throws {
        let snapshot = try configuration.read(journal.temporaryName)
        guard snapshot.data != nil else { return }
        guard snapshot.digest == journal.candidateConfiguration else { throw ProviderSetupFailure.recoveryRequired }
        try configuration.remove(journal.temporaryName)
    }

}
