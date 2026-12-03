import Darwin

// Bunlet no longer reads the status line (decision 0041). Older setups still name this helper in Claude's settings, so
// it keeps running the user's original command until they remove the wrapper. It never reads the status-line input.

let commandLimit = 16_384
let guardVariable = "BUNLET_STATUS_LINE"
let arguments = CommandLine.arguments.dropFirst()

if arguments.isEmpty { exit(0) }
guard arguments.count == 2, arguments.first == "--command", let command = arguments.last,
      command.utf8.count <= commandLimit else { exit(2) }
// Another app can wrap this helper while the command here runs that app again. Stop instead of looping.
guard getenv(guardVariable) == nil else { exit(0) }
setenv(guardVariable, "1", 1)
// Replacing this process keeps the command's input, output, signals and exit status exactly as they are.
let words: [String] = ["sh", "-c", command]
var argv: [UnsafeMutablePointer<CChar>?] = words.map { strdup($0) }
argv.append(nil)
execv("/bin/sh", &argv)
exit(1)
