import CryptoKit
import EventBridge
import Foundation
import Testing
@testable import AgentSetup

/// Connect writes one file and Remove deletes it, through the same journaled transaction as every other agent.
@Suite(.serialized)
struct OpenCodeSetupServiceTests {
    private struct Fixture {
        let root = URL(fileURLWithPath: "/private/tmp/bunlet-opencode-\(UUID().uuidString)", isDirectory: true)
        var plugins: URL { root.appendingPathComponent("config/opencode/plugins", isDirectory: true) }
        var plugin: URL { plugins.appendingPathComponent("bunlet.js") }
        var records: URL { root.appendingPathComponent("ownership", isDirectory: true) }
        let service = ProviderSetupService()

        init() throws {
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false,
                                                   attributes: [.posixPermissions: 0o700])
            let executable = root.appendingPathComponent("opencode")
            try "#!/bin/sh\n[ \"$1\" = --version ] || exit 1\necho 1.4.2\n".write(to: executable, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: executable.path)
            try FileManager.default.copyItem(at: executable, to: root.appendingPathComponent("NotchPetHook"))
        }

        var context: ProviderSetupContext {
            ProviderSetupContext(configurationDirectory: plugins, ownershipDirectory: records,
                                 helperURL: root.appendingPathComponent("NotchPetHook"),
                                 executableURL: root.appendingPathComponent("opencode"), agent: .opencode)
        }
    }

    @Test func connectCreatesThePluginAndRemoveDeletesIt() async throws {
        let fixture = try Fixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let connected = try await fixture.service.executeAndInspect(.connect, context: fixture.context)
        #expect(connected.change == .installed)
        #expect(connected.inspection.ownership == .owned)
        #expect(connected.inspection.health.configuration == .recognizedShape(eventCount: 10, commandCount: 1))
        let script = try Data(contentsOf: fixture.plugin)
        #expect(String(decoding: script, as: UTF8.self).contains(fixture.context.helperURL.path))
        #expect(try await fixture.service.execute(.connect, context: fixture.context) == .unchanged)

        #expect(try await fixture.service.execute(.remove, context: fixture.context) == .removed)
        #expect(!FileManager.default.fileExists(atPath: fixture.plugin.path))
        #expect(await fixture.service.check(fixture.context).ownership == .notOwned)
        #expect(try await fixture.service.execute(.remove, context: fixture.context) == .unchanged)
    }

    @Test func anEditedPluginIsLeftInPlace() async throws {
        let fixture = try Fixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        _ = try await fixture.service.execute(.connect, context: fixture.context)
        let edited = try Data(contentsOf: fixture.plugin) + Data("// local note\n".utf8)
        try edited.write(to: fixture.plugin)
        await #expect(throws: ProviderSetupFailure.ownershipConflict) {
            try await fixture.service.execute(.remove, context: fixture.context)
        }
        #expect(try Data(contentsOf: fixture.plugin) == edited)
    }

    @Test func anotherPluginOfTheSameNameBlocksConnect() async throws {
        let fixture = try Fixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        try FileManager.default.createDirectory(at: fixture.plugins, withIntermediateDirectories: true,
                                               attributes: [.posixPermissions: 0o700])
        let foreign = Data("export default { id: \"someone-else\" };\n".utf8)
        try foreign.write(to: fixture.plugin)
        await #expect(throws: ProviderSetupFailure.ownershipConflict) {
            try await fixture.service.execute(.connect, context: fixture.context)
        }
        #expect(try Data(contentsOf: fixture.plugin) == foreign)
    }

    /// A crash after the file was deleted but before the record was cleared finishes the removal on the next run.
    @Test func anInterruptedRemovalFinishesFromItsJournal() async throws {
        let fixture = try Fixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        _ = try await fixture.service.execute(.connect, context: fixture.context)
        let script = try Data(contentsOf: fixture.plugin)
        let ownershipFile = fixture.records.appendingPathComponent("ownership-v1.json")
        let ownership = try Data(contentsOf: ownershipFile)
        let owner = try JSONDecoder().decode(HookSetupOwnership.self, from: ownership)
        let digest = { (data: Data) in SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined() }
        let transaction = UUID()
        let journal = HookJournal(version: 1, operation: .remove, transactionID: transaction, target: owner.target,
                                  previousConfiguration: digest(script), candidateConfiguration: digest(Data()),
                                  previousOwnership: ownership, previousOwnershipDigest: digest(ownership),
                                  nextOwnership: nil, nextOwnershipDigest: nil,
                                  temporaryName: ".notch-pet-\(transaction.uuidString).tmp")
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let pending = fixture.records.appendingPathComponent("pending-v1.json")
        try encoder.encode(journal).write(to: pending)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: pending.path)
        try FileManager.default.removeItem(at: fixture.plugin)
        #expect(await fixture.service.check(fixture.context).ownership == .recoveryRequired)

        #expect(try await fixture.service.execute(.remove, context: fixture.context) == .unchanged)
        #expect(!FileManager.default.fileExists(atPath: pending.path))
        #expect(!FileManager.default.fileExists(atPath: ownershipFile.path))
    }
}
