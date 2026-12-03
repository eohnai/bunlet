import EventBridge
import Darwin
import Foundation
import Testing
@testable import Integration

@Suite(.serialized)
struct ProviderSetupServiceTests {
    @Test(arguments: [Agent.codex, .claude])
    func connectsAndRemovesHooksFromCleanDesktopConfiguration(agent: Agent) async throws {
        let root = URL(fileURLWithPath: "/private/tmp/bunlet-desktop-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false,
                                               attributes: [.posixPermissions: 0o700])
        defer { try? FileManager.default.removeItem(at: root) }
        let executable = root.appendingPathComponent("agent")
        let version = agent == .codex ? "codex-cli 0.169.0-alpha.11.1" : "2.1.325 (Claude Code)"
        try "#!/bin/sh\n[ \"$1\" = --version ] || exit 1\nprintf '%s\\n' '\(version)'\n".write(to: executable, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: executable.path)
        let helper = root.appendingPathComponent("NotchPetHook")
        try FileManager.default.copyItem(at: executable, to: helper)
        let configuration = root.appendingPathComponent("configuration", isDirectory: true)
        try FileManager.default.createDirectory(at: configuration, withIntermediateDirectories: false,
                                               attributes: [.posixPermissions: 0o700])
        let configFile = configuration.appendingPathComponent(agent.hookConfigurationName)
        let original = Data(#"{"hooks":{"Stop":[{"hooks":[{"type":"command","command":"/usr/bin/true"}]}]}}"#.utf8)
        try original.write(to: configFile)
        let context = ProviderSetupContext(configurationDirectory: configuration,
            ownershipDirectory: root.appendingPathComponent("ownership"), helperURL: helper,
            executableURL: executable, agent: agent)
        let service = ProviderSetupService()
        let connected = try await service.executeAndInspect(.connect, context: context)
        #expect(connected.inspection.ownership == .owned)
        let installed = try Data(contentsOf: configFile)
        #expect(String(decoding: installed, as: UTF8.self).contains("/usr/bin/true"))
        #expect(try await service.execute(.connect, context: context) == .unchanged)
        #expect(try Data(contentsOf: configFile) == installed)
        _ = try await service.execute(.remove, context: context)
        #expect(try Data(contentsOf: configFile) == original)

        // Unknown user metadata must still block transactions.
        let attribute = "org.example.bunlet.test"
        let value: [UInt8] = [1]
        try #require(setxattr(configFile.path, attribute, value, value.count, 0, 0) == 0)
        await #expect(throws: ProviderSetupFailure.unsafeMetadata) {
            try await service.execute(.connect, context: context)
        }
        #expect(try Data(contentsOf: configFile) == original)
    }

    /// macOS can number a disk differently after a restart. The folder is the same, so its record must still match.
    @Test(arguments: [Agent.codex, .claude])
    func aRecordStillMatchesAfterARestartRenumbersTheDisk(agent: Agent) async throws {
        let root = URL(fileURLWithPath: "/private/tmp/bunlet-renumbered-\(UUID().uuidString)", isDirectory: true)
        let configuration = root.appendingPathComponent("configuration", isDirectory: true)
        for folder in [root, configuration] {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false,
                                                   attributes: [.posixPermissions: 0o700])
        }
        defer { try? FileManager.default.removeItem(at: root) }
        let executable = root.appendingPathComponent("agent")
        let version = agent == .codex ? "codex-cli 0.169.0-alpha.11.1" : "2.1.325 (Claude Code)"
        try "#!/bin/sh\n[ \"$1\" = --version ] || exit 1\nprintf '%s\\n' '\(version)'\n".write(to: executable, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: executable.path)
        let helper = root.appendingPathComponent("NotchPetHook")
        try FileManager.default.copyItem(at: executable, to: helper)
        let configFile = configuration.appendingPathComponent(agent.hookConfigurationName)
        let original = Data(#"{"hooks":{"Stop":[{"hooks":[{"type":"command","command":"/usr/bin/true"}]}]}}"#.utf8)
        try original.write(to: configFile)
        let context = ProviderSetupContext(configurationDirectory: configuration,
            ownershipDirectory: root.appendingPathComponent("ownership"), helperURL: helper,
            executableURL: executable, agent: agent)
        let service = ProviderSetupService()
        _ = try await service.execute(.connect, context: context)
        let installed = try Data(contentsOf: configFile)

        let record = context.ownershipDirectory.appendingPathComponent(ProviderSetupScope.lifecycle.ownershipName)
        let saved = try JSONDecoder().decode(HookSetupOwnership.self, from: Data(contentsOf: record))
        func rewrite(device: UInt64, inode: UInt64) throws {
            let target = HookSetupTarget(configurationPath: saved.target.configurationPath, parentDevice: device,
                                         parentInode: inode, helperPath: saved.target.helperPath)
            try JSONEncoder().encode(HookSetupOwnership(version: saved.version, agent: saved.agent,
                installationID: saved.installationID, target: target, groups: saved.groups,
                createdConfiguration: saved.createdConfiguration, createdHooksContainer: saved.createdHooksContainer,
                createdEvents: saved.createdEvents)).write(to: record)
        }

        // A different folder at the same path is still not Bunlet's.
        try rewrite(device: saved.target.parentDevice, inode: saved.target.parentInode + 1)
        #expect(await service.check(context).ownership == .conflict)
        await #expect(throws: ProviderSetupFailure.ownershipConflict) {
            try await service.execute(.remove, context: context)
        }
        #expect(try Data(contentsOf: configFile) == installed)

        try rewrite(device: saved.target.parentDevice + 1, inode: saved.target.parentInode)
        #expect(await service.check(context).ownership == .owned)
        #expect(try await service.execute(.connect, context: context) == .unchanged)
        _ = try await service.execute(.remove, context: context)
        #expect(try Data(contentsOf: configFile) == original)
    }

    /// Hooks written by a Bunlet version that named the helper inside the app (decision 0043).
    private struct AppHooks {
        static let original = Data(#"{"hooks":{"Stop":[{"hooks":[{"type":"command","command":"/usr/bin/true"}]}]}}"#.utf8)
        let root = URL(fileURLWithPath: "/private/tmp/bunlet-move-\(UUID().uuidString)", isDirectory: true)
        let agent: Agent
        let service = ProviderSetupService()
        var configFile: URL { root.appendingPathComponent("configuration").appendingPathComponent(agent.hookConfigurationName) }

        init(agent: Agent) throws {
            self.agent = agent
            for folder in [root, root.appendingPathComponent("configuration")] {
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false,
                                                       attributes: [.posixPermissions: 0o700])
            }
            let version = agent == .codex ? "codex-cli 0.169.0-alpha.11.1" : "2.1.325 (Claude Code)"
            try "#!/bin/sh\n[ \"$1\" = --version ] || exit 1\nprintf '%s\\n' '\(version)'\n"
                .write(to: root.appendingPathComponent("agent"), atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: root.appendingPathComponent("agent").path)
            try Self.original.write(to: configFile)
        }

        /// A fictional copy of Bunlet with a lifecycle helper.
        func app(_ name: String) throws -> URL {
            let helpers = root.appendingPathComponent("\(name).app/Contents/MacOS", isDirectory: true)
            try FileManager.default.createDirectory(at: helpers, withIntermediateDirectories: true)
            for helper in HookLaunchers.helperNames {
                try FileManager.default.copyItem(at: root.appendingPathComponent("agent"), to: helpers.appendingPathComponent(helper))
            }
            return helpers.appendingPathComponent("NotchPetHook")
        }

        func launcher(for app: URL) throws -> URL {
            let folder = root.appendingPathComponent("Launchers", isDirectory: true)
            try HookLaunchers.install(in: folder, helpers: app.deletingLastPathComponent())
            return folder.appendingPathComponent("NotchPetHook")
        }

        func context(_ helper: URL) -> ProviderSetupContext {
            ProviderSetupContext(configurationDirectory: root.appendingPathComponent("configuration"),
                ownershipDirectory: root.appendingPathComponent("ownership"), helperURL: helper,
                executableURL: root.appendingPathComponent("agent"), agent: agent)
        }
    }

    @Test(arguments: [Agent.codex, .claude])
    func hooksThatRunTheAppsHelperMoveToTheLauncher(agent: Agent) async throws {
        let setup = try AppHooks(agent: agent)
        defer { try? FileManager.default.removeItem(at: setup.root) }
        let app = try setup.app("Installed")
        _ = try await setup.service.execute(.connect, context: setup.context(app))

        let launcher = try setup.launcher(for: app)
        let moved = setup.context(launcher)
        #expect(await setup.service.check(moved).ownership == .owned)
        #expect(try await setup.service.execute(.connect, context: moved) == .installed)
        let installed = try String(contentsOf: setup.configFile, encoding: .utf8)
        #expect(installed.contains(launcher.path))
        #expect(!installed.contains(app.path))
        #expect(installed.contains("/usr/bin/true"))
        #expect(try await setup.service.execute(.connect, context: moved) == .unchanged)

        // Another copy of Bunlet starting changes the launcher only, never the agent's configuration.
        _ = try setup.launcher(for: setup.app("Development"))
        #expect(try await setup.service.execute(.connect, context: moved) == .unchanged)
        #expect(try String(contentsOf: setup.configFile, encoding: .utf8) == installed)

        _ = try await setup.service.execute(.remove, context: moved)
        #expect(try Data(contentsOf: setup.configFile) == AppHooks.original)
    }

    @Test func hooksNeverMoveFromOneAppToAnother() async throws {
        let setup = try AppHooks(agent: .claude)
        defer { try? FileManager.default.removeItem(at: setup.root) }
        _ = try await setup.service.execute(.connect, context: setup.context(setup.app("Installed")))
        let installed = try Data(contentsOf: setup.configFile)
        let other = setup.context(try setup.app("Development"))
        #expect(await setup.service.check(other).ownership == .conflict)
        await #expect(throws: (any Error).self) {
            try await setup.service.execute(.connect, context: other)
        }
        #expect(try Data(contentsOf: setup.configFile) == installed)
    }

    @Test func editedHooksDoNotMove() async throws {
        let setup = try AppHooks(agent: .claude)
        defer { try? FileManager.default.removeItem(at: setup.root) }
        let app = try setup.app("Installed")
        _ = try await setup.service.execute(.connect, context: setup.context(app))
        let edited = try String(contentsOf: setup.configFile, encoding: .utf8)
            .replacingOccurrences(of: "--agent claude\",\"timeout\":3", with: "--agent claude --edited\",\"timeout\":3")
        // Data, not String: String.write adds an encoding attribute that setup refuses as unknown metadata.
        try Data(edited.utf8).write(to: setup.configFile)
        let moved = setup.context(try setup.launcher(for: app))
        #expect(await setup.service.check(moved).ownership == .conflict)
        await #expect(throws: ProviderSetupFailure.ownershipConflict) {
            try await setup.service.execute(.connect, context: moved)
        }
        #expect(try String(contentsOf: setup.configFile, encoding: .utf8) == edited)
    }

    /// A configuration folder in the state that Bunlet left before decision 0041, when it still wrapped the status line.
    private struct OldStatusLine {
        static let original = #"{"theme":"dark","statusLine":{"type":"command","command":"fictional-first-line"}}"#
        let root: URL
        let settings: URL
        let context: ProviderSetupContext
        let service = ProviderSetupService()

        /// The wrapper names a copy of Bunlet that no longer exists, unlike `context`.
        init() throws {
            root = URL(fileURLWithPath: "/private/tmp/bunlet-status-line-\(UUID().uuidString)", isDirectory: true)
            let configuration = root.appendingPathComponent("configuration", isDirectory: true)
            let records = root.appendingPathComponent("ownership", isDirectory: true)
            for folder in [root, configuration, records] {
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false,
                                                       attributes: [.posixPermissions: 0o700])
            }
            settings = configuration.appendingPathComponent(Agent.claude.hookConfigurationName)
            context = ProviderSetupContext(configurationDirectory: configuration, ownershipDirectory: records,
                helperURL: root.appendingPathComponent("NotchPetStatusLine"), executableURL: nil, agent: .claude,
                scope: .claudeQuota)
            let directory = try HookFileDirectory(configuration)
            let target = HookSetupTarget(configurationPath: settings.path, parentDevice: directory.device,
                                         parentInode: directory.inode, helperPath: "/fictional/gone/NotchPetStatusLine")
            let document = try HookConfigurationJSON(data: Data(Self.original.utf8))
            let value = document.rawValue(at: [.key("statusLine")])
            let installed = try ClaudeStatusLinePlanner.installedValue(original: value, target: target)
            try HookGroupEdits.setting(.key("statusLine"), value: installed, in: document).write(to: settings)
            let record = records.appendingPathComponent(ProviderSetupScope.claudeQuota.ownershipName)
            try JSONEncoder().encode(StatusLineOwnership(version: 1, kind: "claudeStatusLine", agent: .claude,
                installationID: UUID(), target: target, original: value, installed: installed)).write(to: record)
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: record.path)
        }
    }

    @Test func anOldStatusLineWrapperIsRemovedEvenWhenItsBunletIsGone() async throws {
        let old = try OldStatusLine()
        defer { try? FileManager.default.removeItem(at: old.root) }
        #expect(await old.service.check(old.context).ownership == .owned)
        #expect(try await old.service.execute(.remove, context: old.context) == .removed)
        #expect(try String(contentsOf: old.settings, encoding: .utf8) == OldStatusLine.original)
        #expect(await old.service.check(old.context).ownership == .notOwned)
    }

    @Test func removingAReplacedWrapperClearsOnlyTheRecord() async throws {
        let old = try OldStatusLine()
        defer { try? FileManager.default.removeItem(at: old.root) }
        // The other app's script may itself call Bunlet's helper. Only the value in the settings decides.
        let replacement = Data(#"{"statusLine":{"type":"command","command":"fictional-other-wrapper"}}"#.utf8)
        try replacement.write(to: old.settings)
        #expect(await old.service.check(old.context).ownership == .replacedOutside)
        #expect(try await old.service.execute(.remove, context: old.context) == .removed)
        #expect(try Data(contentsOf: old.settings) == replacement)
        #expect(await old.service.check(old.context).ownership == .notOwned)
    }

    @Test func anEditedWrapperIsLeftAlone() async throws {
        let old = try OldStatusLine()
        defer { try? FileManager.default.removeItem(at: old.root) }
        let edited = Data(#"{"statusLine":{"type":"command","command":"/elsewhere/NotchPetStatusLine --edited"}}"#.utf8)
        try edited.write(to: old.settings)
        #expect(await old.service.check(old.context).ownership == .conflict)
        await #expect(throws: ProviderSetupFailure.ownershipConflict) {
            try await old.service.execute(.remove, context: old.context)
        }
        #expect(try Data(contentsOf: old.settings) == edited)
    }

    @Test func aStatusLineWrapperIsNeverInstalled() {
        let target = HookSetupTarget(configurationPath: "/fictional/settings.json", parentDevice: 1, parentInode: 1,
                                     helperPath: "/fictional/NotchPetStatusLine")
        let input = HookSetupInput(agent: .claude, configuration: Data("{}".utf8), ownership: nil, target: target,
                                   support: .documented(version: "2.1.332", helperAvailable: true), installationID: UUID())
        #expect(ProviderSetupPlanners.plan(input, scope: .claudeQuota) == .unavailable(.unsupportedProvider))
    }

    /// Older setups still name the helper in Claude's settings, so it must keep running the user's command.
    @Test func theOldHelperRunsTheOriginalCommandAndStopsALoop() throws {
        // The helper is built beside this test bundle: Debug/Tests.xctest/Contents/MacOS/Tests.
        var image = Dl_info()
        try #require(dladdr(#dsohandle, &image) != 0)
        var products = URL(fileURLWithPath: String(cString: try #require(image.dli_fname)))
        for _ in 0..<4 { products.deleteLastPathComponent() }
        let helper = products.appendingPathComponent("NotchPetStatusLine")
        try #require(FileManager.default.isExecutableFile(atPath: helper.path))
        let run = { (arguments: [String]) throws -> (String, Int32) in
            let process = Process()
            let input = Pipe()
            let output = Pipe()
            process.executableURL = helper
            process.arguments = arguments
            process.standardInput = input
            process.standardOutput = output
            try process.run()
            _ = fcntl(input.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1)
            try? input.fileHandleForWriting.write(contentsOf: Data("fictional-input".utf8))
            try input.fileHandleForWriting.close()
            let text = String(decoding: output.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
            process.waitUntilExit()
            return (text, process.terminationStatus)
        }
        #expect(try run(["--command", "cat; exit 3"]) == ("fictional-input", 3))
        #expect(try run([]) == ("", 0))
        // The other app's script runs the helper again, which would run that script again.
        #expect(try run(["--command", "echo once; '\(helper.path)' --command 'echo twice'"]) == ("once\n", 0))
    }

    @Test func postSaveVerificationReadsChangedFilesWithoutRepeatingCLIOrPolicyProbe() async throws {
        // Foundation standardizes /private/tmp to /tmp, which the path guard rejects as a symlink.
        let directory = URL(fileURLWithPath: "/Users/Shared", isDirectory: true)
            .appendingPathComponent("bunlet-setup-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true,
                                               attributes: [.posixPermissions: 0o700])
        defer { try? FileManager.default.removeItem(at: directory) }
        let executable = directory.appendingPathComponent("fictional-codex")
        let calls = directory.appendingPathComponent("version-calls")
        try "#!/bin/sh\nprintf 'call\\n' >> '\(calls.path)'\nprintf 'codex-cli 0.164.0\\n'\n"
            .write(to: executable, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: executable.path)
        let configuration = directory.appendingPathComponent("configuration")
        try FileManager.default.createDirectory(at: configuration, withIntermediateDirectories: false,
                                               attributes: [.posixPermissions: 0o700])
        let configFile = configuration.appendingPathComponent("hooks.json")
        try "{}".write(to: configFile, atomically: true, encoding: .utf8)
        let recorder = SetupProbeRecorder()
        let service = ProviderSetupService(releases: ["0.164.0": CodexHookQualification { _, _ in
            await recorder.recordPolicy()
            return .enabled
        }])
        let context = ProviderSetupContext(configurationDirectory: configuration,
            ownershipDirectory: directory.appendingPathComponent("ownership"), helperURL: executable,
            executableURL: executable, agent: .codex)
        let preflight = await service.check(context)
        #expect(preflight.installationUnavailable == nil)
        #expect(preflight.health.configuration == .recognizedShape(eventCount: 0, commandCount: 0))

        // Test the post-save seam without changing the transaction's strict metadata policy.
        let changed = Data(#"{"hooks":{"Stop":[{"hooks":[{"type":"command","command":"fictional-observer"}]}]}}"#.utf8)
        try changed.write(to: configFile)
        let verified = await service.check(context, preflight: preflight)
        #expect(verified.health.configuration == .recognizedShape(eventCount: 1, commandCount: 1))
        #expect(verified.health.version == .reported("0.164.0"))
        #expect(verified.policy == .enabled)
        #expect(await recorder.policyCalls == 1)
        #expect(try String(contentsOf: calls, encoding: .utf8) == "call\n")
        #expect(try Data(contentsOf: configFile) == changed)

        let freshCheck = await service.check(context)
        #expect(freshCheck.health.configuration == verified.health.configuration)
        #expect(await recorder.policyCalls == 2)
        #expect(try String(contentsOf: calls, encoding: .utf8) == "call\ncall\n")

        try Data("{".utf8).write(to: configFile)
        let malformed = await service.check(context, preflight: preflight)
        #expect(malformed.health.configuration == .unavailable(.malformed))
        #expect(malformed.ownership == .conflict)
        #expect(await recorder.policyCalls == 2)
        #expect(try String(contentsOf: calls, encoding: .utf8) == "call\ncall\n")
    }
}

private actor SetupProbeRecorder {
    var policyCalls = 0
    func recordPolicy() { policyCalls += 1 }
}
