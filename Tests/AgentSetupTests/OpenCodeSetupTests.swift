import EventBridge
import Foundation
import Testing
@testable import AgentSetup

struct OpenCodePlannerTests {
    private let target = HookSetupTarget(configurationPath: "/example/home/.config/opencode/plugins/bunlet.js",
                                         parentDevice: 1, parentInode: 2,
                                         helperPath: "/example/Application Support/NotchPet/Launchers/NotchPetHook")
    private let support = HookSetupSupport.documented(version: "1.4.2", helperAvailable: true)

    private func input(_ configuration: Data?, ownership: Data? = nil, target: HookSetupTarget? = nil,
                       id: UUID = UUID()) -> HookSetupInput {
        HookSetupInput(agent: .opencode, configuration: configuration, ownership: ownership,
                       target: target ?? self.target, support: support, installationID: id)
    }

    @Test func installsRepeatsAndRemovesTheWholeFile() throws {
        let id = UUID()
        guard case .update(let script, let ownership) = OpenCodePluginPlanner.plan(input(nil, id: id)) else {
            Issue.record("Expected an install")
            return
        }
        let text = String(decoding: script, as: UTF8.self)
        #expect(text.hasPrefix(OpenCodePlugin.marker))
        #expect(text.contains(#"const helper = "/example/Application Support/NotchPet/Launchers/NotchPetHook";"#))
        #expect(text.contains(#"["--agent", "opencode"]"#))
        #expect(OpenCodePluginPlanner.plan(input(script, ownership: ownership, id: id)) == .unchanged)
        #expect(OpenCodePluginPlanner.remove(configuration: script, ownership: ownership, target: target)
                == .update(configuration: Data(), ownership: Data()))
    }

    @Test func aHelperPathIsQuotedAsAStringLiteral() throws {
        let script = try OpenCodePlugin.source(helper: #"/example/a "quoted" \ folder/NotchPetHook"#)
        #expect(String(decoding: script, as: UTF8.self)
                .contains(#"const helper = "/example/a \"quoted\" \\ folder/NotchPetHook";"#))
    }

    @Test func anotherFileOfTheSameNameIsNeverReplaced() {
        let foreign = Data("export default { id: \"someone-else\" };\n".utf8)
        #expect(OpenCodePluginPlanner.plan(input(foreign)) == .conflict(.ownershipConflict))
        #expect(OpenCodePluginPlanner.remove(configuration: foreign, ownership: nil, target: target) == .unchanged)
        let lookalike = Data("spawn('/elsewhere/NotchPetHook')\n".utf8)
        #expect(OpenCodePluginPlanner.remove(configuration: lookalike, ownership: nil, target: target)
                == .conflict(.ownershipConflict))
    }

    @Test func anEditedCopyIsNeitherRepairedNorDeleted() throws {
        let id = UUID()
        guard case .update(let script, let ownership) = OpenCodePluginPlanner.plan(input(nil, id: id)) else {
            Issue.record("Expected an install")
            return
        }
        let edited = script + Data("// local note\n".utf8)
        #expect(OpenCodePluginPlanner.plan(input(edited, ownership: ownership, id: id)) == .conflict(.ownershipConflict))
        #expect(OpenCodePluginPlanner.plan(input(nil, ownership: ownership, id: id)) == .conflict(.ownershipConflict))
        #expect(OpenCodePluginPlanner.remove(configuration: edited, ownership: ownership, target: target)
                == .conflict(.ownershipConflict))
    }

    @Test func aFileThatRunsTheAppsHelperMovesToTheLauncher() throws {
        let app = HookSetupTarget(configurationPath: target.configurationPath, parentDevice: 1, parentInode: 2,
                                  helperPath: "/Applications/Bunlet.app/Contents/MacOS/NotchPetHook")
        let id = UUID()
        guard case .update(let old, let oldOwnership) = OpenCodePluginPlanner.plan(input(nil, target: app, id: id)),
              case .update(let moved, let ownership) = OpenCodePluginPlanner.plan(input(old, ownership: oldOwnership, id: id)) else {
            Issue.record("Expected an install and a move")
            return
        }
        #expect(String(decoding: moved, as: UTF8.self).contains(target.helperPath))
        #expect(try OpenCodePluginPlanner.validatedOwnership(ownership, target: target).installationID == id)
    }

    @Test func otherAgentsAndUnknownVersionsAreRefused() {
        let codex = HookSetupInput(agent: .codex, configuration: nil, ownership: nil, target: target,
                                   support: support, installationID: UUID())
        #expect(OpenCodePluginPlanner.plan(codex) == .unavailable(.unsupportedProvider))
        let unverified = HookSetupInput(agent: .opencode, configuration: nil, ownership: nil, target: target,
                                        support: .unverified, installationID: UUID())
        #expect(OpenCodePluginPlanner.plan(unverified) == .unavailable(.unverifiedVersion))
    }

    @Test func theConnectionCheckRecognizesOnlyBunletsFile() throws {
        let script = try OpenCodePlugin.source(helper: target.helperPath)
        #expect(OpenCodePluginPlanner.readConfiguration(script) == .recognizedShape(eventCount: 10, commandCount: 1))
        #expect(OpenCodePluginPlanner.readConfiguration(Data("export default {}".utf8)) == .unavailable(.unsupportedShape))
    }
}
