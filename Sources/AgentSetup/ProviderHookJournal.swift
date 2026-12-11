import EventBridge
import Foundation

/// The durable intent of one configuration change. Recovery finishes or rolls back a change from this record alone.
struct HookJournal: Codable {
    let version: Int
    let operation: ProviderSetupOperation
    let transactionID: UUID
    let target: HookSetupTarget
    let previousConfiguration: String?
    let candidateConfiguration: String
    let previousOwnership: Data?
    let previousOwnershipDigest: String?
    let nextOwnership: Data?
    let nextOwnershipDigest: String?
    let temporaryName: String
}

extension ProviderHookTransaction {
    /// OpenCode's whole file is Bunlet's, so removing its setup deletes the file instead of editing it (decision 0048).
    static func ownsWholeFile(_ agent: Agent) -> Bool { agent == .opencode }

    /// A removal that deletes the file journals the digest of empty data. Only an absent file completes it.
    func isCandidate(_ snapshot: HookFileSnapshot, _ journal: HookJournal) -> Bool {
        if journal.operation == .remove, Self.ownsWholeFile(agent), journal.candidateConfiguration == HookFileSnapshot.hash(Data()) {
            return snapshot.data == nil
        }
        return snapshot.digest == journal.candidateConfiguration
    }

    func readJournal(_ data: Data, configuration: HookFileDirectory) throws -> HookJournal {
        let document = try HookConfigurationJSON(data: data)
        let allowed = ["version", "operation", "transactionID", "target", "previousConfiguration",
                       "candidateConfiguration", "previousOwnership", "previousOwnershipDigest",
                       "nextOwnership", "nextOwnershipDigest", "temporaryName"]
        // Codable omits absent optional members; unknown members remain conflicts.
        guard Set(document.members(at: []) ?? []).isSubset(of: Set(allowed.map(JSONPathComponent.key))) else {
            throw ProviderSetupFailure.recoveryRequired
        }
        let journal = try JSONDecoder().decode(HookJournal.self, from: data)
        guard document.rawValue(at: [.key("version")]) == Data("1".utf8),
              Set(document.members(at: [.key("target")]) ?? []) == Set(["configurationPath", "parentDevice", "parentInode", "helperPath"].map(JSONPathComponent.key)),
              journal.version == 1,
              journal.target.sameLocation(as: target(configuration, helper: journal.target.helperPath)),
              journal.temporaryName == ".notch-pet-\(journal.transactionID.uuidString).tmp",
              journal.previousOwnership.map(HookFileSnapshot.hash) == journal.previousOwnershipDigest,
              journal.nextOwnership.map(HookFileSnapshot.hash) == journal.nextOwnershipDigest,
              validDigest(journal.candidateConfiguration),
              (journal.previousConfiguration.map { validDigest($0) } ?? true),
              journal.previousConfiguration != journal.candidateConfiguration else {
            throw ProviderSetupFailure.recoveryRequired
        }
        if let previous = journal.previousOwnership {
            // A connect that moved entries to the launcher replaced a record that names the app's own helper.
            _ = try validateOwner(previous, target: journal.target.checking(try HookSetupTarget.recorded(in: previous)))
        }
        switch journal.operation {
        case .connect:
            guard let owner = journal.nextOwnership else { throw ProviderSetupFailure.recoveryRequired }
            _ = try validateOwner(owner, target: journal.target)
        case .remove:
            guard let owner = journal.previousOwnership, journal.nextOwnership == nil else {
                throw ProviderSetupFailure.recoveryRequired
            }
            _ = try validateOwner(owner, target: journal.target)
        }
        return journal
    }

    func validDigest(_ value: String) -> Bool {
        value.count == 64 && value.utf8.allSatisfy { (48...57).contains($0) || (97...102).contains($0) }
    }
}
