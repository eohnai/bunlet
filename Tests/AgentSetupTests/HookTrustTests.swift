import EventBridge
import Foundation
import Testing
@testable import AgentSetup

struct HookTrustTests {
    private let directory = URL(fileURLWithPath: "/private/tmp/fictional-codex")
    private let helper = "/fictional/Bunlet's Launchers/NotchPetHook"

    private func response(_ status: String, enabled: Bool = true, omitStop: Bool = false) throws -> Data {
        let command = HookSetupPlanner.command(helper, agent: .codex)
        let source = directory.appendingPathComponent("hooks.json").path
        var hooks: [[String: Any]] = ["sessionStart", "sessionEnd", "userPromptSubmit", "preToolUse",
            "postToolUse", "permissionRequest", "stop"].filter { !omitStop || $0 != "stop" }.map { event in
            ["eventName": event, "command": command, "sourcePath": source, "enabled": enabled,
             "trustStatus": event == "preToolUse" ? status : "trusted"]
        }
        hooks.append(["eventName": "stop", "command": command, "sourcePath": "/elsewhere/hooks.json",
                      "enabled": true, "trustStatus": "modified"])
        hooks.append(["eventName": "stop", "command": command + " extra", "sourcePath": source,
                      "enabled": false, "trustStatus": "untrusted"])
        return try JSONSerialization.data(withJSONObject: ["data": [["hooks": hooks, "errors": []]]])
    }

    @Test(arguments: ["untrusted", "modified"])
    func singleHookRequiresReview(_ value: String) throws {
        #expect(CodexHookReport.trust(try response(value), configuration: directory, helper: helper) == .reviewRequired)
    }

    @Test func onlyCompleteMatchingLifecycleHooksEstablishTrust() throws {
        func evaluate(_ data: Data) -> HookTrust {
            CodexHookReport.trust(data, configuration: directory, helper: helper)
        }
        #expect(evaluate(try response("trusted")) == .trusted)
        #expect(evaluate(try response("managed")) == .trusted)
        #expect(evaluate(try response("trusted", enabled: false)) == .disabled)
        #expect(evaluate(try response("trusted", omitStop: true)) == .incomplete)
        #expect(evaluate(try response("future")) == .unknown)
        #expect(evaluate(Data("{}".utf8)) == .unknown)
    }

    @Test(arguments: [true, false])
    func appServerTrustQueryPreservesPolicyWhenUnsupported(_ supported: Bool) async throws {
        let root = URL(fileURLWithPath: "/private/tmp/bunlet-probe-\(UUID().uuidString)")
        let files = FileManager.default
        try files.createDirectory(at: root, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        defer { try? files.removeItem(at: root) }
        let runtime = root.appendingPathComponent("codex")
        let data = try response("modified")
        let json = String(decoding: data, as: UTF8.self).replacingOccurrences(of: "\\/", with: "/")
            .replacingOccurrences(of: directory.path, with: root.path)
        let reply = supported ? "{\"id\":4,\"result\":\(json)}" : #"{"id":4,"error":{"code":-32601}}"#
        let script = """
        #!/bin/sh
        read -r init
        echo '{"id":1,"result":{}}'
        read -r initialized
        read -r config
        echo '{"id":2,"result":{"config":{"features":{"hooks":true},"allow_managed_hooks_only":false}}}'
        read -r requirements
        echo '{"id":3,"result":{"requirements":null}}'
        read -r list
        case "$list" in *hooks/list*) ;; *) exit 1 ;; esac
        cat <<'END'
        \(reply)
        END
        """
        try script.write(to: runtime, atomically: true, encoding: .utf8)
        try files.setAttributes([.posixPermissions: 0o700], ofItemAtPath: runtime.path)
        let result = await CodexHookPolicyProbe.inspect(executable: runtime, configuration: root, helper: helper)
        #expect(result.policy == .enabled)
        #expect(result.trust == (supported ? .reviewRequired : .unknown))
    }

    @Test(arguments: [true, false])
    func antigravityChecksOnlyBunletsNamedHook(_ enabled: Bool) throws {
        let root = URL(fileURLWithPath: "/private/tmp/bunlet-agy-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        defer { try? FileManager.default.removeItem(at: root) }
        let context = ProviderSetupContext(configurationDirectory: root, ownershipDirectory: root,
                                           helperURL: root, executableURL: nil, agent: .antigravity)
        let data = Data("{\"other\":{\"enabled\":false},\"bunlet\":{\"enabled\":\(enabled)}}".utf8)
        try data.write(to: root.appendingPathComponent("hooks.json"))
        #expect(ProviderSetupService.inspectAntigravityPolicy(context) == (enabled ? .unverified : .disabled))
    }
}
