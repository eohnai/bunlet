import Foundation
import SessionState

/// Project identity comes from the reported working directory. Equal folder names can belong to different projects.
struct IslandSessionList {
    enum SectionID: Hashable {
        case flat
        case project(String)

        var title: String {
            switch self {
            case .flat: ""
            case .project(let path): path.isEmpty ? "Project not observed" : (path as NSString).lastPathComponent
            }
        }
    }

    struct Section: Identifiable {
        let id: SectionID
        let sessions: [SessionSnapshot]
    }

    let sections: [Section]
    var rows: [SessionSnapshot] { sections.flatMap(\.sessions) }

    init(listed: [SessionSnapshot], grouped: Bool) {
        let ordered = NotchPresentation.ordered(listed)
        guard grouped else {
            sections = [Section(id: .flat, sessions: ordered)]
            return
        }

        var order: [SectionID] = []
        var members: [SectionID: [SessionSnapshot]] = [:]
        for session in ordered {
            let id = SectionID.project(session.projectPath ?? "")
            if members[id] == nil { order.append(id) }
            members[id, default: []].append(session)
        }
        sections = order.map { Section(id: $0, sessions: members[$0, default: []]) }
    }
}
