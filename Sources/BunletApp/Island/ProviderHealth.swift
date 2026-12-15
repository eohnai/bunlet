import Foundation
import SwiftUI

enum ProviderHealth: String, Decodable, Sendable {
    case none, minor, major, critical, maintenance

    var label: String {
        switch self {
        case .none: "Operational"
        case .minor: "Minor disruption"
        case .major: "Major disruption"
        case .critical: "Critical disruption"
        case .maintenance: "Maintenance"
        }
    }

    static let byteLimit = 32_768

    static func decode(_ data: Data) -> Self? {
        struct Report: Decodable {
            struct Status: Decodable { let indicator: ProviderHealth }
            let status: Status
        }
        guard data.count <= byteLimit else { return nil }
        return try? JSONDecoder().decode(Report.self, from: data).status.indicator
    }

    static func read(host: String) async -> Self? {
        guard let url = URL(string: "https://\(host)/api/v2/status.json") else { return nil }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpCookieStorage = nil
        configuration.urlCredentialStorage = nil
        configuration.timeoutIntervalForResource = 8
        let session = URLSession(configuration: configuration, delegate: NoRedirect(), delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        do {
            let (bytes, response) = try await session.bytes(from: url)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
            var data = Data()
            for try await byte in bytes {
                guard data.count < byteLimit, !Task.isCancelled else { return nil }
                data.append(byte)
            }
            return decode(data)
        } catch { return nil }
    }

    private final class NoRedirect: NSObject, URLSessionTaskDelegate {
        func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                        newRequest request: URLRequest) async -> URLRequest? { nil }
    }
}

struct ProviderHealthView: View {
    @State private var openAI: ProviderHealth?
    @State private var claude: ProviderHealth?
    @State private var checked: Date?
    @State private var loading = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Button(loading ? "Checking services…" : "Check service status") { loading = true }
                    .buttonStyle(.borderless)
                    .disabled(loading)
                    .help("Contact status.openai.com and status.claude.com for their public service summaries")
                if let checked {
                    Text(checked, style: .time).foregroundStyle(IslandPalette.mutedText)
                }
            }
            if checked != nil {
                Text("OpenAI · \(openAI?.label ?? "Unavailable")")
                Text("Claude · \(claude?.label ?? "Unavailable")")
            }
        }
        .task(id: loading) {
            guard loading else { return }
            async let first = ProviderHealth.read(host: "status.openai.com")
            async let second = ProviderHealth.read(host: "status.claude.com")
            let result = await (first, second)
            guard !Task.isCancelled else { return }
            (openAI, claude) = result
            checked = .now
            loading = false
        }
    }
}
