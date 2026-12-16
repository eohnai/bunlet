import EventBridge
import Foundation
import SessionState
import Testing
@testable import HookReplies
@testable import NotchPet

struct QuestionToolServerTests {
    @Test(arguments: [Agent.codex, .cursor, .antigravity])
    func validateSelections(provider: Agent) throws {
        let fields: [QuestionTool.Object] = [["question": "Where?", "options": [["label": "North"], ["label": "South"]]]]
        let offer = try QuestionTool.offer(["questions": fields], provider: provider, now: 1)
        func valid(_ labels: [String], _ text: String) -> Bool {
            let answer = ActionAnswer(question: "Where?", answer: text, selectedLabels: labels)
            return ActionProtocol.valid(ActionDecision(requestID: offer.id, choice: .answer, answers: [answer]), for: offer)
        }
        #expect(valid(["North"], "North"))
        #expect(!valid(["East"], "East"))
        #expect(!valid(["North"], "South"))
        #expect(!valid(["North", "South"], "North, South"))
    }

    @MainActor
    @Test(arguments: [Agent.codex, .cursor, .antigravity])
    func callCancelAndReuseConnection(provider: Agent) async throws {
        let endpoint = BridgeEndpoint(directory: "/private/tmp/notch-pet-test-\(UUID())")
        let controller = LocalActionController(store: ActionStore(), sessions: SessionStore(), endpoint: endpoint,
                                               questionAgents: [provider])
        controller.setEnabledProviders([provider])
        controller.setIslandAvailable(true)
        controller.start()
        let input = Pipe()
        let output = Pipe()
        let worker = Task.detached {
            let server = QuestionToolServer(provider: provider, endpoint: endpoint) {
                try output.fileHandleForWriting.write(contentsOf: $0)
            }
            try server.serve(input: input.fileHandleForReading.fileDescriptor)
        }
        defer {
            try? input.fileHandleForWriting.close()
            controller.stop()
            try? FileManager.default.removeItem(atPath: endpoint.directory)
        }
        func send(_ line: String) throws {
            try input.fileHandleForWriting.write(contentsOf: Data((line + "\n").utf8))
        }
        func ask(_ id: Int) throws {
            try send(#"{"jsonrpc":"2.0","id":\#(id),"method":"tools/call","params":{"name":"ask_user","arguments":{"questions":[{"question":"City?"}]}}}"#)
        }
        func waitForQuestion() async throws -> QuestionViewModel {
            for _ in 0..<200 {
                if let request = controller.toolQuestions.first {
                    return QuestionViewModel(id: request.id, controller: controller)
                }
                try await Task.sleep(for: .milliseconds(10))
            }
            throw BridgeError.unavailable
        }
        try send(#"{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18"}}"#)
        try send(#"{"jsonrpc":"2.0","method":"notifications/initialized"}"#)
        try ask(2)
        let first = try await waitForQuestion()
        try ask(3)
        try send(#"{"jsonrpc":"2.0","method":"notifications/cancelled","params":{"requestId":2}}"#)
        for _ in 0..<200 where first.current != nil { try await Task.sleep(for: .milliseconds(10)) }
        try #require(first.current == nil)
        try ask(4)
        let next = try await waitForQuestion()
        #expect(next.id != first.id)
        next.edit("Tokyo", for: try #require(next.current))
        next.advance()
        for _ in 0..<200 where next.snapshot?.phase == .sending { try await Task.sleep(for: .milliseconds(10)) }
        #expect(next.snapshot?.phase == .helperAcknowledged)
        try input.fileHandleForWriting.close()
        try await worker.value
        try output.fileHandleForWriting.close()
        let data = try #require(try output.fileHandleForReading.readToEnd())
        let messages = try data.split(separator: 10).map { line in
            try #require(try JSONSerialization.jsonObject(with: Data(line)) as? QuestionTool.Object)
        }
        #expect(messages.compactMap { $0["id"] as? Int } == [1, 3, 4])
        let busy = messages.dropFirst().first?["result"] as? QuestionTool.Object
        #expect(busy?["isError"] as? Bool == true)
        let result = messages.last?["result"] as? QuestionTool.Object
        let content = result?["content"] as? [QuestionTool.Object]
        #expect(content?.first?["text"] as? String == #"[{"text":"Tokyo"}]"#)
    }
}
