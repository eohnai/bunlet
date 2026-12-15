import SessionState
import SwiftUI

struct DeveloperStatusView: View {
    let sessions: [SessionSnapshot]
    @State private var result: DeveloperStatusFile.Result?
    @State private var refresh = 0
    @State private var expanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Builds & reviews").font(.headline)
                Spacer()
                Button {
                    refresh += 1
                } label: {
                    Label("Refresh builds and reviews", systemImage: "arrow.clockwise").labelStyle(.iconOnly)
                }
                .buttonStyle(.borderless)
                .help("Reload developer-status.json")
            }
            switch result {
            case .none:
                Text("Reading local status…").foregroundStyle(.secondary)
            case .missing:
                fileHint("To show build, test, CI, and pull request updates, save a status file here.")
            case .invalid:
                fileHint("Bunlet can’t read this file. Check the format and file permissions.")
            case .loaded(let records):
                if records.isEmpty {
                    Text("No results in the status file.").foregroundStyle(.secondary)
                } else {
                    rows(records)
                }
            }
        }
        .task(id: refresh) {
            let (changes, signal) = AsyncStream<Void>.makeStream(bufferingPolicy: .bufferingNewest(1))
            let directory = DeveloperStatusFile.location.deletingLastPathComponent()
            let watcher = DeveloperStatusFile.observe(directory) { signal.yield(()) }
            defer { watcher?.cancel() }
            signal.yield(())
            if watcher == nil { signal.finish() }
            for await _ in changes {
                let next = await DeveloperStatusFile.load()
                guard !Task.isCancelled else { return }
                if result != next { result = next }
            }
        }
    }

    private func fileHint(_ message: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(message)
            Text("~/Library/Application Support/NotchPet/developer-status.json")
                .font(.caption).textSelection(.enabled)
        }
        .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder private func rows(_ records: [DeveloperStatus]) -> some View {
        let projects = Set(sessions.compactMap(\.projectPath))
        let ranked = records.sorted { projects.contains($0.project) && !projects.contains($1.project) }
        ForEach(expanded ? ranked : Array(ranked.prefix(4))) { record in
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("\(record.kind.label) · \(record.name)").fontWeight(.medium).lineLimit(1).truncationMode(.middle)
                    Text("\((record.project as NSString).lastPathComponent) · \(record.updatedAt.formatted())")
                        .font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                }
                .help(record.project)
                Spacer(minLength: 0)
                Text(record.status.label)
                    .foregroundStyle(record.status == .failed ? Color.red : Color.primary)
                    .fixedSize()
                if let url = record.url {
                    Link(destination: url) {
                        Label("Open on GitHub", systemImage: "arrow.up.right.square").labelStyle(.iconOnly)
                    }
                    .help(url.absoluteString)
                }
            }
        }
        if records.count > 4 {
            Button(expanded ? "Show fewer" : "Show all \(records.count) results") { expanded.toggle() }
                .buttonStyle(.link)
        }
    }
}
