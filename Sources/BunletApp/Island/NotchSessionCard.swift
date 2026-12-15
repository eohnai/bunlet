import AppKit
import EventBridge
import SessionState
import SwiftUI

/// A session row with warm hover/selection feedback, clear primary identity, and quiet telemetry.
struct NotchSessionCard: View {
    let snapshot: SessionSnapshot
    let presentation: NotchCardPresentation
    let nowMs: Int64
    let isActive: Bool
    let detailsOpen: Bool
    var animates = true
    var isPinned = false
    var onTogglePin: (() -> Void)?
    var onJump: (() -> Void)? = nil
    /// Hides the row until the session reports new activity (decision 0030).
    var onRemove: (() -> Void)? = nil
    let onToggleDetails: () -> Void
    @State private var hovering = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var statusWord: (String, Color)? {
        switch snapshot.status {
        case .ended: ("Ended", IslandPalette.mutedText)
        case .responseReady where snapshot.turnFailed: ("Failed", IslandPalette.failed)
        case .idle, .working, .questionNeeded, .approvalNeeded, .responseReady: nil
        }
    }

    private var spokenStatus: String {
        switch snapshot.status {
        case .idle: "Observed idle"
        case .working: "Working"
        case .questionNeeded: "Answer needed"
        case .approvalNeeded: "Approval needed"
        case .responseReady: snapshot.turnFailed ? "Turn failed" : "Response ready"
        case .ended: "Ended"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 10) {
                IslandPhaseIcon(status: snapshot.status, failed: snapshot.turnFailed,
                                size: 30, animates: animates)
                VStack(alignment: .leading, spacing: 3) {
                    headline
                    SessionMetadata(snapshot: snapshot, active: animates, pinned: isPinned, detailsOpen: detailsOpen)
                    if let prompt = NotchPresentation.displayText(snapshot.latestPrompt, cwd: snapshot.projectPath) {
                        Text("You: \(prompt)")
                            .font(BunletFont.label)
                            .foregroundStyle(isActive ? IslandPalette.secondaryText : IslandPalette.mutedText)
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                    if snapshot.status == .responseReady,
                       let activity = NotchPresentation.displayText(snapshot.lastReply, cwd: snapshot.projectPath) {
                        Text(activity)
                            .font(BunletFont.label)
                            .foregroundStyle(isActive ? IslandPalette.secondaryText : IslandPalette.dimText)
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(rowFill, in: RoundedRectangle(cornerRadius: 10))
            .overlay {
                if isActive {
                    RoundedRectangle(cornerRadius: 10)
                        .strokeBorder(IslandPalette.rowSelectedBorder, lineWidth: 1)
                }
            }
            .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: hovering)
            .contentShape(RoundedRectangle(cornerRadius: 10))
            .onTapGesture { (onJump ?? onToggleDetails)() }
            .onHover { hovering = $0 }
            .contextMenu {
                if let onTogglePin {
                    Button(isPinned ? "Unpin session" : "Pin session",
                           systemImage: isPinned ? "pin.slash" : "pin", action: onTogglePin)
                    AttentionSessionMenu(key: snapshot.key)
                }
                Button(detailsOpen ? "Hide details" : "Show details", action: onToggleDetails)
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel(accessibilityLabel)
            .accessibilityAddTraits(.isButton)
            .accessibilityHint(onJump == nil ? "Shows session details" : "Returns to the session")
            .accessibilityAction(named: detailsOpen ? "Hide details" : "Show details", onToggleDetails)
            .accessibilityAction(named: "Remove from list") { onRemove?() }

            if detailsOpen { details }
        }
    }

    private var rowFill: Color {
        if isActive { return IslandPalette.rowSelectedFill }
        if hovering { return IslandPalette.rowHoverFill }
        return .clear
    }

    private var headline: some View {
        HStack(spacing: 8) {
            HStack(spacing: 6) {
                ProviderBadge(agent: snapshot.key.agent)
                Text(presentation.folderName)
                    .font(BunletFont.title)
                    .foregroundStyle(IslandPalette.primaryText)
                    .lineLimit(1)
                    .truncationMode(.middle)
                if let shortID = presentation.shortSessionID {
                    IslandChip(text: shortID)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 6) {
                if let (word, color) = statusWord {
                    IslandChip(text: word, color: color, fill: color.opacity(0.14))
                }
                if snapshot.runningSubagents > 0 {
                    IslandChip(text: snapshot.runningSubagents == 1 ? "1 subagent" : "\(snapshot.runningSubagents) subagents")
                        .help("Subagents running in this turn")
                }
                if let timer = presentation.timer {
                    IslandChip(text: NotchPresentation.timerText(seconds: timer.elapsedSeconds(at: nowMs)),
                               color: IslandPalette.secondaryText, numeric: true)
                }
                rowActionIcon("ellipsis", active: detailsOpen, label: detailsOpen ? "Hide session details" : "Show session details",
                              action: onToggleDetails)
                    .opacity(hovering || detailsOpen || isActive ? 1 : 0.45)
                if let onRemove {
                    rowActionIcon("trash", active: false, label: "Remove session from list", action: onRemove)
                        .opacity(hovering || isActive ? 1 : 0)
                        .help("Remove from list until it has new activity")
                }
            }
            .fixedSize()
        }
    }

    private func rowActionIcon(_ systemImage: String, active: Bool, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(BunletFont.badge)
                .foregroundStyle(active ? IslandPalette.primaryText : IslandPalette.mutedText)
                .frame(width: 20, height: 20)
                .background(active ? IslandPalette.warmIvory.opacity(0.14) : IslandPalette.warmIvory.opacity(0.06),
                            in: RoundedRectangle(cornerRadius: 5))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(snapshot.projectPath.flatMap { $0.isEmpty ? nil : $0 } ?? "Project not observed")
            if let onTogglePin {
                Button(isPinned ? "Unpin session" : "Pin session",
                       systemImage: isPinned ? "pin.slash" : "pin", action: onTogglePin)
                    .buttonStyle(.borderless)
            }
            if let host = SessionHost.name(snapshot.terminal) {
                Text("Runs in \(host)")
            }
            Text("Session: \(snapshot.key.sessionID)")
            if let receipt = snapshot.receiptWallMs {
                Text("Updated: \(Date(timeIntervalSince1970: Double(receipt) / 1000).formatted())")
            }
            SessionActivityList(snapshot: snapshot)
        }
        .font(BunletFont.caption)
        .foregroundStyle(IslandPalette.mutedText)
        .textSelection(.enabled)
        .padding(.leading, 48)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var accessibilityLabel: String {
        var parts = [snapshot.key.agent.displayName, presentation.folderName, spokenStatus]
        if let host = SessionHost.name(snapshot.terminal) { parts.append("in \(host)") }
        if let timer = presentation.timer {
            parts.append("Prompt duration \(NotchPresentation.timerText(seconds: timer.elapsedSeconds(at: nowMs)))")
        }
        if snapshot.runningSubagents > 0 { parts.append("\(snapshot.runningSubagents) subagents running") }
        return parts.joined(separator: ", ")
    }
}

/// The provider's logo, when one is bundled, beside its name in its color on a soft tinted fill.
struct ProviderBadge: View {
    let agent: Agent
    let logo: NSImage?

    init(agent: Agent) {
        self.init(agent: agent, logo: ProviderLogo.bundled[agent])
    }

    init(agent: Agent, logo: NSImage?) {
        self.agent = agent
        self.logo = logo
    }

    var body: some View {
        let color = switch agent {
        case .codex: IslandPalette.codex
        case .claude: IslandPalette.claude
        case .cursor: IslandPalette.cursor
        case .antigravity: IslandPalette.antigravity
        case .opencode: IslandPalette.opencode
        }
        HStack(spacing: 4) {
            if let logo {
                ProviderIcon(agent: agent, image: logo, size: 13)
            }
            Text(agent.displayName)
                .font(BunletFont.badge)
                .foregroundStyle(color)
                .padding(.horizontal, 5)
                .padding(.vertical, 1)
                .background(color.opacity(0.15), in: RoundedRectangle(cornerRadius: 4))
        }
        .fixedSize()
    }
}

/// A small metadata chip.
struct IslandChip: View {
    let text: String
    var color: Color = IslandPalette.mutedText
    var fill: Color = IslandPalette.chipFill
    var numeric = false

    var body: some View {
        Text(text)
            .font(numeric ? BunletFont.metric : BunletFont.badge)
            .monospacedDigit()
            .foregroundStyle(color)
            .padding(.horizontal, 5)
            .padding(.vertical, 1)
            .background(fill, in: RoundedRectangle(cornerRadius: 4))
            .lineLimit(1)
            .fixedSize()
    }
}
