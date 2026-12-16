import SessionState
import SwiftUI

struct SessionMetadata: View {
    let workspace: SessionWorkspace?
    let pinned: Bool
    let contextRemainingPercent: Int?

    static func hasContent(workspace: SessionWorkspace?, pinned: Bool, contextRemainingPercent: Int?) -> Bool {
        pinned || workspace != nil || contextRemainingPercent != nil
    }

    var body: some View {
        HStack(spacing: 8) {
            if pinned {
                Image(systemName: "pin.fill").accessibilityLabel("Pinned")
            }
            if let workspace {
                Label(workspace.branch, systemImage: "arrow.triangle.branch")
                    .truncationMode(.middle)
                    .help(workspace.branch)
                if workspace.isWorktree {
                    Text("Worktree").layoutPriority(1)
                }
            }
            if let percent = contextRemainingPercent {
                Text("\(percent)% context left").monospacedDigit().layoutPriority(1)
            }
        }
        .lineLimit(1)
        .font(BunletFont.caption)
        .foregroundStyle(IslandPalette.mutedText)
    }
}

/// Refreshes local Git metadata off the timer path without inserting an empty view into the card stack.
struct SessionWorkspaceTask: ViewModifier {
    let path: String?
    let turn: Int64?
    let detailsOpen: Bool
    @Binding var workspace: SessionWorkspace?

    private struct Lookup: Equatable {
        let path: String?
        let turn: Int64?
        let detailsOpen: Bool
    }

    func body(content: Content) -> some View {
        let lookup = Lookup(path: path, turn: turn, detailsOpen: detailsOpen)
        content.task(id: lookup) {
            guard let directory = lookup.path else {
                workspace = nil
                return
            }
            let result = await SessionWorkspace.lookup(directory: directory)
            if !Task.isCancelled { workspace = result }
        }
    }
}

struct SessionActivityList: View {
    let snapshot: SessionSnapshot

    var body: some View {
        if !snapshot.recentActivity.isEmpty {
            Text("Recent activity")
                .fontWeight(.semibold)
                .foregroundStyle(IslandPalette.secondaryText)
                .padding(.top, 4)
            ForEach(snapshot.recentActivity.reversed()) { event in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(Date(timeIntervalSince1970: Double(event.observedAtMs) / 1000),
                         format: .dateTime.hour().minute().second())
                        .monospacedDigit()
                    Text(title(event)).foregroundStyle(IslandPalette.secondaryText)
                    if event.runningSubagents > 0 {
                        Text(event.runningSubagents == 1 ? "1 subagent" : "\(event.runningSubagents) subagents")
                    }
                }
            }
        }
    }

    private func title(_ event: SessionActivity) -> String {
        switch event.status {
        case .idle: "Session started"
        case .working: event.toolName.map { "Using \($0)" } ?? "Working"
        case .approvalNeeded: event.toolName.map { "Approval requested for \($0)" } ?? "Approval requested"
        case .questionNeeded: "Answer requested"
        case .responseReady: event.turnFailed ? "Turn failed" : "Response ready"
        case .ended: "Session ended"
        }
    }
}
