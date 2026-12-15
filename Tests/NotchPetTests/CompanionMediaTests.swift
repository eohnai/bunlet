import AppKit
import Testing
@testable import NotchPet

@MainActor
struct CompanionMediaTests {
    private struct Fixture {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        let suite = "bunlet-companion-\(UUID().uuidString)"
        let defaults: UserDefaults

        init() throws {
            defaults = try #require(UserDefaults(suiteName: suite))
        }

        func cleanUp() {
            defaults.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: folder)
        }
    }

    @Test func iconPersistsUntilResetAndInvalidReplacementLeavesItAlone() throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let media = CompanionMedia(defaults: fixture.defaults, folder: fixture.folder)
        let image = try #require(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 24, pixelsHigh: 24,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
            bytesPerRow: 0, bitsPerPixel: 0))
        image.setColor(.red, atX: 3, y: 4)
        let data = try #require(image.representation(using: .png, properties: [:]))
        try media.apply(data, to: .icon(.running))
        #expect(throws: CompanionMedia.Failure.self) { try media.apply(Data(), to: .icon(.running)) }
        let next = CompanionMedia(defaults: fixture.defaults, folder: fixture.folder)
        #expect(next.icon(.running)?.size.width == 24)
        #expect(next.icon(.attention) == nil)
        try next.reset(.icon(.running))
        #expect(CompanionMedia(defaults: fixture.defaults, folder: fixture.folder).icon(.running) == nil)
    }

    @Test func soundPersistsPerEventAndRejectsOversizeFiles() throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let media = CompanionMedia(defaults: fixture.defaults, folder: fixture.folder)
        let asset = CompanionAsset.sound(.taskComplete)
        // A tenth of a second of silent mono PCM at 8 kHz.
        let data = Data([
            82, 73, 70, 70, 68, 3, 0, 0, 87, 65, 86, 69, 102, 109, 116, 32, 16, 0, 0, 0,
            1, 0, 1, 0, 64, 31, 0, 0, 64, 31, 0, 0, 1, 0, 8, 0, 100, 97, 116, 97, 32, 3, 0, 0
        ]) + Data(repeating: 128, count: 800)
        try media.apply(data, to: asset)
        #expect(throws: CompanionMedia.Failure.self) {
            try media.apply(Data(repeating: 0, count: asset.limit + 1), to: asset)
        }
        let next = CompanionMedia(defaults: fixture.defaults, folder: fixture.folder)
        #expect(next.hasCustomSound(.taskComplete))
        #expect(!next.hasCustomSound(.taskFailed))
        try next.reset(asset)
        #expect(!next.hasCustomSound(.taskComplete))
    }

    @Test func petShortcutStartsUnboundAndRespectsConflicts() throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let settings = BunletSettings(defaults: fixture.defaults)
        #expect(!settings.isShortcutOn(.togglePet))
        settings.setKey(.i, for: .togglePet)
        #expect(settings.shortcutConflicts == [.togglePet, .toggleIsland])
        settings.setKey(.p, for: .togglePet)
        #expect(settings.shortcutConflicts.isEmpty)
        #expect(BunletSettings(defaults: fixture.defaults).label(for: .togglePet) == "⌃P")
        settings.restoreDefaultShortcuts()
        #expect(!settings.isShortcutOn(.togglePet))
    }
}
