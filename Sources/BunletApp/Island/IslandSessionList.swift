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

    init(listed: [SessionSnapshot], grouping: SessionGrouping, collapsed: Set<SectionID>, pins: Set<String>) {
        // Nothing goes above a pinned project, not even a request in another one.
        let all = NotchPresentation.ordered(listed)
        let isPinned = { (session: SessionSnapshot) in session.projectPath.map(pins.contains) ?? false }
        let ordered = all.filter(isPinned) + all.filter { !isPinned($0) }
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
