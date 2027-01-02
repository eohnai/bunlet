import Foundation
import Observation
import SessionState

/// Projects the user keeps at the top. Chats come and go, so the pin belongs to the project and survives a restart.
@MainActor
@Observable
final class SessionPins {
    private static let key = "island.pinnedProjects"
    @ObservationIgnored private let defaults: UserDefaults
    private(set) var projects: Set<String>

    init(defaults: UserDefaults) {
        self.defaults = defaults
        projects = Set(defaults.stringArray(forKey: Self.key) ?? [])
    }

    /// Sessions without a directory come from unrelated projects, so they have nothing to pin.
    static func project(of session: SessionSnapshot) -> String? {
        session.projectPath.flatMap { $0.isEmpty ? nil : $0 }
    }

    func contains(_ session: SessionSnapshot) -> Bool {
        Self.project(of: session).map(projects.contains) ?? false
    }

    func toggle(_ project: String) {
        if !projects.insert(project).inserted { projects.remove(project) }
        defaults.set(projects.sorted(), forKey: Self.key)
    }

    /// Nil when the session has no project to pin.
    func toggleAction(for session: SessionSnapshot) -> (() -> Void)? {
        Self.project(of: session).map { project in { self.toggle(project) } }
    }
}
