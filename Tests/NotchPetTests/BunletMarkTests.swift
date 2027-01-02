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

    @Test func theClosedIslandUsesTheFailedRabbit() {
        #expect(IslandPhaseIcon(phase: .failed, size: 24).kind == .failed)
        #expect(CompanionAsset.icons.map(\.phase).contains(.failed))
    }

    /// True where the icon draws something, so color plays no part.
    private func silhouette(_ kind: IslandPhaseIcon.Kind) throws -> [[Bool]] {
        let renderer = ImageRenderer(content: IslandPhaseIcon(kind: kind, size: 28, animates: false))
        renderer.scale = 2
        let bitmap = NSBitmapImageRep(cgImage: try #require(renderer.cgImage))
        return (0..<bitmap.pixelsHigh).map { y in
            (0..<bitmap.pixelsWide).map { x in (bitmap.colorAt(x: x, y: y)?.alphaComponent ?? 0) > 0.5 }
        }
    }

    @Test func statesDifferWithoutColor() throws {
        let marks = try [IslandPhaseIcon.Kind.idle, .running, .attention, .completed, .failed].map(silhouette)
        for first in marks.indices {
            for second in marks.indices where second > first {
                let changed = zip(marks[first].joined(), marks[second].joined()).count { $0 != $1 }
                #expect(changed >= 12, "States \(first) and \(second) differ by \(changed) pixels")
            }
        }
    }

    /// Lifted ears make the rabbit shorter, so it must move down to stay level with the others.
    @Test func theAttentionRabbitIsLevelAndWhole() throws {
        func middle(_ mark: [[Bool]]) throws -> Int {
            let rows = mark.indices.filter { mark[$0].contains(true) }
            return try #require(rows.first) + #require(rows.last)
        }
        let attention = try silhouette(.attention)
        #expect(try abs(middle(attention) - middle(silhouette(.running))) <= 2)
        let uneven = attention.reduce(0) { total, row in total + zip(row, row.reversed()).count { $0 != $1 } }
        #expect(uneven <= 8, "\(uneven) pixels have no match on the other side")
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
