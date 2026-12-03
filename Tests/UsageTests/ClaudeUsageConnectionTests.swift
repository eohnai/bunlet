import Darwin
import Foundation
import Testing
@testable import Usage

// Each case runs its own short child process.
@Suite(.serialized)
struct ClaudeUsageConnectionTests {
    private func script(_ body: String) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("bunlet-claude-\(UUID().uuidString)")
        try ("#!/usr/bin/python3 -u\nimport json,sys,time,os\n" + body + "\n").write(to: url, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: url.path)
        return url
    }

    private static let reply = """
        request=json.loads(sys.stdin.readline()); assert request['request']['subtype']=='get_usage'
        print('{"type":"system","note":"PRIVATE"}')
        print(json.dumps({'type':'control_response','response':{'subtype':'success','request_id':request['request_id'],
          'response':{'rate_limits_available':True,'rate_limits':{'five_hour':{'utilization':25,'resets_at':None}}}}}))
        """

    @Test func asksOnceThenLetsClaudeFinishByItself() async throws {
        let marker = FileManager.default.temporaryDirectory.appendingPathComponent("bunlet-done-\(UUID().uuidString)")
        // Claude saves its own files after the answer, once its input closes.
        let url = try script(Self.reply + """

        assert sys.stdin.read()==''
        time.sleep(.2)
        open('\(marker.path)','w').write(' '.join(sys.argv[1:]))
        """)
        defer { for file in [url, marker] { try? FileManager.default.removeItem(at: file) } }
        let value = await ClaudeUsageConnection.read(executableURL: url)
        #expect(value.failure == nil && value.windows.first?.usedPercent == 25)
        #expect(value.sourceID == ClaudeUsageConnection.sourceID && value.accountID == nil)
        #expect(!String(reflecting: value).contains("PRIVATE"))
        let arguments = try String(contentsOf: marker, encoding: .utf8)
        for flag in ["--no-session-persistence", "--strict-mcp-config", "--setting-sources", "disableAllHooks"] {
            #expect(arguments.contains(flag))
        }
    }

    @Test func aProcessThatEndsOrFailsToStartIsUnavailable() async throws {
        let url = try script("sys.stdin.readline()")
        defer { try? FileManager.default.removeItem(at: url) }
        #expect(await ClaudeUsageConnection.read(executableURL: url).failure == .sourceUnavailable)
        let missing = URL(fileURLWithPath: "/private/tmp/bunlet-missing-\(UUID().uuidString)")
        #expect(await ClaudeUsageConnection.read(executableURL: missing).failure == .sourceUnavailable)
    }

    @Test func aSilentProcessTimesOutAndIsStopped() async throws {
        let marker = FileManager.default.temporaryDirectory.appendingPathComponent("bunlet-pid-\(UUID().uuidString)")
        let url = try script("open('\(marker.path)','w').write(str(os.getpid()))\ntime.sleep(60)")
        defer { for file in [url, marker] { try? FileManager.default.removeItem(at: file) } }
        #expect(await ClaudeUsageConnection.read(executableURL: url, timeoutMs: 2_000).failure == .timedOut)
        let pid = try #require(Int32(try String(contentsOf: marker, encoding: .utf8)))
        for _ in 0..<100 where kill(pid, 0) == 0 { try await Task.sleep(for: .milliseconds(20)) }
        #expect(kill(pid, 0) == -1)
    }

    @Test func anotherAgentsAccountIsNotInherited() {
        let environment = ClaudeUsageConnection.environment([
            "PATH": "/usr/bin", "HTTPS_PROXY": "fictional", "CLAUDE_CONFIG_DIR": "/fictional",
            "CLAUDECODE": "1", "CLAUDE_CODE_OAUTH_TOKEN": "fictional", "ANTHROPIC_BASE_URL": "fictional"
        ])
        #expect(environment == ["PATH": "/usr/bin", "HTTPS_PROXY": "fictional", "CLAUDE_CONFIG_DIR": "/fictional",
                                "DISABLE_AUTOUPDATER": "1"])
    }
}
