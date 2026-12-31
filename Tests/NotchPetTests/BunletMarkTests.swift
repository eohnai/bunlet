import AppKit
import SwiftUI
import Testing
@testable import NotchPet

@MainActor
struct BunletMarkTests {
    @Test func menuBarUsesATemplate() throws {
        let image = BunletMarkView.menuBarTemplateImage()
        #expect(image.isTemplate)
        #expect(image.size == NSSize(width: 19, height: 19))

        // Measure the visible silhouette, including the path's own margins.
        let renderer = ImageRenderer(content: Image(nsImage: image).renderingMode(.original))
        renderer.scale = 2
        let bitmap = NSBitmapImageRep(cgImage: try #require(renderer.cgImage))
        let visibleRows = (0..<bitmap.pixelsHigh).filter { y in
            (0..<bitmap.pixelsWide).contains { x in
                (bitmap.colorAt(x: x, y: y)?.alphaComponent ?? 0) >= 0.5
            }
        }
        #expect((27...28).contains(visibleRows.count))
        // Equal space above and below lines the rabbit up with its neighbors, within one pixel.
        let above = try #require(visibleRows.first)
        let below = bitmap.pixelsHigh - 1 - (try #require(visibleRows.last))
        #expect(abs(above - below) <= 1, "\(above) pixels above, \(below) below")
    }

    @Test(arguments: [BunletMarkShape.Posture.calm, .perked, .drooped])
    func earPositionAndClearEyes(_ posture: BunletMarkShape.Posture) throws {
        let mark = BunletMarkView(color: .black, posture: posture, size: 100)
        let renderer = ImageRenderer(content: mark)
        renderer.scale = 1
        let bitmap = NSBitmapImageRep(cgImage: try #require(renderer.cgImage))
        func alpha(_ x: Int, _ y: Int) throws -> CGFloat {
            try #require(bitmap.colorAt(x: x, y: y)).alphaComponent
        }
        #expect(try alpha(50, 51) > 0.9)
        for x in [37, 63] {
            #expect(try alpha(x, 51) < 0.1)
        }
        #expect(try (alpha(14, 75) > 0.5) == (posture != .perked))
        #expect(try (alpha(86, 90) > 0.5) == (posture == .drooped))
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
