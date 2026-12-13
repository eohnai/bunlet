import EventBridge
import Foundation
import Testing
@testable import AgentSetup

struct AntigravitySetupTests {
    private let target = HookSetupTarget(
        configurationPath: "/tmp/home/.gemini/config/hooks.json",
        parentDevice: 1,
        parentInode: 2,
        helperPath: "/Users/test/Library/Application Support/NotchPet/Launchers/NotchPetHook"
    )
    private let support = HookSetupSupport.documented(version: "2.39.0", helperAvailable: true)

    @Test func plannerInstallsVerifiesAndRemovesPreservingSiblingHooks() throws {
        let existing = Data("""
        {
          "lint-checker": {
            "PreToolUse": [
              {
                "matcher": "run_command",
                "hooks": [
                  { "type": "command", "command": "./scripts/check.sh", "timeout": 10 }
                ]
              }
            ],
            "PostToolUse": [
              {
                "matcher": "run_command",
                "hooks": [
                  { "type": "command", "command": "./scripts/lint.sh", "timeout": 10 }
                ]
              }
            ]
          }
        }
        """.utf8)
        let installID = UUID()
        let plan = AntigravityHookPlanner.plan(HookSetupInput(
            agent: .antigravity, configuration: existing, ownership: nil,
            target: target, support: support, installationID: installID
        ))
        guard case .update(let installed, let ownership) = plan else {
            Issue.record("Expected install update, got \(plan)")
            return
        }
        let parsed = try JSONSerialization.jsonObject(with: installed) as? [String: Any]
        let bunletHook = parsed?["bunlet"] as? [String: Any]
        #expect(bunletHook?["PreToolUse"] == nil)
        #expect(Set(bunletHook?.keys.map { $0 } ?? []) == ["SessionStart", "PreInvocation", "PostToolUse", "Stop"])

        let repeated = AntigravityHookPlanner.plan(HookSetupInput(
            agent: .antigravity, configuration: installed, ownership: ownership,
            target: target, support: support, installationID: installID
        ))
        #expect(repeated == .unchanged)

        let removed = AntigravityHookPlanner.remove(configuration: installed, ownership: ownership, target: target)
        guard case .update(let restored, let clearedOwnership) = removed else {
            Issue.record("Expected removal update, got \(removed)")
            return
        }
        #expect(clearedOwnership.isEmpty)
        #expect(String(decoding: restored, as: UTF8.self).contains("\"lint-checker\""))
        #expect(!String(decoding: restored, as: UTF8.self).contains("\"bunlet\""))
    }

    @Test func plannerMigratesFromAppBundleHelperToFixedLauncher() {
        let appTarget = HookSetupTarget(
            configurationPath: target.configurationPath,
            parentDevice: 1,
            parentInode: 2,
            helperPath: "/Applications/Bunlet.app/Contents/MacOS/NotchPetHook"
        )
        let installID = UUID()
        let initial = AntigravityHookPlanner.plan(HookSetupInput(
            agent: .antigravity, configuration: nil, ownership: nil,
            target: appTarget, support: support, installationID: installID
        ))
        guard case .update(let oldConfig, let oldOwnership) = initial else {
            Issue.record("Expected initial install")
            return
        }
        let migrated = AntigravityHookPlanner.plan(HookSetupInput(
            agent: .antigravity, configuration: oldConfig, ownership: oldOwnership,
            target: target, support: support, installationID: installID
        ))
        guard case .update(let newConfig, _) = migrated else {
            Issue.record("Expected migration to fixed launcher, got \(migrated)")
            return
        }
        #expect(String(decoding: newConfig, as: UTF8.self).contains("NotchPet/Launchers/NotchPetHook"))
    }

    @Test func plannerMigratesAndRemovesLegacyPreToolUseInstall() throws {
        let installID = UUID()
        let legacyGroups = try AntigravityHookPlanner.definitions(target.helperPath, includeLegacyPreToolUse: true)
        let legacyPayload = try #require(legacyGroups[AntigravityHookPlanner.hookKey])
        let legacyConfig = Data("{\"bunlet\":\(String(decoding: legacyPayload, as: UTF8.self))}".utf8)
        let legacyOwner = try JSONEncoder().encode(HookSetupOwnership(
            version: 1, agent: .antigravity, installationID: installID, target: target, groups: legacyGroups,
            createdConfiguration: true, createdHooksContainer: false, createdEvents: [AntigravityHookPlanner.hookKey]
        ))

        let migrated = AntigravityHookPlanner.plan(HookSetupInput(
            agent: .antigravity, configuration: legacyConfig, ownership: legacyOwner,
            target: target, support: support, installationID: installID
        ))
        guard case .update(let repairedConfig, let repairedOwnership) = migrated else {
            Issue.record("Expected legacy PreToolUse install to migrate, got \(migrated)")
            return
        }
        #expect(!String(decoding: repairedConfig, as: UTF8.self).contains("PreToolUse"))
        #expect(AntigravityHookPlanner.plan(HookSetupInput(
            agent: .antigravity, configuration: repairedConfig, ownership: repairedOwnership,
            target: target, support: support, installationID: installID
        )) == .unchanged)

        let removed = AntigravityHookPlanner.remove(configuration: legacyConfig, ownership: legacyOwner, target: target)
        guard case .update(let cleaned, let cleared) = removed else {
            Issue.record("Expected legacy install removal to succeed, got \(removed)")
            return
        }
        #expect(cleared.isEmpty)
        #expect(!String(decoding: cleaned, as: UTF8.self).contains("\"bunlet\""))
    }

    @Test func plannerRejectsUnownedBunletKeyOrHelperCollision() {
        let existingKey = Data("""
        { "bunlet": { "Stop": [{ "type": "command", "command": "./custom.sh" }] } }
        """.utf8)
        let keyPlan = AntigravityHookPlanner.plan(HookSetupInput(
            agent: .antigravity, configuration: existingKey, ownership: nil,
            target: target, support: support, installationID: UUID()
        ))
        #expect(keyPlan == .conflict(.ownershipConflict))

        let lookalike = Data("""
        { "other": { "Stop": [{ "type": "command", "command": "/tmp/NotchPetHook --agent antigravity" }] } }
        """.utf8)
        let lookalikePlan = AntigravityHookPlanner.plan(HookSetupInput(
            agent: .antigravity, configuration: lookalike, ownership: nil,
            target: target, support: support, installationID: UUID()
        ))
        #expect(lookalikePlan == .conflict(.ownershipConflict))
    }

    @Test func pathLocatorFindsCLIBeforeDesktopBundleAndFallsBackToApp() {
        let home = URL(fileURLWithPath: "/tmp/fake-home", isDirectory: true)
        let cliPath = "/tmp/fake-home/.gemini/antigravity/bin/agy"
        let appURL = URL(fileURLWithPath: "/Applications/Antigravity.app", isDirectory: true)

        let cliResult = AgentPathLocator.executable(
            agent: .antigravity, policy: .health, searchPath: "/usr/bin", homeDirectory: home,
            isExecutable: { $0 == cliPath }, listDirectory: { _ in [] },
            desktopApplication: { $0 == "com.google.antigravity" ? appURL : nil }
        )
        #expect(cliResult == .found(URL(fileURLWithPath: cliPath)))

        let appResult = AgentPathLocator.executable(
            agent: .antigravity, policy: .health, searchPath: "/usr/bin", homeDirectory: home,
            isExecutable: { $0 == "/Applications/Antigravity.app/Contents/MacOS/Antigravity" },
            listDirectory: { _ in [] },
            desktopApplication: { $0 == "com.google.antigravity" ? appURL : nil }
        )
        #expect(appResult == .found(appURL))
    }

    @Test func setupServiceConnectsChecksAndRemovesWithAppBundleOnly() async throws {
        let root = URL(fileURLWithPath: "/private/tmp/bunlet-ag-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false,
                                               attributes: [.posixPermissions: 0o700])
        defer { try? FileManager.default.removeItem(at: root) }

        let appURL = root.appendingPathComponent("Antigravity.app", isDirectory: true)
        let contents = appURL.appendingPathComponent("Contents", isDirectory: true)
        try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
        let plist = """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0"><dict>
            <key>CFBundleIdentifier</key><string>com.google.antigravity</string>
            <key>CFBundleShortVersionString</key><string>2.39.0</string>
        </dict></plist>
        """
        try Data(plist.utf8).write(to: contents.appendingPathComponent("Info.plist"))

        let helperURL = root.appendingPathComponent("NotchPetHook")
        try Data("#!/bin/sh\nexit 0\n".utf8).write(to: helperURL)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: helperURL.path)

        let configDir = root.appendingPathComponent(".gemini/config", isDirectory: true)
        let ownershipDir = root.appendingPathComponent("ownership", isDirectory: true)
        let context = ProviderSetupContext(
            configurationDirectory: configDir, ownershipDirectory: ownershipDir,
            helperURL: helperURL, executableURL: appURL, agent: .antigravity
        )
        let service = ProviderSetupService()

        let before = await service.check(context)
        #expect(before.health.version == .reported("2.39.0"))
        #expect(before.health.configuration == .missing)
        #expect(before.ownership == .notOwned)
        #expect(before.installationUnavailable == nil)

        let connected = try await service.executeAndInspect(.connect, context: context)
        #expect(connected.change == .installed)
        #expect(connected.inspection.ownership == .owned)
        #expect(connected.inspection.health.configuration == .recognizedShape(eventCount: 4, commandCount: 4))

        let removed = try await service.executeAndInspect(.remove, context: context)
        #expect(removed.change == .removed)
        #expect(removed.inspection.ownership == .notOwned)
    }
}
