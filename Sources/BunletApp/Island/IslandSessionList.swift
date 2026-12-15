import EventBridge
import Foundation
import SessionState

enum SessionGrouping: String {
    case project, agent, flat
}

/// Project identity comes from the reported working directory. Equal folder names can belong to different projects.
struct IslandSessionList {
    enum SectionID: Hashable {
        case flat
        case agent(Agent)
        case project(String)

        init(projectOf session: SessionSnapshot) {
            self = .project(session.projectPath ?? "")
        }

        var title: String {
            switch self {
            case .flat: ""
            case .agent(let agent): agent.displayName
            case .project(let path): path.isEmpty ? "Project not observed" : (path as NSString).lastPathComponent
            }
        }
    }

    struct Section: Identifiable {
        let id: SectionID
        let sessions: [SessionSnapshot]
        var isCollapsed = false

        var rows: [SessionSnapshot] { isCollapsed ? [] : sessions }
    }

    let sections: [Section]
    var rows: [SessionSnapshot] { sections.flatMap(\.rows) }

    func selection(_ key: SessionKey?) -> SessionKey? {
        if let key, rows.contains(where: { $0.key == key }) { return key }
        return rows.first?.key
    }

    func next(after selection: SessionKey?) -> SessionKey? {
        let keys = rows.map(\.key)
        guard let selection, let index = keys.firstIndex(of: selection) else { return keys.first }
        return keys[(index + 1) % keys.count]
    }

    init(listed: [SessionSnapshot], grouping: SessionGrouping, collapsed: Set<SectionID>, pins: Set<SessionKey>) {
        let ordered = NotchPresentation.ordered(listed)
            .sorted { left, right in
                let waiting = IslandPhase.dominant([left]) == .attention
                if waiting != (IslandPhase.dominant([right]) == .attention) { return waiting }
                return pins.contains(left.key) && !pins.contains(right.key)
            }
        guard grouping != .flat else {
            sections = [Section(id: .flat, sessions: ordered)]
            return
        }

        var order: [SectionID] = []
        var members: [SectionID: [SessionSnapshot]] = [:]
        for session in ordered {
            let id: SectionID = grouping == .agent ? .agent(session.key.agent) : SectionID(projectOf: session)
            if members[id] == nil { order.append(id) }
            members[id, default: []].append(session)
        }
        sections = order.map { Section(id: $0, sessions: members[$0, default: []], isCollapsed: collapsed.contains($0)) }
    }
}
