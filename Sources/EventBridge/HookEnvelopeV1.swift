import Foundation

public enum BridgeError: Error {
    case invalidMessage, ignoredEvent, timeout, unavailable, unsafeEndpoint
}

/// The wire contract. Provider projection and shared session meanings are separate concerns.
public struct HookEnvelopeV1: Encodable, Sendable {
    public let version: Int
    public let eventID: String
    public let agent: Agent
    public let sessionID: String
    public let hookEventName: HookEvent
    public let observedAtMs: Int64
    public let turnID: String?
    public let toolUseID: String?
    public let toolName: String?
    public let cwd: String?
    public let terminal: Terminal?
    /// Display-only preview of the submitted prompt (decision 0019). Present only on UserPromptSubmit.
    public let promptPreview: String?
    /// Display-only preview of the agent's last reply (decision 0019). Present only on Stop.
    public let replyPreview: String?
    /// The subagent's identifier (decision 0025). Present only on SubagentStart and SubagentStop.
    public var agentID: String? = nil

    public private(set) var contextRemainingPercent: Int? = nil

    enum CodingKeys: String, CodingKey {
        case version, agent, cwd, terminal
        case eventID = "event_id", sessionID = "session_id"
        case hookEventName = "hook_event_name", observedAtMs = "observed_at_ms"
        case turnID = "turn_id", toolUseID = "tool_use_id", toolName = "tool_name"
        case promptPreview = "prompt_preview", replyPreview = "reply_preview"
        case agentID = "agent_id"
        case contextRemainingPercent = "context_remaining_percent"
    }

    /// Previews are cut to this many characters, then to the byte limit.
    public static let previewCharacterLimit = 200
    public static let previewByteLimit = 1_024

    public static let frameLimit = 16_384
    public static let rawHookLimit = 262_144

    public static func decode(frame: Data) throws -> Self {
        guard frame.count <= frameLimit, frame.last == 10,
              !frame.dropLast().contains(10) else { throw BridgeError.invalidMessage }
        var parser = StrictJSON(data: Data(frame.dropLast()), maxDepth: 2)
        return try validate(parser.parse())
    }

    private static func validate(_ value: JSONValue) throws -> Self {
        guard case .object(let fields) = value else { throw BridgeError.invalidMessage }
        let required: Set<String> = ["version", "event_id", "agent", "session_id", "hook_event_name", "observed_at_ms"]
        let optional: Set<String> = ["turn_id", "tool_use_id", "tool_name", "cwd", "terminal",
                                     "prompt_preview", "reply_preview", "agent_id", "context_remaining_percent"]
        guard required.isSubset(of: Set(fields.keys)),
              Set(fields.keys).isSubset(of: required.union(optional)),
              fields["version"]?.integer == 1,
              let eventID = fields["event_id"]?.string,
              UUID(uuidString: eventID)?.uuidString.lowercased() == eventID,
              eventID.utf8.count == 36,
              let agentName = fields["agent"]?.string, let agent = Agent(rawValue: agentName),
              let hookName = fields["hook_event_name"]?.string, let hook = HookEvent(rawValue: hookName),
              let timestamp = fields["observed_at_ms"]?.integer,
              (0...9_007_199_254_740_991).contains(timestamp)
        else { throw BridgeError.invalidMessage }

        func string(_ name: String, _ limit: Int, required: Bool = false) throws -> String? {
            guard let value = fields[name] else {
                if required { throw BridgeError.invalidMessage }
                return nil
            }
            guard let text = value.string, validString(text, limit: limit) else {
                throw BridgeError.invalidMessage
            }
            return text
        }
        guard let session = try string("session_id", 256, required: true) else {
            throw BridgeError.invalidMessage
        }
        let turn = try string("turn_id", 256)
        let toolID = try string("tool_use_id", 256)
        let tool = try string("tool_name", 128, required: hook.requiresToolName)
        guard hook.requiresToolName || (toolID == nil && tool == nil) else {
            throw BridgeError.invalidMessage
        }
        let promptPreview = try string("prompt_preview", previewByteLimit)
        let replyPreview = try string("reply_preview", previewByteLimit)
        guard promptPreview == nil || hook == .userPromptSubmit, replyPreview == nil || hook == .stop else {
            throw BridgeError.invalidMessage
        }
        // Claude and Antigravity report failed turns; the other agents' hooks have no such event.
        guard hook != .stopFailure || agent == .claude || agent == .antigravity else { throw BridgeError.invalidMessage }
        // Subagent events must name their subagent; no other event may carry one.
        let agentID = try string("agent_id", 256, required: hook.isSubagent)
        guard agentID == nil || hook.isSubagent else { throw BridgeError.invalidMessage }
        var remaining: Int?
        if let field = fields["context_remaining_percent"] {
            guard agent == .claude, !hook.isSubagent,
                  let value = field.integer, (0...100).contains(value) else { throw BridgeError.invalidMessage }
            remaining = Int(value)
        }
        let cwd = try string("cwd", 4096)
        if let cwd, !cwd.hasPrefix("/") { throw BridgeError.invalidMessage }
        var terminal: Terminal?
        if let value = fields["terminal"] {
            guard case .object(let fields) = value,
                  Set(fields.keys).isSuperset(of: ["kind", "pane_selector"]),
                  Set(fields.keys).isSubset(of: ["kind", "pane_selector", "socket", "app"]),
                  let kind = fields["kind"]?.string.flatMap(Terminal.Kind.init(rawValue:)),
                  let selector = fields["pane_selector"]?.string else { throw BridgeError.invalidMessage }
            func optional(_ name: String) throws -> String? {
                guard let value = fields[name] else { return nil }
                guard let text = value.string else { throw BridgeError.invalidMessage }
                return text
            }
            let candidate = Terminal(kind: kind, paneSelector: selector, socket: try optional("socket"), app: try optional("app"))
            guard candidate.isValid else { throw BridgeError.invalidMessage }
            terminal = candidate
        }
        return Self(version: 1, eventID: eventID, agent: agent, sessionID: session,
                    hookEventName: hook, observedAtMs: timestamp, turnID: turn,
                    toolUseID: toolID, toolName: tool, cwd: cwd, terminal: terminal,
                    promptPreview: promptPreview, replyPreview: replyPreview, agentID: agentID,
                    contextRemainingPercent: remaining)
    }

    public func frame() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        var data = try encoder.encode(self)
        data.append(10)
        guard data.count <= Self.frameLimit else { throw BridgeError.invalidMessage }
        return data
    }

    /// Only projects allowlisted fields. Never reads transcripts or invokes an agent.
    public static func project(rawHook: Data, agent: Agent, paneSelector: String? = nil) throws -> Self {
        try project(rawHook: rawHook, agent: agent, terminal: ottyTerminal(paneSelector), deadline: nil)
    }

    public static func project(rawHook: Data, agent: Agent, terminal: Terminal?) throws -> Self {
        try project(rawHook: rawHook, agent: agent, terminal: terminal, deadline: nil)
    }

    static func project(rawHook: Data, agent: Agent, paneSelector: String?, deadline: UInt64?) throws -> Self {
        try project(rawHook: rawHook, agent: agent, terminal: ottyTerminal(paneSelector), deadline: deadline)
    }

    static func ottyTerminal(_ paneSelector: String?) -> Terminal? {
        paneSelector.map { Terminal(kind: .otty, paneSelector: $0) }
    }

    static func rawFields(_ rawHook: Data, deadline: UInt64?) throws -> [String: JSONValue] {
        guard rawHook.count <= rawHookLimit else { throw BridgeError.invalidMessage }
        var parser = StrictJSON(data: rawHook, maxDepth: 64, deadline: deadline)
        guard case .object(let source) = try parser.parse() else { throw BridgeError.invalidMessage }
        return source
    }

    static func projected(_ sourceFields: [String: JSONValue], agent: Agent, observedAtMs: Int64,
                          terminal: Terminal?) throws -> Self {
        var fields = sourceFields
        fields["version"] = .number("1")
        fields["event_id"] = .string(UUID().uuidString.lowercased())
        fields["agent"] = .string(agent.rawValue)
        fields["observed_at_ms"] = .number(String(observedAtMs))
        if let terminal {
            var object: [String: JSONValue] = ["kind": .string(terminal.kind.rawValue),
                                               "pane_selector": .string(terminal.paneSelector)]
            if let socket = terminal.socket { object["socket"] = .string(socket) }
            if let app = terminal.app { object["app"] = .string(app) }
            fields["terminal"] = .object(object)
        }
        return try validate(.object(fields))
    }

    /// Collapses whitespace, drops control and format characters, and bounds length.
    /// Returns nil for anything that is not non-empty text, so no other JSON type can pass through.
    static func preview(_ value: JSONValue?) -> JSONValue? {
        guard let text = value?.string else { return nil }
        var scalars = String.UnicodeScalarView()
        var pendingSpace = false
        for scalar in text.unicodeScalars {
            let category = scalar.properties.generalCategory
            if scalar.properties.isWhitespace || category == .control {
                pendingSpace = !scalars.isEmpty
                continue
            }
            if category == .surrogate || category == .format { continue }
            if pendingSpace { scalars.append(" ") }
            pendingSpace = false
            scalars.append(scalar)
        }
        var preview = String(scalars)
        guard !preview.isEmpty else { return nil }
        if preview.count > previewCharacterLimit {
            preview = String(preview.prefix(previewCharacterLimit - 1)) + "…"
        }
        while preview.utf8.count > previewByteLimit {
            preview = String(preview.dropLast(2)) + "…"
        }
        return .string(preview)
    }

    static func validString(_ text: String, limit: Int) -> Bool {
        !text.isEmpty && text.utf8.count <= limit && !text.unicodeScalars.contains {
            $0.properties.generalCategory == .control || $0.properties.generalCategory == .surrogate
        }
    }
}
