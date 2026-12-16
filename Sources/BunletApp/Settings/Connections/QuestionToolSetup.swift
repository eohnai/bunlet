import AgentSetup
import AppKit
import EventBridge
import SwiftUI

struct QuestionToolSetup: View {
    let agent: Agent
    @State private var copied = false

    private var file: String {
        switch agent {
        case .codex: "Codex config.toml"
        case .cursor: "~/.cursor/mcp.json"
        default: "~/.gemini/config/mcp_config.json"
        }
    }

    var body: some View {
        Text("Merge the bunlet entry into \(file), keeping existing servers. Restart \(agent.displayName) and ask it to use Bunlet’s ask_user tool for questions. Native prompts stay in \(agent.displayName).")
            .font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
        Button(copied ? "Copied MCP configuration" : "Copy MCP configuration") {
            guard let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first,
                  let config = try? Self.configuration(agent, support: support) else { return }
            NSPasteboard.general.clearContents()
            copied = NSPasteboard.general.setString(config, forType: .string)
        }
        .onChange(of: agent) { copied = false }
    }

    static func configuration(_ agent: Agent, support: URL) throws -> String? {
        guard agent.usesQuestionTool else { return nil }
        let path = support.appendingPathComponent(HookLaunchers.folder).appendingPathComponent("NotchPetActionHook").path
        let args = ["--mcp", agent.rawValue]
        if agent == .codex {
            let encoder = JSONEncoder()
            encoder.outputFormatting = .withoutEscapingSlashes
            return """
            [mcp_servers.bunlet]
            command = \(String(decoding: try encoder.encode(path), as: UTF8.self))
            args = \(String(decoding: try encoder.encode(args), as: UTF8.self))
            tool_timeout_sec = 1815
            """
        }
        var server: [String: Any] = ["command": path, "args": args]
        if agent == .antigravity { server["timeoutSeconds"] = 1815 }
        let data = try JSONSerialization.data(withJSONObject: ["mcpServers": ["bunlet": server]],
                                              options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
        return String(decoding: data, as: UTF8.self)
    }
}
