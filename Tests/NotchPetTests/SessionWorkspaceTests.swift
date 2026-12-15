import Foundation
import Testing
@testable import NotchPet

struct SessionWorkspaceTests {
    private let root = URL(fileURLWithPath: "/private/tmp/bunlet-workspace-\(UUID().uuidString)", isDirectory: true)

    private func write(_ line: String, at path: String) throws {
        let url = root.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try line.write(to: url, atomically: true, encoding: .utf8)
    }

    @Test func nestedFolderFollowsBranchChangesAndDetachedHead() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        try write("ref: refs/heads/feature/updates\n", at: ".git/HEAD")
        try write("", at: "Sources/App/file")
        let folder = root.appendingPathComponent("Sources/App").path
        #expect(await SessionWorkspace.lookup(directory: folder) == SessionWorkspace(branch: "feature/updates", isWorktree: false))
        try write(String(repeating: "af", count: 20), at: ".git/HEAD")
        #expect(await SessionWorkspace.lookup(directory: folder) == SessionWorkspace(branch: "Detached · afafafa", isWorktree: false))
    }

    @Test(arguments: [true, false]) func linkedWorktree(absolute: Bool) async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let admin = "main/.git/worktrees/fix"
        try write("ref: refs/heads/main\n", at: "main/.git/HEAD")
        try write("ref: refs/heads/fix\n", at: "\(admin)/HEAD")
        try write("../..\n", at: "\(admin)/commondir")
        let path = absolute ? root.appendingPathComponent(admin).path : "../\(admin)"
        try write("gitdir: \(path)\n", at: "fix/.git")
        let folder = root.appendingPathComponent("fix").path
        #expect(await SessionWorkspace.lookup(directory: folder) == SessionWorkspace(branch: "fix", isWorktree: true))
    }

    @Test func submoduleIsNotALinkedWorktree() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        try write("ref: refs/heads/lib\n", at: ".git/modules/lib/HEAD")
        try write("gitdir: ../.git/modules/lib\n", at: "lib/.git")
        let folder = root.appendingPathComponent("lib").path
        #expect(await SessionWorkspace.lookup(directory: folder) == SessionWorkspace(branch: "lib", isWorktree: false))
    }

    @Test(arguments: ["ref: refs/tags/v1", "ref: refs/heads/bad\nsecond", "ref: refs/heads/",
                      "ref: refs/heads/../bad", "ref: refs/heads/" + String(repeating: "a", count: 1100)])
    func invalidInnerRepositoryNeverBorrowsParentBranch(_ value: String) async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        try write("ref: refs/heads/outer", at: ".git/HEAD")
        try write(value, at: "nested/.git/HEAD")
        #expect(await SessionWorkspace.lookup(directory: root.appendingPathComponent("nested").path) == nil)
    }

    @Test func skipsSymlinksAndCancelledLookups() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        try write("ref: refs/heads/outer", at: ".git/HEAD")
        let inner = root.appendingPathComponent("inner")
        try FileManager.default.createDirectory(at: inner, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: inner.appendingPathComponent(".git"),
                                                  withDestinationURL: root.appendingPathComponent(".git"))
        #expect(await SessionWorkspace.lookup(directory: inner.path) == nil)
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return await SessionWorkspace.lookup(directory: root.path)
        }
        #expect(await task.value == nil)
    }
}
