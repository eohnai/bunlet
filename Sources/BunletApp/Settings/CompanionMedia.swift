import AppKit
import ImageIO
import Observation
import SessionState
import UniformTypeIdentifiers

enum CompanionAsset: Hashable {
    case sound(BunletSettings.SoundEvent)
    case icon(IslandPhase)

    var key: String {
        switch self {
        case .sound(let event): "sound.\(event.rawValue)"
        case .icon(.idle): "icon.idle"
        case .icon(.running): "icon.running"
        case .icon(.completed): "icon.completed"
        case .icon(.attention): "icon.attention"
        case .icon(.failed): "icon.failed"
        }
    }

    var limit: Int {
        switch self {
        case .sound: 2 * 1024 * 1024
        case .icon: 512 * 1024
        }
    }

    var types: [UTType] {
        switch self {
        case .sound: [.wav, .aiff]
        case .icon: [.png]
        }
    }

    var requirements: String {
        switch self {
        case .sound: "Choose a WAV or AIFF up to 5 seconds and 2 MB."
        case .icon: "Choose a square PNG up to 1,024 pixels and 512 KB."
        }
    }

    static let icons: [(phase: IslandPhase, title: String)] = [
        (.idle, "Idle"), (.running, "Working"), (.attention, "Action needed"), (.completed, "Response ready"),
        (.failed, "Failed")
    ]
}

@MainActor
@Observable
final class CompanionMedia {
    enum Failure: Error { case invalid, storage }

    private let folder: URL
    private let defaults: UserDefaults
    private var icons: [IslandPhase: NSImage] = [:]
    private var sounds: [BunletSettings.SoundEvent: NSSound] = [:]

    init(defaults: UserDefaults, folder: URL = URL.applicationSupportDirectory.appending(path: "NotchPet/Media")) {
        self.defaults = defaults
        self.folder = folder
        let assets = CompanionAsset.icons.map { CompanionAsset.icon($0.phase) } +
            BunletSettings.SoundEvent.allCases.map(CompanionAsset.sound)
        for asset in assets where defaults.bool(forKey: "custom.\(asset.key)") {
            let file = folder.appending(path: asset.key)
            guard let data = try? Self.read(file, limit: asset.limit) else { continue }
            try? apply(data, to: asset, save: false)
        }
    }

    func icon(_ phase: IslandPhase) -> NSImage? { icons[phase] }
    func hasCustomSound(_ event: BunletSettings.SoundEvent) -> Bool { sounds[event] != nil }

    func play(_ event: BunletSettings.SoundEvent, volume: Double) {
        let sound = sounds[event] ?? NSSound(named: NSSound.Name(event.systemSound))
        sound?.volume = Float(volume)
        sound?.play()
    }

    nonisolated static func read(_ url: URL, limit: Int) throws -> Data {
        guard url.isFileURL else { throw Failure.invalid }
        let descriptor = open(url.path, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC)
        guard descriptor >= 0 else { throw Failure.invalid }
        let file = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        defer { try? file.close() }
        var info = stat()
        guard fstat(descriptor, &info) == 0, info.st_mode & S_IFMT == S_IFREG,
              (1...limit).contains(Int(info.st_size)),
              let data = try file.read(upToCount: limit + 1), data.count == info.st_size else { throw Failure.invalid }
        return data
    }

    func apply(_ data: Data, to asset: CompanionAsset, save: Bool = true) throws {
        guard data.count <= asset.limit else { throw Failure.invalid }
        switch asset {
        case .icon(let phase):
            let sideLimit = 1024
            guard let source = CGImageSourceCreateWithData(data as CFData, nil),
                  CGImageSourceGetType(source) as String? == UTType.png.identifier,
                  CGImageSourceGetCount(source) == 1,
                  let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
                  let width = properties[kCGImagePropertyPixelWidth] as? Int,
                  let height = properties[kCGImagePropertyPixelHeight] as? Int,
                  width == height, (1...sideLimit).contains(width),
                  let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { throw Failure.invalid }
            if save { try persist(data, as: asset) }
            icons[phase] = NSImage(cgImage: image, size: .zero)
        case .sound(let event):
            let durationLimit = 5.0
            guard data.starts(with: "RIFF".utf8) || data.starts(with: "FORM".utf8),
                  let sound = NSSound(data: data), sound.duration > 0, sound.duration <= durationLimit else {
                throw Failure.invalid
            }
            if save { try persist(data, as: asset) }
            sounds[event] = sound
        }
    }

    private func persist(_ data: Data, as asset: CompanionAsset) throws {
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try data.write(to: folder.appending(path: asset.key), options: .atomic)
            defaults.set(true, forKey: "custom.\(asset.key)")
        } catch { throw Failure.storage }
    }

    func reset(_ asset: CompanionAsset) throws {
        let url = folder.appending(path: asset.key)
        guard unlink(url.path) == 0 || errno == ENOENT else { throw Failure.storage }
        defaults.removeObject(forKey: "custom.\(asset.key)")
        switch asset {
        case .icon(let phase): icons[phase] = nil
        case .sound(let event): sounds[event] = nil
        }
    }
}
