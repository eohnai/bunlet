import Foundation
import Testing
@testable import NotchPet

struct PetCreationTests {
    @Test func promptDescribesAnImportableSheetInPlaybackOrder() throws {
        let prompt = PetPrompt(description: "  An orange cat  ", style: .pixel)
        let text = try #require(prompt.text)
        #expect(text.contains("An orange cat"))
        #expect(text.contains("Pixel art"))
        #expect(!text.contains("attached reference image"))
        #expect(text.contains("1024 × 1792 transparent PNG"))
        #expect(text.contains("4 columns and 7 rows"))
        for (offset, pose) in ["Idle", "Play", "Sleep", "Running", "Attention", "Complete", "Drag"].enumerated() {
            #expect(text.contains("\(offset + 1). \(pose):"))
        }
    }

    @Test func referenceCanReplaceOrSupplementADescription() throws {
        var prompt = PetPrompt(description: "  \n ")
        #expect(prompt.text == nil)
        prompt.usesReference = true
        let referenceOnly = try #require(prompt.text)
        #expect(referenceOnly.contains("attached reference image"))
        prompt.description = "Keep the striped tail."
        let combined = try #require(prompt.text)
        #expect(combined.contains("attached reference image"))
        #expect(combined.contains("Keep the striped tail."))
    }

    @Test func oversizedDescriptionsCannotBeCopied() {
        var prompt = PetPrompt(description: String(repeating: "a", count: PetPrompt.descriptionLimit))
        #expect(prompt.text != nil)
        prompt.description.append("b")
        #expect(prompt.text == nil)
    }
}
