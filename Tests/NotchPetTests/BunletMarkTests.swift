import AppKit
import SwiftUI
import Testing
@testable import NotchPet

@MainActor
struct BunletMarkTests {
    @Test func menuBarUsesATemplate() {
        let image = BunletMarkView.menuBarTemplateImage()
        #expect(image.isTemplate)
        #expect(image.size == NSSize(width: 17, height: 17))
    }

    @Test(arguments: [BunletMarkShape.Posture.calm, .perked, .drooped])
    func earPositionAndClearEyes(_ posture: BunletMarkShape.Posture) {
        let path = BunletMarkShape(posture: posture).path(in: CGRect(x: 0, y: 0, width: 100, height: 100))
        #expect(path.contains(CGPoint(x: 50, y: 51), eoFill: true))
        for x in [37, 63] {
            #expect(!path.contains(CGPoint(x: x, y: 51), eoFill: true))
        }
        #expect(path.contains(CGPoint(x: 14, y: 75)) == (posture != .perked))
        #expect(path.contains(CGPoint(x: 86, y: 90)) == (posture == .drooped))
    }

    @Test func sessionMarksRemainVisibleWithoutAnimation() throws {
        for kind in [IslandPhaseIcon.Kind.idle, .running, .attention, .completed, .failed] {
            let icon = IslandPhaseIcon(kind: kind, size: 24, animates: false)
            let image = try #require(ImageRenderer(content: icon).cgImage)
            let bitmap = NSBitmapImageRep(cgImage: image)
            let center = try #require(bitmap.colorAt(x: image.width / 2, y: image.height / 2))
            #expect(center.alphaComponent > 0.8)
        }
    }
}
