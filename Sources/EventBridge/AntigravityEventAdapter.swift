import Foundation

/// Antigravity lifecycle hooks (`~/.gemini/config/hooks.json`), translated into the shared lifecycle events.
/// Covers Antigravity 2.0 App, Antigravity IDE and Antigravity CLI (`agy`). Observation only: Bunlet never
/// returns a permission override or modifies arguments; tool arguments, transcripts and credentials are never forwarded.
public enum AntigravityEventAdapter {
    /// Flat events (list of handler objects directly) installed by Bunlet.
    public static let flatEvents: [String] = ["SessionStart", "PreInvocation", "Stop"]
    /// Tool events (wrapped in matcher + hooks groups) installed by Bunlet.
    /// `PreToolUse` is omitted because Antigravity requires a permission `decision` on stdout.
    public static let toolEvents: [String] = ["PostToolUse"]
    /// All Antigravity hook events Bunlet installs.
    public static let installedEvents: [String] = flatEvents + toolEvents

    public static func project(rawHook: Data, terminal: HookEnvelopeV1.Terminal? = nil) throws -> HookEnvelopeV1 {
        try project(rawHook: rawHook, terminal: terminal, deadline: nil)
    }

    static func project(rawHook: Data, terminal: HookEnvelopeV1.Terminal?, deadline: UInt64?) throws -> HookEnvelopeV1 {
        let observed = wallMilliseconds()
        let source = try HookEnvelopeV1.rawFields(rawHook, deadline: deadline)
        guard let name = source["hookEventName"]?.string else {
            throw BridgeError.invalidMessage
        }

        // A child belongs to the root row. Its prompt and tools must never replace the parent's.
        if let root = source["rootConversationId"]?.string, !root.isEmpty,
           let child = source["conversationId"]?.string, !root.utf8.elementsEqual(child.utf8) {
            let event: HookEvent
            switch name {
            case "SessionStart": event = .subagentStart
            case "PreInvocation" where source["invocationNum"]?.integer == 0: event = .subagentStart
            case "Stop": event = .subagentStop
            default: throw BridgeError.ignoredEvent
            }
            return try HookEnvelopeV1.projected(["session_id": .string(root), "agent_id": .string(child),
                "hook_event_name": .string(event.rawValue)], agent: .antigravity, observedAtMs: observed, terminal: nil)
        }

        let event: HookEvent
        var fields: [String: JSONValue] = [:]
        switch name {
        case "SessionStart":
            event = .sessionStart
        case "PreInvocation":
            // PreInvocation fires before every model call in a turn; only invocation 0 starts the user prompt turn.
            if let invocation = source["invocationNum"]?.integer, invocation > 0 {
                throw BridgeError.ignoredEvent
            }
            event = .userPromptSubmit
            fields["prompt_preview"] = HookEnvelopeV1.preview(source["lastUserInput"])
        case "PreToolUse", "PostToolUse":
            event = name == "PreToolUse" ? .preToolUse : .postToolUse
            guard case .object(let toolCall) = source["toolCall"], let toolName = toolCall["name"] else {
                throw BridgeError.invalidMessage
            }
            fields["tool_name"] = toolName
            if let toolID = toolCall["id"] { fields["tool_use_id"] = toolID }
        case "Stop":
            // Antigravity sends no turn ID; SessionStore applies its failure to the current turn, as it does Stop.
            let reason = source["terminationReason"]?.string
            let failures = ["ERROR", "MAX_INVOCATIONS", "MAX_FORCED_INVOCATIONS", "MAX_TOKEN_BUDGET_EXCEEDED"]
            event = failures.contains(reason ?? "") ? .stopFailure : .stop
        default:
            throw BridgeError.invalidMessage
        }

        fields["hook_event_name"] = .string(event.rawValue)
        fields["session_id"] = source["conversationId"]
        if let cwd = source["cwd"]?.string, cwd.hasPrefix("/") {
            fields["cwd"] = .string(cwd)
        } else if case .array(let roots) = source["workspacePaths"], let root = roots.first?.string, root.hasPrefix("/") {
            fields["cwd"] = .string(root)
        }

        let resolvedTerminal = terminal ?? inferredTerminal(from: source)
        return try HookEnvelopeV1.projected(fields, agent: .antigravity, observedAtMs: observed, terminal: resolvedTerminal)
    }

    /// Falls back to the Antigravity Desktop App bundle when no terminal or ancestor app was detected and
    /// `transcriptPath` / `artifactDirectoryPath` points into Antigravity 2.0's `antigravity/` folder.
    static func inferredTerminal(from source: [String: JSONValue]) -> HookEnvelopeV1.Terminal? {
        let paths = [source["transcriptPath"]?.string, source["artifactDirectoryPath"]?.string].compactMap { $0 }
        guard !paths.isEmpty else { return nil }
        for path in paths {
            if path.contains("/antigravity-cli/") || path.contains("/antigravity-ide/") {
                return nil
            }
        }
        if paths.contains(where: { $0.contains("/antigravity/") }),
           let bundleID = Agent.antigravity.desktopBundleIdentifier {
            return HookEnvelopeV1.Terminal(kind: .app, paneSelector: bundleID)
        }
        return nil
    }
}
