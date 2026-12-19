import AppKit
import CoreMedia
import KaptCore
import UniformTypeIdentifiers

/// Where a conversion goes (Kap's share plugins, minus third-party ones).
enum Destination: Hashable {
    case saveToDisk
    case copyToClipboard
    case openWith(URL) // application bundle

    var title: String {
        switch self {
        case .saveToDisk: "Save to Disk"
        case .copyToClipboard: "Copy to Clipboard"
        case let .openWith(app): "Open With \(FileManager.default.displayName(atPath: app.path).replacingOccurrences(of: ".app", with: ""))"
        }
    }

    var storageValue: String {
        switch self {
        case .saveToDisk: "saveToDisk"
        case .copyToClipboard: "copyToClipboard"
        case let .openWith(app): "openWith:" + app.path
        }
    }

    init(storageValue: String?) {
        switch storageValue {
        case "copyToClipboard": self = .copyToClipboard
        case let value? where value.hasPrefix("openWith:"):
            let path = String(value.dropFirst("openWith:".count))
            self = FileManager.default.fileExists(atPath: path) ? .openWith(URL(filePath: path)) : .saveToDisk
        default: self = .saveToDisk
        }
    }

    /// Apps that can open the format, excluding Kapt.
    static func openWithApps(for format: ExportFormat) -> [URL] {
        let type: UTType = format == .gif ? .gif : .mpeg4Movie
        return NSWorkspace.shared.urlsForApplications(toOpen: type)
            .filter { Bundle(url: $0)?.bundleIdentifier != Bundle.main.bundleIdentifier }
    }
}

extension ExportFormat {
    /// Kap's format labels.
    var title: String {
        switch self {
        case .gif: "GIF"
        case .mp4H264: "MP4 (H.264)"
        case .mp4HEVC: "MP4 (HEVC)"
        }
    }
}

struct EditorOptions: Hashable {
    var size: PixelSize
    var fps: Int
    var format: ExportFormat
    var destination: Destination
}

extension EditorDocument {
    /// Defaults for a format: GIF at 1× point size and 15 fps; video at full size and the source fps.
    func defaultSizeAndFPS(for format: ExportFormat) -> (PixelSize, Int) {
        switch format {
        case .gif:
            let width = Int((Double(sourceSize.width) / Double(pointScale)).rounded())
            return (OutputSize.fitting(width: width, source: sourceSize).size, min(15, sourceFPS))
        case .mp4H264, .mp4HEVC:
            return (sourceSize, sourceFPS)
        }
    }

    func initialOptions() -> EditorOptions {
        let format = Defaults.store.string(forKey: Defaults.Key.editorFormat).flatMap(ExportFormat.init(rawValue:)) ?? .mp4H264
        let (size, fps) = defaultSizeAndFPS(for: format)
        return EditorOptions(size: size, fps: fps, format: format,
                             destination: Destination(storageValue: Defaults.store.string(forKey: Defaults.Key.editorDestination)))
    }

    func exportOptions(_ options: EditorOptions) -> ExportOptions {
        ExportOptions(format: options.format, timeRange: CMTimeRange(start: trimStart, end: trimEnd), fps: options.fps,
                      size: options.size, isMuted: isMuted || !hasAudio,
                      gifLossyQuality: Defaults.lossyGIF ? 70 : nil, loops: Defaults.loopExports)
    }
}

