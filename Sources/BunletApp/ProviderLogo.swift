import EventBridge
import AppKit
import Pet
import SwiftUI

@MainActor
enum ProviderLogo {
    // Decode once rather than reading artwork on every countdown update.
    static let bundled: [Agent: NSImage] = {
        var images: [Agent: NSImage] = [:]
        for provider in Agent.allCases {
            images[provider] = image(for: provider)
        }
        return images
    }()

    private static let lightOpenCode = image(for: .opencode, appearance: .light)

    // Island and monitor surfaces are always dark. Settings follows its window appearance.
    static func bundledImage(for provider: Agent, appearance: ColorScheme) -> NSImage? {
        provider == .opencode && appearance == .light ? lightOpenCode : bundled[provider]
    }

    static func image(for provider: Agent, appearance: ColorScheme = .dark, appBundle: Bundle = .main) -> NSImage? {
        // Missing artwork still uses text.
        let directory = AppResourceDirectory.locate("NotchPet_NotchPet.bundle", in: appBundle,
                                                    otherwise: Bundle.module.resourceURL)
        let file: String = switch provider {
        case .codex: "codex.svg"
        case .claude: "claude-code.svg"
        case .cursor: "cursor.svg"
        case .antigravity: "antigravity.svg"
        case .opencode: appearance == .dark ? "opencode-dark.svg" : "opencode-light.svg"
        }
        guard let url = directory?.appendingPathComponent(file),
              let image = NSImage(contentsOf: url), image.isValid else { return nil }
        return image
    }
}

struct ProviderIcon: View {
    let agent: Agent
    let image: NSImage
    let size: CGFloat

    var body: some View {
        Image(nsImage: image)
            .resizable()
            .scaledToFit()
            .frame(width: size, height: size)
            // Compensate for the clear margin inside Google's view box without moving the label.
            .scaleEffect(agent == .antigravity ? 1.25 : 1)
            .accessibilityHidden(true)
    }
}
