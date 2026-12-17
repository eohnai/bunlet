import HookReplies
import Darwin

// Provider-owned hook cancellation ends this short-lived helper. No child processes are launched.
_ = signal(SIGPIPE, SIG_IGN)
if CommandLine.arguments.count == 3, CommandLine.arguments[1] == "--mcp" {
    QuestionToolServer.run(provider: CommandLine.arguments[2])
} else if CommandLine.arguments.dropFirst().elementsEqual(["--agent", "opencode", "--form"]) {
    OpenCodeHookActionAdapter.run(form: true)
} else if CommandLine.arguments.count == 3, CommandLine.arguments[1] == "--agent" {
    switch CommandLine.arguments[2] {
    case "claude": ClaudeHookActionAdapter.run()
    case "codex": CodexHookActionAdapter.run()
    case "opencode": OpenCodeHookActionAdapter.run()
    default: break
    }
}
