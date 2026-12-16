import EventBridge
import Foundation

extension IntegrationHealthProbe {
    static func readBundleVersion(_ bundleURL: URL, agent: Agent) -> IntegrationVersionEvidence {
        let plistURL = bundleURL.appendingPathComponent("Contents/Info.plist")
        guard let values = try? plistURL.resourceValues(forKeys: [.fileSizeKey]),
              let size = values.fileSize, size <= 1_048_576,
              let data = try? Data(contentsOf: plistURL),
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let version = plist["CFBundleShortVersionString"] as? String else {
            return .unavailable(.unreadable)
        }
        let label = agent == .cursor ? "grok-" + version : version
        return agent.isVersion(label) ? .reported(label) : .unavailable(.invalidOutput)
    }
}
