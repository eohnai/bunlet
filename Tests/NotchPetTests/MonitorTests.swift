import AppKit
import Testing
@testable import NotchPet

@MainActor
struct MonitorTests {
    @Test func resizingPreservesTheTopAndStaysOnTheChosenDisplay() {
        let model = PetSessionPanelModel()
        model.contentHeight = 220
        let screen = CGRect(x: -1440, y: -100, width: 1440, height: 900)
        let old = CGRect(x: -800, y: 400, width: 400, height: 80)
        let resized = model.resized(old, within: screen)
        #expect(resized.maxY == old.maxY)
        #expect(resized.minX == old.minX)
        #expect(resized.height == 220)
        let bottom = CGRect(x: -310, y: -100, width: 400, height: 120)
        let clamped = model.resized(bottom, within: screen)
        #expect(clamped.minY == screen.minY)
        #expect(clamped.maxX == screen.maxX)
    }
}
