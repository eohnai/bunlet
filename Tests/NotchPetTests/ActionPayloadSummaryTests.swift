import CoreGraphics
import Foundation
import SessionState
import Testing
@testable import NotchPet

struct ActionPayloadSummaryTests {
    @Test func extractsCommandAndDescriptionFromShellPayload() {
        let data = Data(#"{"command": "swift test", "description": "Run test suite"}"#.utf8)
        let summary = ActionPayloadSummary.parse(toolName: "Bash", input: data)
        #expect(summary.label == "Command")
        #expect(summary.headline == "swift test")
        #expect(summary.note == "Run test suite")
        #expect(summary.rawJSON.contains("\"command\""))
    }

    @Test func extractsFilePathForFileTools() {
        let data = Data(#"{"file_path": "/fictional/project/main.swift", "content": "print(1)"}"#.utf8)
        let summary = ActionPayloadSummary.parse(toolName: "Write", input: data)
        #expect(summary.label == "File")
        #expect(summary.headline == "/fictional/project/main.swift")
        #expect(summary.note == nil)
    }

    @Test func extractsSearchPatternAndHandlesMissingInput() {
        let search = ActionPayloadSummary.parse(toolName: "Grep", input: Data(#"{"pattern": "IslandPalette"}"#.utf8))
        #expect(search.label == "Search")
        #expect(search.headline == "IslandPalette")

        let missing = ActionPayloadSummary.parse(toolName: "Bash", input: nil)
        #expect(missing.headline == nil)
        #expect(missing.rawJSON == "Details unavailable.")
    }

    @Test func editsShowTheFileAndPlansUseTheStandardRawFallback() throws {
        let plan = ActionPayloadSummary.parse(toolName: "ExitPlanMode", input: Data(#"{"plan":"Review"}"#.utf8))
        #expect(plan.headline == nil)
        #expect(plan.rawJSON.contains("Review"))

        let data = Data(#"{"file_path":"app.swift","old_string":"  a\n","new_string":"","description":"Remove a line"}"#.utf8)
        let edit = ActionPayloadSummary.parse(toolName: "Edit", input: data)
        #expect(edit.label == "File")
        #expect(edit.headline == "app.swift")
        #expect(edit.note == "Remove a line")
        let raw = try JSONDecoder().decode([String: String].self, from: Data(edit.rawJSON.utf8))
        #expect(raw["old_string"] == "  a\n")
        #expect(raw["new_string"] == "")
    }

    @Test func rubberBandStretchIsMonotonicAndBounded() {
        #expect(IslandGeometry.pillPullStretch(dragDistance: 0) == 0)
        #expect(IslandGeometry.pillPullStretch(dragDistance: -12) == 0)
        let gentle = IslandGeometry.pillPullStretch(dragDistance: 20)
        let nearThreshold = IslandGeometry.pillPullStretch(dragDistance: 50)
        let far = IslandGeometry.pillPullStretch(dragDistance: 500)
        #expect(gentle > 0 && gentle < nearThreshold)
        #expect(nearThreshold < far && far < 18)

        let start = CGPoint(x: 500, y: 800)
        #expect(IslandGeometry.pillPullProgress(from: start, to: CGPoint(x: 500, y: 820)) == 0)
        #expect(IslandGeometry.pillPullProgress(from: start, to: CGPoint(x: 500, y: 775)) == 0.5)
        #expect(IslandGeometry.pillPullProgress(from: start, to: CGPoint(x: 500, y: 700)) == 1)
    }
}
