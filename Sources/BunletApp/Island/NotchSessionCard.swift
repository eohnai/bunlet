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
                    if let prompt = NotchPresentation.displayText(snapshot.latestPrompt, cwd: snapshot.projectPath) {
                        Text("You: \(prompt)")
                            .font(.system(size: 12))
                            .foregroundStyle(isActive ? IslandPalette.secondaryText : IslandPalette.mutedText)
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                    if let activity = activity {
                        Text(activity)
                            .font(.system(size: 11.5))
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
        let host = SessionHost.name(snapshot.terminal)
        // The pet panel is narrow. There the host label gives way before the folder name does.
        return ViewThatFits(in: .horizontal) {
            if let host { headline(host: host, titleIdeal: true) }
            headline(host: nil, titleIdeal: false)
        }
    }

    private func headline(host: String?, titleIdeal: Bool) -> some View {
        HStack(spacing: 8) {
            HStack(spacing: 6) {
                ProviderBadge(agent: snapshot.key.agent)
                Text(presentation.folderName)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(IslandPalette.primaryText)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .fixedSize(horizontal: titleIdeal, vertical: false)
                if let shortID = presentation.shortSessionID {
                    IslandChip(text: shortID, size: 10)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 6) {
                if let (word, color) = statusWord {
                    IslandChip(text: word, color: color, fill: color.opacity(0.14), size: 11)
                }
                if snapshot.runningSubagents > 0 {
                    IslandChip(text: snapshot.runningSubagents == 1 ? "1 subagent" : "\(snapshot.runningSubagents) subagents",
                               size: 11)
                        .help("Subagents running in this turn")
                }
                if let host {
                    Text(host)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(IslandPalette.mutedText)
                        .lineLimit(1)
                        .fixedSize()
                        .help("Runs in \(host)")
                }
                if let timer = presentation.timer {
                    IslandChip(text: NotchPresentation.timerText(seconds: timer.elapsedSeconds(at: nowMs)),
                               color: IslandPalette.secondaryText, size: 11, monospaced: true)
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
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(active ? IslandPalette.primaryText : IslandPalette.mutedText)
                .frame(width: 20, height: 20)
                .background(active ? IslandPalette.warmIvory.opacity(0.14) : IslandPalette.warmIvory.opacity(0.06),
                            in: RoundedRectangle(cornerRadius: 5))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    /// Current activity, else the last reply. The only activity evidence is the tool name.
    private var activity: String? {
        if snapshot.status == .working, let tool = snapshot.currentTool { return "Using \(tool)" }
        return NotchPresentation.displayText(snapshot.lastReply, cwd: snapshot.projectPath)
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(snapshot.projectPath.flatMap { $0.isEmpty ? nil : $0 } ?? "Project not observed")
            Text("Session: \(snapshot.key.sessionID)")
            if let receipt = snapshot.receiptWallMs {
                Text("Updated: \(Date(timeIntervalSince1970: Double(receipt) / 1000).formatted())")
            }
        }
        .font(.system(size: 11))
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
                Image(nsImage: logo)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 13, height: 13)
                    .accessibilityHidden(true)
            }
            Text(agent.displayName)
                .font(.system(size: 11, weight: .medium))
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
    var size: CGFloat = 11.5
    var monospaced = false

    var body: some View {
        Text(text)
            .font(.system(size: size, design: monospaced ? .monospaced : .default))
            .monospacedDigit()
            .foregroundStyle(color)
            .padding(.horizontal, 5)
            .padding(.vertical, 1)
            .background(fill, in: RoundedRectangle(cornerRadius: 4))
            .lineLimit(1)
            .fixedSize()
    }
}
