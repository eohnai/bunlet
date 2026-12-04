import Darwin
import Foundation
import Testing
@testable import Integration

@Suite(.serialized)
struct HookLaunchersTests {
    private struct Folder {
        let root = URL(fileURLWithPath: "/private/tmp/bunlet-launchers-\(UUID().uuidString)", isDirectory: true)
        var launchers: URL { root.appendingPathComponent("Launchers", isDirectory: true) }

        init() throws {
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false,
                                                   attributes: [.posixPermissions: 0o700])
        }

        /// A fictional copy of Bunlet whose helpers print their arguments and input.
        func app(_ name: String) throws -> URL {
            let helpers = root.appendingPathComponent("\(name).app/Contents/MacOS", isDirectory: true)
            try FileManager.default.createDirectory(at: helpers, withIntermediateDirectories: true)
            for helper in HookLaunchers.helperNames {
                let file = helpers.appendingPathComponent(helper)
                try "#!/bin/sh\nprintf '%s ' \(name) \"$@\"\ncat\n".write(to: file, atomically: true, encoding: .utf8)
                try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: file.path)
            }
            return helpers
        }

        func run(_ launcher: String, input: String) throws -> (status: Int32, output: String) {
            let process = Process()
            process.executableURL = launchers.appendingPathComponent(launcher)
            process.arguments = ["--agent", "claude"]
            let stdin = Pipe()
            let stdout = Pipe()
            process.standardInput = stdin
            process.standardOutput = stdout
            try process.run()
            stdin.fileHandleForWriting.write(Data(input.utf8))
            try stdin.fileHandleForWriting.close()
            let output = stdout.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            return (process.terminationStatus, String(decoding: output, as: UTF8.self))
        }

        func inode(_ launcher: String) throws -> UInt64 {
            var info = stat()
            try #require(lstat(launchers.appendingPathComponent(launcher).path, &info) == 0)
            return UInt64(info.st_ino)
        }
    }

    @Test func eachLauncherRunsTheHelperOfTheCopyThatStartedLast() throws {
        let folder = try Folder()
        defer { try? FileManager.default.removeItem(at: folder.root) }
        let installed = try folder.app("Installed")
        let development = try folder.app("Development")

        try HookLaunchers.install(in: folder.launchers, helpers: installed)
        for launcher in HookLaunchers.helperNames {
            let attributes = try FileManager.default.attributesOfItem(atPath: folder.launchers.appendingPathComponent(launcher).path)
            #expect((attributes[.posixPermissions] as? Int) == 0o700)
            #expect(try folder.run(launcher, input: "payload") == (0, "Installed --agent claude payload"))
        }

        try HookLaunchers.install(in: folder.launchers, helpers: development)
        #expect(try folder.run("NotchPetHook", input: "payload") == (0, "Development --agent claude payload"))
    }

    @Test func startingTheSameCopyAgainWritesNothing() throws {
        let folder = try Folder()
        defer { try? FileManager.default.removeItem(at: folder.root) }
        let installed = try folder.app("Installed")
        try HookLaunchers.install(in: folder.launchers, helpers: installed)
        let before = try folder.inode("NotchPetHook")
        try HookLaunchers.install(in: folder.launchers, helpers: installed)
        #expect(try folder.inode("NotchPetHook") == before)
    }

    /// An approval hook must never answer for the user, so a missing app means no output at all.
    @Test func aLauncherWhoseAppIsGoneExitsSilently() throws {
        let folder = try Folder()
        defer { try? FileManager.default.removeItem(at: folder.root) }
        let gone = try folder.app("Gone")
        try HookLaunchers.install(in: folder.launchers, helpers: gone)
        try FileManager.default.removeItem(at: gone.deletingLastPathComponent().deletingLastPathComponent())
        for launcher in HookLaunchers.helperNames {
            #expect(try folder.run(launcher, input: "payload") == (0, ""))
        }
    }

    @Test func aPathWithQuotesAndSpacesStaysOneArgument() throws {
        let script = try #require(HookLaunchers.script(helper: "/Users/fictional/My 'Apps'/Bunlet.app/Contents/MacOS/NotchPetHook"))
        #expect(String(decoding: script, as: UTF8.self)
            .contains(#"helper='/Users/fictional/My '"'"'Apps'"'"'/Bunlet.app/Contents/MacOS/NotchPetHook'"#))
        #expect(HookLaunchers.script(helper: "relative/NotchPetHook") == nil)
        #expect(HookLaunchers.script(helper: "/fictional/new\nline") == nil)
    }
}
