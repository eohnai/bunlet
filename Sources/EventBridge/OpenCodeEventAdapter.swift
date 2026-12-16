import Foundation

/// OpenCode events, as sent by Bunlet's own plugin (`~/.config/opencode/plugins/bunlet.js`, decision 0048).
/// The plugin already names the shared hook, so this adapter only checks the name and keeps the allowed fields.
/// Observation only: the plugin never answers a permission prompt. Tool input, form answers and transcripts never arrive here.
public enum OpenCodeEventAdapter {
    public static let events: Set<HookEvent> = [.sessionStart, .userPromptSubmit, .preToolUse, .postToolUse, .stop, .stopFailure, .sessionEnd,
                                              .permissionRequest, .subagentStart, .subagentStop]

    public static func project(rawHook: Data, terminal: HookEnvelopeV1.Terminal? = nil) throws -> HookEnvelopeV1 {
        try project(rawHook: rawHook, terminal: terminal, deadline: nil)
    }

    static func project(rawHook: Data, terminal: HookEnvelopeV1.Terminal?, deadline: UInt64?) throws -> HookEnvelopeV1 {
        let observed = wallMilliseconds()
        let source = try HookEnvelopeV1.rawFields(rawHook, deadline: deadline)
        guard let name = source["hook_event_name"]?.string, let event = HookEvent(rawValue: name), events.contains(event) else {
            throw BridgeError.invalidMessage
        }
        var fields: [String: JSONValue] = [:]
        fields["hook_event_name"] = .string(event.rawValue)
        fields["session_id"] = source["session_id"]
        if let cwd = source["cwd"]?.string, cwd.hasPrefix("/") { fields["cwd"] = .string(cwd) }
        switch event {
        case .userPromptSubmit:
            fields["prompt_preview"] = HookEnvelopeV1.preview(source["prompt"])
        case .subagentStart, .subagentStop:
            fields["agent_id"] = source["agent_id"]
        case .permissionRequest:
            guard let id = source["tool_use_id"]?.string, let tool = source["tool_name"]?.string,
                  let prefix = ["AskUserQuestion": "form:", "Permission": "permission:"][tool],
                  id.hasPrefix(prefix), id.utf8.count > prefix.utf8.count else { throw BridgeError.invalidMessage }
            fields["tool_name"] = .string(tool)
            fields["tool_use_id"] = .string(id)
        case .stop:
            fields["reply_preview"] = HookEnvelopeV1.preview(source["reply"])
        case .preToolUse, .postToolUse:
            guard let tool = source["tool_name"]?.string else { throw BridgeError.invalidMessage }
            fields["tool_name"] = .string(displayName(tool))
            if let call = source["tool_use_id"], call.string != nil { fields["tool_use_id"] = call }
        default:
            break
        }
        return try HookEnvelopeV1.projected(fields, agent: .opencode, observedAtMs: observed, terminal: terminal)
    }

    /// OpenCode names its tools in lowercase (`bash`, `edit`); rows show them like the other agents' (`Bash`, `Edit`).
    static func displayName(_ tool: String) -> String {
        guard let first = tool.first else { return tool }
        return first.uppercased() + tool.dropFirst()
    }
}
