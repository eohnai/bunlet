import CoreGraphics
import Foundation
import SwiftUI
import Testing
import SessionState
@testable import Usage
@testable import NotchPet

@MainActor
struct ActivityQuotaCellTests {
    private func render(_ entry: NotchAllowanceEntry, compact: Bool, progress: Bool) throws -> CGImage {
        let cell = ActivityQuotaCell(entry: entry, nowMs: 0, showsUsed: false,
                                     compact: compact, progress: progress, onToggleUsed: {})
        return try #require(ImageRenderer(content: cell.background(Color.black)).cgImage)
    }

    @Test func bothDensitiesKeepOneBarHeight() throws {
        for entry in NotchAllowancePresentation.previewEntries(nowMs: 0) {
            let full = try render(entry, compact: false, progress: true)
            let compact = try render(entry, compact: true, progress: true)
            #expect(full.height == 32)
            #expect(compact.height == 32)
            #expect(compact.width < full.width)
        }
    }

    @Test(arguments: [true, false])
    func progressDoesNotChangeCellWidth(compact: Bool) throws {
        let entry = try #require(NotchAllowancePresentation.previewEntries(nowMs: 0).first)
        let visible = try render(entry, compact: compact, progress: true)
        let hidden = try render(entry, compact: compact, progress: false)
        #expect(visible.width == hidden.width)
        #expect(visible.height == hidden.height)
        #expect(visible.dataProvider?.data as Data? != hidden.dataProvider?.data as Data?)
    }

    @Test func unavailableQuotaNeverDrawsAnEmptyTrack() throws {
        let entry = NotchAllowanceEntry(provider: .claude, source: nil, window: nil)
        let visible = try render(entry, compact: true, progress: true)
        let hidden = try render(entry, compact: true, progress: false)
        #expect(visible.dataProvider?.data as Data? == hidden.dataProvider?.data as Data?)
    }

    @Test func togglingUsageValuePersistsAcrossReloads() {
        let suite = "bunlet-allowance-toggle-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        let settings = BunletSettings(defaults: defaults)
        #expect(settings.usageValue == .remaining)
        settings.toggleUsageValue()
        #expect(settings.usageValue == .used)
        #expect(BunletSettings(defaults: defaults).usageValue == .used)
        settings.toggleUsageValue()
        #expect(settings.usageValue == .remaining)
    }
}
