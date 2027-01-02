import HookReplies
import Foundation
import SwiftUI

/// Approval controls only. Verified question offers have a separate island destination.
struct LocalActionView: View {
    let snapshot: ActionSnapshot
    let controller: LocalActionController
    var onOpen: (() -> Void)?
    @State private var expanded = false

    var body: some View {
        if snapshot.offer.kind == .permission {
            VStack(alignment: .leading, spacing: 6) {
                preview
                if snapshot.phase == .available {
                    // Each button fits its label, so they stay under the command. A narrow host shares its width instead.
                    ViewThatFits(in: .horizontal) {
                        approvalButtons.fixedSize(horizontal: true, vertical: false)
                        approvalButtons
                    }
                } else if let status = Self.status(choice: snapshot.choice, phase: snapshot.phase, viaPlugin: snapshot.offer.provider == .opencode) {
                    Text(status)
                        .font(BunletFont.caption)
                        .foregroundStyle(snapshot.phase == .uncertain ? IslandPalette.attention : IslandPalette.mutedText)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .onExitCommand { controller.cancel(snapshot.id) }
        }
    }

    // MARK: Preview

    /// One line by default, cut in the middle so the end of a command stays visible. When it does not fit, a chevron
    /// expands it in place. The text is selectable, and nothing here returns to the session.
    @ViewBuilder private var preview: some View {
        let summary = ActionPayloadSummary.parse(toolName: snapshot.offer.toolName, input: snapshot.offer.input)
        let line = Self.previewLine(summary, toolName: snapshot.offer.toolName)
        if expanded {
            HStack(alignment: .top, spacing: 6) {
                ScrollView {
                    previewText(Self.previewFull(summary, toolName: snapshot.offer.toolName))
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxHeight: 64)
                .fixedSize(horizontal: false, vertical: true)
                chevron(expanded: true)
            }
        } else {
            ViewThatFits(in: .horizontal) {
                previewText(line).lineLimit(1).fixedSize(horizontal: true, vertical: false)
                HStack(spacing: 6) {
                    previewText(line)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    chevron(expanded: false)
                }
            }
        }
    }

    private func previewText(_ text: String) -> some View {
        Text(verbatim: text)
            .font(BunletFont.label.monospaced())
            .foregroundStyle(IslandPalette.primaryText)
            .textSelection(.enabled)
    }

    private func chevron(expanded: Bool) -> some View {
        Button { self.expanded.toggle() } label: {
            Image(systemName: expanded ? "chevron.up" : "chevron.down")
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(IslandPalette.mutedText)
                .frame(width: 16, height: 14)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(expanded ? "Show one line" : "Show the full request")
        .accessibilityLabel(expanded ? "Show one line" : "Show the full request")
    }

    /// One line: the command, tool and path, URL or search, else the tool name. Newlines collapse so the row height stays fixed.
    static func previewLine(_ summary: ActionPayloadSummary, toolName: String?) -> String {
        let text = summary.headline ?? toolName ?? "Tool request"
        let words = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        return prefix(summary, toolName: toolName) + (words.isEmpty ? (toolName ?? "Tool request") : words)
    }

    /// The expanded preview keeps the original line breaks.
    static func previewFull(_ summary: ActionPayloadSummary, toolName: String?) -> String {
        guard let headline = summary.headline?.trimmingCharacters(in: .whitespacesAndNewlines), !headline.isEmpty else {
            return toolName ?? "Tool request"
        }
        return prefix(summary, toolName: toolName) + headline
    }

    /// A path alone does not say whether the agent will read or change the file, so the tool name comes first.
    private static func prefix(_ summary: ActionPayloadSummary, toolName: String?) -> String {
        switch summary.label {
        case "Command": "$ "
        case "File": toolName.map { $0 + " " } ?? ""
        default: ""
        }
    }

    // MARK: Buttons

    private var approvalButtons: some View {
        HStack(spacing: 6) {
            Button("Allow once") { controller.send(snapshot.id, choice: .approveOnce) }
            .buttonStyle(IslandButtonStyle(kind: .allow))
            if snapshot.offer.canAllowAlways {
                Button("Always allow") { controller.send(snapshot.id, choice: .allowAlways) }
                .buttonStyle(IslandButtonStyle(kind: .allowAlways))
                .help(Self.ruleDescription(snapshot.offer.permissionSuggestions))
            }
            if snapshot.offer.canDeny {
                Button("Deny") { controller.send(snapshot.id, choice: .deny) }
                .buttonStyle(IslandButtonStyle(kind: .deny))
            }
            if let onOpen {
                let title = "Open in " + snapshot.offer.provider.displayName
                Button {
                    controller.cancel(snapshot.id)
                    onOpen()
                } label: {
                    Label(title, systemImage: "arrow.up.forward.app")
                        .labelStyle(.iconOnly)
                }
                .buttonStyle(IslandButtonStyle(kind: .jump))
                .fixedSize()
                .help(title)
            }
        }
    }

    /// Names the rule Always allow saves, from Claude's own `permission_suggestions`, for example
    /// `Bash(git push:*)`. Bunlet returns the suggestions unchanged and only reads them for this text.
    static func ruleDescription(_ suggestions: Data?) -> String {
        let fallback = "Saves a rule in Claude Code"
        guard let suggestions,
              let entries = try? JSONSerialization.jsonObject(with: suggestions) as? [[String: Any]] else { return fallback }
        var parts: [String] = []
        for entry in entries {
            for rule in entry["rules"] as? [[String: Any]] ?? [] {
                guard let tool = rule["toolName"] as? String else { continue }
                if let content = rule["ruleContent"] as? String, !content.isEmpty {
                    parts.append("\(tool)(\(content))")
                } else {
                    parts.append(tool)
                }
            }
            for directory in entry["directories"] as? [String] ?? [] { parts.append("access to \(directory)") }
            if let mode = entry["mode"] as? String { parts.append("\(mode) mode") }
        }
        guard !parts.isEmpty else { return fallback }
        return "Saves in Claude Code: " + parts.prefix(3).joined(separator: ", ") + (parts.count > 3 ? ", …" : "")
    }

    // MARK: Status

    /// After a click the buttons go, and the row echoes the choice so the user can confirm what was sent.
    static func status(choice: ActionChoice?, phase: ActionPhase, viaPlugin: Bool = false) -> String? {
        if viaPlugin {
            switch phase {
            case .sending: return "Sending Allow once…"
            case .helperAcknowledged: return "Sent to OpenCode plugin. Waiting for OpenCode."
            case .uncertain: return "Delivery uncertain. Check OpenCode before trying again."
            default: return nil
            }
        }
        let chosen = switch choice {
        case .approveOnce: "Allowed once"
        case .allowAlways: "Always allowed"
        case .deny: "Denied"
        default: ""
        }
        guard phase == .uncertain else { return chosen.isEmpty ? nil : chosen }
        let warning = "Delivery uncertain. Check the terminal before trying again."
        return chosen.isEmpty ? warning : "\(chosen). \(warning)"
    }
}
