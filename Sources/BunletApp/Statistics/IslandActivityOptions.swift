import EventBridge
import Foundation

enum ActivityItem: String, CaseIterable, Identifiable, Sendable {
    case claude, codex, antigravity, cpu, gpu, memory, output, cost

    var id: Self { self }

    var provider: Agent? {
        switch self {
        case .claude: .claude
        case .codex: .codex
        case .antigravity: .antigravity
        default: nil
        }
    }

    var title: String {
        switch self {
        case .claude: "Claude Code"
        case .codex: "Codex"
        case .antigravity: "Antigravity"
        case .cpu: "CPU"
        case .gpu: "GPU"
        case .memory: "RAM"
        case .output: "Output speed"
        case .cost: "Estimated cost today"
        }
    }
}

enum ActivityPreset: String, CaseIterable {
    case minimal = "Minimal", balanced = "Balanced", developer = "Developer", custom = "Custom"

    var items: Set<ActivityItem> {
        let limits: Set<ActivityItem> = [.claude, .codex, .antigravity]
        switch self {
        case .minimal: return limits
        case .balanced: return limits.union([.memory, .output])
        case .developer: return Set(ActivityItem.allCases).subtracting([.cost])
        case .custom: return []
        }
    }
}

struct IslandActivityOptions: Equatable, Sendable {
    var enabled = true
    var progress = true
    private var customOrder = ActivityItem.allCases
    private var customSelection: Set<ActivityItem>?
    var preset: ActivityPreset = .balanced {
        didSet {
            if preset == .custom && customSelection == nil { customSelection = oldValue.items }
        }
    }

    var order: [ActivityItem] { preset == .custom ? customOrder : ActivityItem.allCases }
    var selected: Set<ActivityItem> {
        get { preset == .custom ? customSelection ?? ActivityPreset.balanced.items : preset.items }
        set {
            if preset != .custom { customOrder = ActivityItem.allCases }
            customSelection = newValue
            preset = .custom
        }
    }

    var items: [ActivityItem] { enabled ? order.filter(selected.contains) : [] }
    var needsMac: Bool { !selected.isDisjoint(with: [.cpu, .gpu, .memory]) && enabled }

    mutating func move(_ item: ActivityItem, to target: ActivityItem) {
        guard item != target, let index = order.firstIndex(of: target) else { return }
        if preset != .custom {
            customSelection = selected
            customOrder = order
            preset = .custom
        }
        customOrder.removeAll { $0 == item }
        customOrder.insert(item, at: index)
    }

    func available(providers: Set<Agent>, counting: Bool, priced: Bool) -> [ActivityItem] {
        items.filter { item in
            if let provider = item.provider { return providers.contains(provider) }
            switch item {
            case .output: return counting
            case .cost: return counting && priced
            default: return true
            }
        }
    }

    private static let key = "island.activity.bar"

    init() {}

    init(defaults: UserDefaults) {
        if let values = defaults.dictionary(forKey: Self.key) {
            enabled = values["enabled"] as? Bool ?? true
            progress = values["progress"] as? Bool ?? true
            let names = values["order"] as? [String] ?? []
            let known = names.compactMap(ActivityItem.init(rawValue:))
            if Set(known).count == known.count {
                customOrder = known + ActivityItem.allCases.filter { !known.contains($0) }
            }
            let selection = (values["selected"] as? [String]).map { Set($0.compactMap(ActivityItem.init(rawValue:))) }
            if let raw = values["preset"] as? String, let saved = ActivityPreset(rawValue: raw) {
                preset = saved
                customSelection = selection
            } else {
                migrate(selection ?? ActivityPreset.balanced.items)
            }
            return
        }
        var legacy = ActivityPreset.balanced.items
        // The previous master switch controlled only the Mac and speed readings.
        let oldBar = defaults.object(forKey: "island.activity.enabled") as? Bool
        if let oldBar {
            legacy = ActivityPreset.minimal.items
            if oldBar {
                for item in [ActivityItem.cpu, .gpu, .memory, .output] {
                    if defaults.object(forKey: "island.activity." + item.rawValue) as? Bool != false {
                        legacy.insert(item)
                    }
                }
            }
        }
        for item in [ActivityItem.claude, .codex] {
            if defaults.object(forKey: "island.topRow." + item.rawValue + "Limits") as? Bool == false {
                legacy.remove(item)
            }
        }
        migrate(legacy)
    }

    private mutating func migrate(_ selection: Set<ActivityItem>) {
        if customOrder == ActivityItem.allCases,
           let match = ActivityPreset.allCases.first(where: { $0 != .custom && $0.items == selection }) {
            preset = match
        } else {
            customSelection = selection
            preset = .custom
        }
    }

    func save(to defaults: UserDefaults) {
        var values: [String: Any] = ["enabled": enabled, "progress": progress, "preset": preset.rawValue,
                                     "order": customOrder.map(\.rawValue)]
        if let customSelection {
            values["selected"] = customOrder.filter(customSelection.contains).map(\.rawValue)
        }
        defaults.set(values, forKey: Self.key)
    }
}
