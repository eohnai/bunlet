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
    var reminderID: UUID? = nil
    var showsProject = true
    var animates = true
    var isPinned = false
    var onTogglePin: (() -> Void)?
    var onJump: (() -> Void)? = nil
    /// Hides the row until the session reports new activity (decision 0030).
    var onRemove: (() -> Void)? = nil
    let onToggleDetails: () -> Void
    var actions: LocalActionController? = nil
    var settings: BunletSettings? = nil
    /// The approval the island's shortcuts answer. Only that approval shows keycaps.
    var shortcutTarget: UUID? = nil
    var onQuestion: ((UUID) -> Void)?
    @State private var hovering = false
    @State private var workspace: SessionWorkspace?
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
        let requests = SessionRowActions(session: snapshot, offers: actions?.store.snapshots ?? [],
                                         canAnswerQuestions: onQuestion != nil)
        let hasQuestions = onQuestion != nil && !requests.questions.isEmpty
        let hasApprovals = actions != nil && !requests.approvals.isEmpty
        let cardShape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 10) {
                phaseIcon
                    .allowsHitTesting(!hasQuestions && !hasApprovals)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        guard !hasQuestions && !hasApprovals else { return }
                        (onJump ?? onToggleDetails)()
                    }
                VStack(alignment: .leading, spacing: 0) {
                    header(terminal: requests.terminal, hasQuestion: hasQuestions, hasFooter: hasQuestions || hasApprovals)
                    if let onQuestion, !requests.questions.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            ForEach(requests.questions) { request in
                                QuestionPreview(text: request.offer.questions.first?.question ?? "Question",
                                                count: request.offer.questions.count, agentName: request.offer.provider.displayName,
                                                reminding: reminderID == request.id) { onQuestion(request.id) }
                            }
                        }
                        .padding(.top, 10)
                        .padding(.bottom, 10)
                    }
                    if let actions, !requests.approvals.isEmpty {
                        // Outside the header so clicking a button never returns to the session.
                        VStack(alignment: .leading, spacing: 8) {
                            ForEach(requests.approvals) { action in
                                LocalActionView(snapshot: action, controller: actions, settings: settings,
                                                isShortcutTarget: action.id == shortcutTarget, onOpen: onJump)
                            }
                        }
                        .padding(.top, 8)
                        .padding(.bottom, 10)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.leading, 10)
            .padding(.trailing, 12)
            .background(rowFill(waiting: requests.waiting), in: cardShape)
            .overlay {
                // A request the user can still act on outranks selection.
                if requests.waiting || isActive {
                    cardShape
                        .strokeBorder(borderColor(waiting: requests.waiting), lineWidth: 1)
                        .allowsHitTesting(false)
                }
            }
            .onHover { hovering = $0 }
            .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: hovering)
            .modifier(SessionWorkspaceTask(path: animates ? snapshot.projectPath : nil, turn: snapshot.turnStartedAtMs,
                                           detailsOpen: detailsOpen, workspace: $workspace))
            if detailsOpen { details }
        }
    }

    private var phaseIcon: some View {
        IslandPhaseIcon(status: snapshot.status, failed: snapshot.turnFailed, size: 30, animates: animates)
    }

    // Only the header navigates. Approval buttons and question actions keep their own gestures and focus.
    private func header(terminal: [SessionRequest], hasQuestion: Bool, hasFooter: Bool) -> some View {
        let showMetadata = SessionMetadata.hasContent(workspace: workspace, pinned: isPinned,
                                                      contextRemainingPercent: snapshot.contextRemainingPercent)
        return VStack(alignment: .leading, spacing: 3) {
            headline
            if showMetadata {
                SessionMetadata(workspace: workspace, pinned: isPinned,
                                contextRemainingPercent: snapshot.contextRemainingPercent)
            }
            if let prompt = NotchPresentation.displayText(snapshot.latestPrompt, cwd: snapshot.projectPath) {
                Text("You: \(prompt)")
                    .font(BunletFont.label)
                    .foregroundStyle(isActive && !hasQuestion ? IslandPalette.secondaryText : IslandPalette.mutedText)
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
            ForEach(terminal, id: \.eventID) { request in
                TerminalRequestLine(request: request, agent: snapshot.key.agent, opensSession: onJump != nil)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 10)
        .padding(.bottom, hasFooter ? 0 : 10)
        .contentShape(Rectangle())
        .onTapGesture { (onJump ?? onToggleDetails)() }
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
    }

    private func rowFill(waiting: Bool) -> Color {
        if waiting {
            return IslandPalette.attention.opacity(isActive ? 0.085 : hovering ? 0.065 : 0.045)
        }
        if isActive { return IslandPalette.rowSelectedFill }
        if hovering { return IslandPalette.rowHoverFill }
        return .clear
    }

    private func borderColor(waiting: Bool) -> Color {
        if waiting { return IslandPalette.attention.opacity(isActive ? 0.45 : 0.34) }
        return IslandPalette.rowSelectedBorder
    }

    private var headline: some View {
        HStack(spacing: 8) {
            HStack(spacing: 6) {
                ProviderBadge(agent: snapshot.key.agent)
                if showsProject {
                    Text(presentation.folderName)
                        .font(BunletFont.title)
                        .foregroundStyle(IslandPalette.primaryText)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                if let shortID = presentation.shortSessionID {
                    Text(shortID).font(BunletFont.caption).monospacedDigit()
                        .foregroundStyle(IslandPalette.mutedText).lineLimit(1)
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
                    Text(NotchPresentation.timerText(seconds: timer.elapsedSeconds(at: nowMs)))
                        .font(BunletFont.metric).foregroundStyle(IslandPalette.secondaryText)
                }
                RowActionIcon(systemImage: "ellipsis", active: detailsOpen, destructive: false,
                              label: detailsOpen ? "Hide session details" : "Show session details",
                              action: onToggleDetails)
                    .opacity(hovering || detailsOpen || isActive ? 1 : 0)
                if let onRemove {
                    RowActionIcon(systemImage: "trash", active: false, destructive: true,
                                  label: "Remove session from list", action: onRemove)
                        .opacity(hovering || isActive ? 1 : 0)
                        .help("Remove from list until it has new activity")
                }
            }
            .fixedSize()
        }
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
        .padding(.leading, 50)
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
