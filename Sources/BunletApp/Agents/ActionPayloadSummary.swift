import Foundation

/// Turns a tool-call JSON payload into a scannable headline plus a pretty-printed raw fallback,
/// so users can review approvals without parsing JSON keys first.
struct ActionPayloadSummary: Equatable {
    let label: String?
    let headline: String?
    let note: String?
    let rawJSON: String

    static func parse(toolName: String?, input: Data?) -> ActionPayloadSummary {
        guard let input,
              let object = try? JSONSerialization.jsonObject(with: input),
              let formatted = try? JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys]) else {
            return ActionPayloadSummary(label: nil, headline: nil, note: nil, rawJSON: "Details unavailable.")
        }
        let raw = String(decoding: formatted, as: UTF8.self)
        guard let dictionary = object as? [String: Any] else {
            return ActionPayloadSummary(label: nil, headline: nil, note: nil, rawJSON: raw)
        }
        if toolName == "Permission", let action = dictionary["action"] as? String,
           let resources = dictionary["resources"] as? [String], !resources.isEmpty {
            let targets = resources.map { String(reflecting: $0) }.joined(separator: ", ")
            return ActionPayloadSummary(label: "Permission", headline: action + " " + targets, note: nil, rawJSON: raw)
        }
        let note = string(in: dictionary, keys: ["description", "reason", "explanation"])
        let candidates: [(label: String, keys: [String])] = [
            ("Command", ["command", "cmd", "script"]),
            ("File", ["file_path", "path", "notebook_path", "target_file"]),
            ("URL", ["url", "uri"]),
            ("Search", ["pattern", "query", "search_term"]),
            ("Prompt", ["prompt", "message"])
        ]
        for candidate in candidates {
            if let value = string(in: dictionary, keys: candidate.keys) {
                let cleanNote = note == value ? nil : note
                return ActionPayloadSummary(label: candidate.label, headline: value, note: cleanNote, rawJSON: raw)
            }
        }
        if let note {
            return ActionPayloadSummary(label: toolName, headline: note, note: nil, rawJSON: raw)
        }
        return ActionPayloadSummary(label: nil, headline: nil, note: nil, rawJSON: raw)
    }

    private static func string(in dictionary: [String: Any], keys: [String]) -> String? {
        for key in keys {
            if let value = dictionary[key] as? String {
                let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty { return value }
            }
        }
        return nil
    }
}
