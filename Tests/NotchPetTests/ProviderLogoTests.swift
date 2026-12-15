import EventBridge
import AppKit
import Testing
@testable import NotchPet

@MainActor
struct ProviderLogoTests {
    private let sourceDirectory = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("Sources/BunletApp/Resources/Logos")

    private func withApp(logos: [String], _ check: (Bundle, URL) throws -> Void) throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("notch-pet-logo-tests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        let contents = directory.appendingPathComponent("Fixture.app/Contents")
        let resources = contents.appendingPathComponent("Resources/NotchPet_NotchPet.bundle")
        try FileManager.default.createDirectory(at: resources, withIntermediateDirectories: true)
        let info = ["CFBundleIdentifier": "test.notch-pet.provider-logos", "CFBundlePackageType": "APPL"]
        try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
            .write(to: contents.appendingPathComponent("Info.plist"))
        for name in logos {
            try FileManager.default.copyItem(at: sourceDirectory.appendingPathComponent(name),
                                             to: resources.appendingPathComponent(name))
        }
        let bundle = try #require(Bundle(url: contents.deletingLastPathComponent()))
        try check(bundle, resources)
    }

    @Test(arguments: Agent.allCases)
    func packagedLogosDecodeWithoutAnAppRootResourceBundle(provider: Agent) throws {
        try withApp(logos: ["codex.svg", "claude-code.svg", "cursor.svg", "antigravity.svg", "opencode-dark.svg"]) { bundle, _ in
            #expect(!FileManager.default.fileExists(
                atPath: bundle.bundleURL.appendingPathComponent("NotchPet_NotchPet.bundle").path))
            let image = try #require(ProviderLogo.image(for: provider, appBundle: bundle))
            // The 12-point activity bar icon needs 24 pixels on a Retina display.
            #expect(image.size.width >= 24)
            #expect(image.size.height >= 24)
            #expect(image.cgImage(forProposedRect: nil, context: nil, hints: nil) != nil)
        }
    }

    @Test func openCodeUsesSeparateArtworkForLightSettings() throws {
        try withApp(logos: ["opencode-light.svg"]) { bundle, _ in
            #expect(ProviderLogo.image(for: .opencode, appearance: .light, appBundle: bundle) != nil)
            #expect(ProviderLogo.image(for: .opencode, appearance: .dark, appBundle: bundle) == nil)
        }
        let light = try #require(ProviderLogo.bundledImage(for: .opencode, appearance: .light))
        let dark = try #require(ProviderLogo.bundledImage(for: .opencode, appearance: .dark))
        #expect(light.tiffRepresentation != dark.tiffRepresentation)
    }

    @Test func missingPackagedBundleDoesNotLoadADevelopmentLogo() throws {
        try withApp(logos: []) { bundle, resources in
            try FileManager.default.removeItem(at: resources)
            #expect(ProviderLogo.image(for: .codex, appBundle: bundle) == nil)
            #expect(ProviderLogo.image(for: .claude, appBundle: bundle) == nil)
        }
    }

    @Test func missingProviderLogoDoesNotBorrowTheOtherProvidersLogo() throws {
        try withApp(logos: ["codex.svg"]) { bundle, _ in
            #expect(ProviderLogo.image(for: .codex, appBundle: bundle) != nil)
            #expect(ProviderLogo.image(for: .claude, appBundle: bundle) == nil)
        }
    }

    @Test func invalidLogoReturnsNilForTheTextFallback() throws {
        try withApp(logos: []) { bundle, resources in
            try Data("invalid image".utf8).write(to: resources.appendingPathComponent("codex.svg"))
            #expect(ProviderLogo.image(for: .codex, appBundle: bundle) == nil)
        }
    }

    @Test func structuredPackagedResourceBundleLoadsItsOwnLogos() throws {
        try withApp(logos: ["codex.svg", "claude-code.svg"]) { bundle, resources in
            let nested = resources.appendingPathComponent("Contents/Resources")
            try FileManager.default.createDirectory(at: nested, withIntermediateDirectories: true)
            let info = ["CFBundleIdentifier": "test.notch-pet.structured-logos", "CFBundlePackageType": "BNDL"]
            try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
                .write(to: resources.appendingPathComponent("Contents/Info.plist"))
            for name in ["codex.svg", "claude-code.svg"] {
                try FileManager.default.moveItem(at: resources.appendingPathComponent(name), to: nested.appendingPathComponent(name))
            }
            #expect(ProviderLogo.image(for: .codex, appBundle: bundle) != nil)
            #expect(ProviderLogo.image(for: .claude, appBundle: bundle) != nil)
        }
    }
}
