import EventBridge
import Foundation

enum ActivityItem: String, CaseIterable, Identifiable, Sendable {
    case claude, codex, antigravity

    var id: Self { self }
    var provider: Agent {
        switch self {
        case .claude: .claude
        case .codex: .codex
        case .antigravity: .antigravity
        }
    }
    var title: String { provider.displayName }
}

struct IslandActivityOptions: Equatable, Sendable {
    var enabled = true
    var progress = true
    private(set) var order = ActivityItem.allCases
    var selected = Set(ActivityItem.allCases)

    var items: [ActivityItem] { enabled ? order.filter(selected.contains) : [] }

    mutating func move(_ item: ActivityItem, to target: ActivityItem) {
        guard item != target, let index = order.firstIndex(of: target) else { return }
        order.removeAll { $0 == item }
        order.insert(item, at: index)
    }

    func available(providers: Set<Agent>) -> [ActivityItem] {
        items.filter { providers.contains($0.provider) }
    }

    private static let key = "island.activity.bar"

    init() {}

    init(defaults: UserDefaults) {
        guard let values = defaults.dictionary(forKey: Self.key) else {
            for item in [ActivityItem.claude, .codex] {
                if defaults.object(forKey: "island.topRow." + item.rawValue + "Limits") as? Bool == false {
                    selected.remove(item)
                }
            }
            return
        }
        enabled = values["enabled"] as? Bool ?? true
        progress = values["progress"] as? Bool ?? true
        // All former built-in presets showed every quota. Only Custom used the saved selection.
        if let preset = values["preset"] as? String, preset != "Custom" { return }
        let names = values["order"] as? [String] ?? []
        let known = names.compactMap(ActivityItem.init(rawValue:))
        if Set(known).count == known.count {
            order = known + ActivityItem.allCases.filter { !known.contains($0) }
        }
        if let selection = values["selected"] as? [String] {
            selected = Set(selection.compactMap(ActivityItem.init(rawValue:)))
        }
    }

    func save(to defaults: UserDefaults) {
        let values: [String: Any] = ["enabled": enabled, "progress": progress, "preset": "Custom",
                                     "order": order.map(\.rawValue), "selected": order.filter(selected.contains).map(\.rawValue)]
        defaults.set(values, forKey: Self.key)
    }
}
