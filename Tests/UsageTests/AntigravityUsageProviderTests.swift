import Foundation
import Testing
@testable import Usage

struct AntigravityUsageProviderTests {
    private let response = """
    {"status":"SUCCESS","command":{"name":"usage","data":{"groups":[
      {"buckets":[{"id":"gemini-weekly","window":"weekly","remaining_fraction":0.42,"reset_time":"2026-12-14T03:51:08Z"},
                  {"id":"gemini-5h","window":"5h","remaining_fraction":0.92,"reset_time":"2026-12-09T07:45:43.250Z"}]},
      {"buckets":[{"id":"3p-5h","window":"5h","remaining_fraction":1,"reset_time":"1970-01-01T00:00:00Z"},
                  {"id":"3p-weekly","window":"weekly","remaining_fraction":0}]},
      {"buckets":[{"id":"other","window":"weekly","remaining_count":12}]}
    ]}}}
    """

    @Test func onlyReadsSupportedCLIAndKeepsModelPoolsSeparate() async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        let script = """
        #!/bin/sh
        case "$*" in
          --version) echo 'agy 1.5.22' ;;
          'usage --json') printf '%s' '\(response)' ;;
          *) exit 1 ;;
        esac
        """
        try script.write(to: url, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: url.path)
        let observation = await AntigravityUsageProvider.read(executableURL: url)
        #expect(observation.failure == nil)
        #expect(observation.windows.map(\.usedPercent) == [58, 8, 0, 100])
        #expect(observation.windows.map(\.durationMinutes) == [10_080, 300, 300, 10_080])
        #expect(observation.windows.compactMap(\.resetsAtMs).count == 2)
        #expect(observation.windows.map(AntigravityUsageProvider.groupLabel) == ["Gemini", "Gemini", "Claude/GPT", "Claude/GPT"])
    }

    @Test func refusesUnknownAndOldVersions() {
        for version in ["1.5.21", "1.5.9", "agy 1.5.22-preview", "1.5.25 unknown", ""] {
            #expect(!AntigravityUsageProvider.supportsUsage(Data(version.utf8)))
        }
        #expect(AntigravityUsageProvider.supportsUsage(Data("v1.5.25".utf8)))
    }

    @Test func rejectsInvalidFractionsAndUnrelatedResponses() {
        for (original, invalid) in [("0.42", "1.3"), ("SUCCESS", "ERROR"), ("usage", "other"), ("1970-01-01T00:00:00Z", "?")] {
            let data = Data(response.replacingOccurrences(of: original, with: invalid).utf8)
            #expect(throws: UsageFailure.self) { try AntigravityUsageProvider.windows(in: data) }
        }
    }
}
