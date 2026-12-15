import Foundation
@testable import NotchPet
import Testing

struct DeveloperStatusTests {
    private func read(_ content: String) async throws -> DeveloperStatusFile.Result {
        let path = URL(fileURLWithPath: "/private/tmp").appendingPathComponent(UUID().uuidString)
        try Data(content.utf8).write(to: path)
        defer { try? FileManager.default.removeItem(at: path) }
        return await DeveloperStatusFile.load(path)
    }

    private let build = """
        {"project":"/fictional/app","kind":"build","name":"macOS","status":"passed","updatedAt":"2026-01-01T12:00:00Z"}
        """

    @Test func mostRecentResultWinsEvenWhenFileIsOutOfOrder() async throws {
        let older = build.replacingOccurrences(of: "12:00", with: "11:00").replacingOccurrences(of: "passed", with: "failed")
        let review = """
            {"project":"/fictional/app","kind":"pullRequest","name":"#1","status":"approved",
            "updatedAt":"2026-01-01T13:00:00Z","url":"https://github.com/example/app/pull/1"}
            """
        let result = try await read("[\(build),\(older),\(review)]")
        guard case .loaded(let rows) = result else {
            Issue.record("Expected local results")
            return
        }
        #expect(rows.map(\.status) == [.approved, .passed])
        #expect(rows.first?.url?.host == "github.com")
    }

    @Test func unrelatedOrMalformedStatusCannotLookLikeAResult() async throws {
        let invalid = build.replacingOccurrences(of: "passed", with: "merged")
        #expect(try await read("[\(invalid)]") == .invalid)
        #expect(try await read("[\(build),{}]") == .invalid)
        #expect(try await read(String(repeating: " ", count: 65_537)) == .invalid)
        let tooMany = Array(repeating: build, count: 101).joined(separator: ",")
        #expect(try await read("[\(tooMany)]") == .invalid)
        #expect(try await read("[]") == .loaded([]))
    }

    @Test(arguments: ["file:///private/tmp/a", "https://github.com.example.org/a/b/actions/runs/1",
                      "https://github.com/a/b/pull/2", "https://github.com/a/b/actions/runs/1?token=x"])
    func rejectsUnexpectedLinks(_ link: String) async throws {
        let item = String(build.dropLast()) + ",\"url\":\"\(link)\"}"
        #expect(try await read("[\(item)]") == .invalid)
    }

    @Test func helperPublishesAnAtomicUpdateTheReaderCanObserve() async throws {
        let home = URL(fileURLWithPath: "/private/tmp").appendingPathComponent(UUID().uuidString)
        let directory = home.appendingPathComponent("Library/Application Support/NotchPet")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: home) }
        let (stream, signal) = AsyncStream<Void>.makeStream(bufferingPolicy: .bufferingNewest(1))
        let watcher = try #require(DeveloperStatusFile.observe(directory) { signal.yield(()) })
        defer { watcher.cancel() }
        let script = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("scripts/bunlet-status.py")
        let helper = Process()
        helper.executableURL = URL(fileURLWithPath: "/usr/bin/python3")
        helper.environment = ["HOME": home.path]
        helper.arguments = [script.path, "tests", "--project", "/fictional/app", "--name", "Unit", "--", "/usr/bin/true"]
        try helper.run()
        helper.waitUntilExit()
        #expect(helper.terminationStatus == 0)
        let timeout = Task {
            try await Task.sleep(for: .seconds(3))
            signal.finish()
        }
        defer { timeout.cancel() }
        var updates = stream.makeAsyncIterator()
        let change: Void? = await updates.next()
        #expect(change != nil)
        let result = await DeveloperStatusFile.load(directory.appendingPathComponent("developer-status.json"))
        guard case .loaded(let rows) = result else {
            Issue.record("Expected to read the helper’s update")
            return
        }
        #expect(rows.map(\.status) == [.passed])
        #expect(rows.map(\.kind) == [.tests])
    }

    @Test func missingAndSymlinkedFilesHaveDistinctOutcomes() async throws {
        let path = URL(fileURLWithPath: "/private/tmp").appendingPathComponent(UUID().uuidString)
        #expect(await DeveloperStatusFile.load(path) == .missing)
        try FileManager.default.createSymbolicLink(at: path, withDestinationURL: path.deletingLastPathComponent())
        defer { try? FileManager.default.removeItem(at: path) }
        #expect(await DeveloperStatusFile.load(path) == .invalid)
    }
}
