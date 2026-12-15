import Darwin
import Foundation
import Testing
@testable import Usage

// These cases exercise separate child-process scenarios, not concurrent provider sessions.
// Keep their synthetic slow/oversized processes from competing with each other at launch.
@Suite(.serialized)
struct CodexUsageConnectionTests {
    private func script(_ body: String) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("notch-quota-\(UUID().uuidString)")
        try ("#!/usr/bin/python3 -u\nimport json,sys,time,os\n" + body + "\n").write(to: url, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: url.path)
        return url
    }

    @Test func realProcessPerformsOnlyHandshakeAndQuotaRead() async throws {
        let url = try script("""
        first=json.loads(sys.stdin.readline()); assert first['method']=='initialize'
        print(json.dumps({'id':1,'result':{}}))
        assert json.loads(sys.stdin.readline())['method']=='initialized'
        request=json.loads(sys.stdin.readline()); assert request['method']=='account/rateLimits/read'
        print(json.dumps({'id':2,'result':{'rateLimits':{'primary':{'usedPercent':25,'windowDurationMins':300}}}}))
        time.sleep(5)
        """)
        defer { try? FileManager.default.removeItem(at: url) }
        let value = await CodexUsageConnection.read(executableURL: url, sourceID: "fixture")
        #expect(value.failure == nil && value.windows.first?.usedPercent == 25)
    }

    @Test func interleavedNotificationsAndFragmentedFramesAreHandled() async throws {
        let url = try script("""
        sys.stdin.readline()
        print('{"method":"notice","params":{"secret":"PRIVATE"}}')
        print('{"id":99,"result":{}}')
        sys.stdout.write('{"id":1,'); sys.stdout.flush(); time.sleep(.02); print('"result":{}}')
        sys.stdin.readline(); sys.stdin.readline()
        print('{"id":2,"result":{"rateLimits":{"secondary":{"usedPercent":40}}}}')
        """)
        defer { try? FileManager.default.removeItem(at: url) }
        let value = await CodexUsageConnection.read(executableURL: url, sourceID: "fixture")
        #expect(value.windows.first?.usedPercent == 40)
        #expect(!String(reflecting: value).contains("PRIVATE"))
    }

    @Test func errorAndEOFReturnUnavailableWithoutRawOutput() async throws {
        for body in ["sys.stdin.readline(); print('{\"id\":1,\"error\":{\"code\":-1,\"message\":\"PRIVATE\"}}')", "pass", "print('PRIVATE')"] {
            let url = try script(body)
            defer { try? FileManager.default.removeItem(at: url) }
            let value = await CodexUsageConnection.read(executableURL: url, sourceID: "fixture")
            #expect(value.failure != nil && value.windows.isEmpty)
            #expect(!String(reflecting: value).contains("PRIVATE"))
        }
    }

    @Test func timeoutAndCancellationAreBoundedAndStopOwnedChild() async throws {
        let marker = FileManager.default.temporaryDirectory.appendingPathComponent("notch-pid-\(UUID().uuidString)")
        let url = try script("open('\(marker.path)','w').write(str(os.getpid()))\ntime.sleep(10)")
        defer { try? FileManager.default.removeItem(at: url); try? FileManager.default.removeItem(at: marker) }
        let timed = await CodexUsageConnection.read(executableURL: url, sourceID: "fixture", timeoutMs: 500)
        #expect(timed.failure == .timedOut)
        if let raw = try? String(contentsOf: marker, encoding: .utf8), let pid = Int32(raw) {
            for _ in 0..<50 where kill(pid, 0) == 0 { try await Task.sleep(for: .milliseconds(20)) }
            #expect(kill(pid, 0) == -1)
        }
        try? FileManager.default.removeItem(at: marker)
        let task = Task { await CodexUsageConnection.read(executableURL: url, sourceID: "fixture") }
        for _ in 0..<100 where !FileManager.default.fileExists(atPath: marker.path) {
            try await Task.sleep(for: .milliseconds(20))
        }
        task.cancel()
        #expect(await task.value.failure != nil)
        if let raw = try? String(contentsOf: marker, encoding: .utf8), let pid = Int32(raw) {
            for _ in 0..<50 where kill(pid, 0) == 0 { try await Task.sleep(for: .milliseconds(20)) }
            #expect(kill(pid, 0) == -1)
        }
    }

    @Test func oversizedFrameIsRejectedWithoutUnboundedWait() async throws {
        let url = try script("sys.stdout.write('x'*300000); sys.stdout.flush(); time.sleep(10)")
        defer { try? FileManager.default.removeItem(at: url) }
        let value = await CodexUsageConnection.read(executableURL: url, sourceID: "fixture")
        #expect(value.failure == .malformed && value.windows.isEmpty)
    }

    private static let handshake = """
        import select
        def request(method):
            message=json.loads(sys.stdin.readline())
            assert message['method']==method
            return message.get('id')
        def read():
            return request('account/rateLimits/read')
        def quota(i, used):
            print(json.dumps({'id':i,'result':{'rateLimits':{'primary':{'usedPercent':used}}}}))
        def notify():
            print('{"method":"account/rateLimits/updated","params":{"rateLimits":{"primary":{"usedPercent":99}}}}')
        print(json.dumps({'id':request('initialize'),'result':{}}))
        request('initialized')
        quota(read(), 20)

        """

    @MainActor
    @Test func notificationsRefetchWholeReadingsAndCoalesceDuringARead() async throws {
        let url = try script(Self.handshake + """
        notify()
        pending=read()
        quota(pending-1, 98)
        notify()
        notify()
        assert not select.select([sys.stdin],[],[],.05)[0]
        quota(pending, 30)
        quota(read(), 40)
        assert not select.select([sys.stdin],[],[],.05)[0]
        print('{"method":"account/updated","params":{}}')
        quota(read(), 45)
        print('{"method":"account/updated","params":{"reason":"workspaceRoutingReady","authMode":"chatgpt"}}')
        print(json.dumps({'id':read(),'error':{'code':-1}}))
        """)
        defer { try? FileManager.default.removeItem(at: url) }
        var readings = [UsageObservation]()
        let store = UsageStore()
        await CodexUsageConnection.observe(executableURL: url, sourceID: "fixture") {
            readings.append($0)
            store.apply($0)
        }
        #expect(readings.map { $0.windows.first?.usedPercent } == [20, 30, 40, 45, nil])
        #expect(readings.last?.failure == .sourceUnavailable)
        #expect(store.observations.first?.windows.first?.usedPercent == 45)
    }

    @MainActor
    @Test func accountChangeDropsOldQuotaBeforeStaleReplyAndSignOutEndsTheRead() async throws {
        let url = try script(Self.handshake + """
        notify()
        old=read()
        print('{"method":"account/updated","params":{"authMode":"chatgpt","planType":"plus"}}')
        notify()
        quota(old, 90)
        quota(read(), 10)
        notify()
        pending=read()
        print('{"method":"account/updated","params":{"authMode":null,"planType":null}}')
        quota(pending, 80)
        """)
        defer { try? FileManager.default.removeItem(at: url) }
        let store = UsageStore()
        var visible = [Double?]()
        var failures = [UsageFailure?]()
        await CodexUsageConnection.observe(executableURL: url, sourceID: "fixture") {
            store.apply($0)
            visible.append(store.observations.first?.windows.first?.usedPercent)
            failures.append($0.failure)
        }
        #expect(visible == [20, nil, 10, nil])
        #expect(failures == [nil, .accountChanged, nil, .signedOut])
    }

    @MainActor
    @Test func idleListenerWakesOnCancellationAndStopsItsOwnProcess() async throws {
        let marker = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let url = try script(Self.handshake + """
        open('\(marker.path)','w').write(str(os.getpid()))
        time.sleep(10)
        """)
        defer { for file in [url, marker] { try? FileManager.default.removeItem(at: file) } }
        var readings = [UsageObservation]()
        let task = Task {
            await CodexUsageConnection.observe(executableURL: url, sourceID: "fixture") { readings.append($0) }
        }
        defer { task.cancel() }
        for _ in 0..<150 where readings.isEmpty || !FileManager.default.fileExists(atPath: marker.path) {
            try await Task.sleep(for: .milliseconds(20))
        }
        let pid = try #require(Int32(try String(contentsOf: marker, encoding: .utf8)))
        task.cancel()
        for _ in 0..<100 where kill(pid, 0) == 0 { try await Task.sleep(for: .milliseconds(20)) }
        #expect(kill(pid, 0) == -1)
        await task.value
        #expect(readings.map { $0.windows.first?.usedPercent } == [20])
    }

    @MainActor
    @Test func idleExpiryIsNormalButMissingRefreshResponseTimesOut() async throws {
        for notify in [false, true] {
            let url = try script(Self.handshake + (notify ? "notify()\nread()\n" : "") + "time.sleep(5)")
            defer { try? FileManager.default.removeItem(at: url) }
            var failures = [UsageFailure?]()
            await CodexUsageConnection.observe(executableURL: url, sourceID: "fixture", timeoutMs: 1_000,
                                               intervalMs: 2_000) { failures.append($0.failure) }
            #expect(failures == (notify ? [nil, .timedOut] : [nil]))
        }
    }
}
