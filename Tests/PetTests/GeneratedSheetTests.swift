import Foundation
import ImageIO
import CoreGraphics
import Testing
@testable import Pet

struct GeneratedSheetTests {
    private func sheet(columns: Int = 4, lastFrame: CGRect?) throws -> CGImage {
        let context = try PetPNGRaster.makeContext(width: columns * 256, height: 1792)
        context.setFillColor(gray: 0.5, alpha: 1)
        for row in 0..<7 {
            for column in 0..<columns {
                let frame = row == 0 && column == columns - 1 ? lastFrame : CGRect(x: 10, y: 10, width: 80, height: 80)
                if let frame {
                    context.fill(frame.offsetBy(dx: CGFloat(column * 256), dy: CGFloat(row * 256)))
                }
            }
        }
        return try #require(context.makeImage())
    }

    @Test func generatedFramesRequirePaddingAndContent() throws {
        let valid = CGRect(x: 1, y: 1, width: 254, height: 254)
        let image = try sheet(lastFrame: valid)
        let result = try PetSpriteSheet.convert(png(image), name: "Mochi", format: .generated)
        #expect(result.frames.count == 28)
        for pose in PetPose.allCases {
            #expect(result.manifest.animations[pose.rawValue]?.frames.count == 4)
        }
        let clipped = try png(sheet(lastFrame: CGRect(x: 0, y: 1, width: 10, height: 10)))
        #expect(throws: GeneratedSheetError.margin(row: 7, column: 4)) {
            try PetSpriteSheet.convert(clipped, name: "Mochi", format: .generated)
        }
        let blank = try png(sheet(lastFrame: nil))
        #expect(throws: GeneratedSheetError.empty(row: 7, column: 4)) {
            try PetSpriteSheet.convert(blank, name: "Mochi", format: .generated)
        }
        let ordinary = try PetSpriteSheet.convert(blank, name: "Mochi")
        #expect(ordinary.frames.count == 27)
        let narrow = try png(sheet(columns: 2, lastFrame: valid))
        #expect(throws: GeneratedSheetError.dimensions) {
            try PetSpriteSheet.convert(narrow, name: "Mochi", format: .generated)
        }
        #expect(try PetSpriteSheet.convert(narrow, name: "Mochi").frames.count == 14)
    }

    private func png(_ image: CGImage) throws -> Data {
        let data = NSMutableData()
        let destination = try #require(CGImageDestinationCreateWithData(data, "public.png" as CFString, 1, nil))
        CGImageDestinationAddImage(destination, image, nil)
        try #require(CGImageDestinationFinalize(destination))
        return data as Data
    }
}
