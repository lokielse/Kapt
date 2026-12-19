import AVFoundation
import Foundation
import KaptCore

// kapt-cli export <input> <output> --format gif|mp4H264|mp4HEVC
//   [--fps N] [--width W] [--start S] [--end E] [--mute] [--lossy L]

func usage() -> Never {
    FileHandle.standardError.write(Data("""
    usage: kapt-cli export <input> <output> --format gif|mp4H264|mp4HEVC [--fps N] [--width W] [--start S] [--end E] [--mute] [--lossy L]

    """.utf8))
    exit(2)
}

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data("kapt-cli: \(message)\n".utf8))
    exit(1)
}

var args = Array(CommandLine.arguments.dropFirst())
guard args.count >= 3, args.removeFirst() == "export" else { usage() }
let input = URL(filePath: args.removeFirst())
let output = URL(filePath: args.removeFirst())

var flags: [String: String] = [:]
var muted = false
while !args.isEmpty {
    let flag = args.removeFirst()
    if flag == "--mute" { muted = true; continue }
    guard flag.hasPrefix("--"), !args.isEmpty else { usage() }
    flags[String(flag.dropFirst(2))] = args.removeFirst()
}
guard let format = flags["format"].flatMap(ExportFormat.init(rawValue:)) else { usage() }

let asset = AVURLAsset(url: input)
do {
    guard let track = try await asset.loadTracks(withMediaType: .video).first else { fail("no video track") }
    let natural = try await track.load(.naturalSize)
    let nominalFPS = Int((try await track.load(.nominalFrameRate)).rounded())
    let duration = try await asset.load(.duration)
    let source = PixelSize(width: Int(natural.width), height: Int(natural.height))

    let fps = flags["fps"].flatMap(Int.init) ?? (format == .gif ? 15 : max(1, nominalFPS))
    let width = flags["width"].flatMap(Int.init) ?? (format == .gif ? source.width / 2 : source.width)
    let start = flags["start"].flatMap(Double.init).map { CMTime(seconds: $0, preferredTimescale: 600) } ?? .zero
    let end = flags["end"].flatMap(Double.init).map { CMTime(seconds: $0, preferredTimescale: 600) } ?? duration

    let options = ExportOptions(format: format, timeRange: CMTimeRange(start: start, end: end), fps: fps,
                                size: CaptureGeometry.scaled(source, toWidth: width), isMuted: muted,
                                gifLossyQuality: flags["lossy"].flatMap(Int.init))
    try await ExportService().export(source: input, options: options, to: output) { _ in }
    let bytes = (try FileManager.default.attributesOfItem(atPath: output.path)[.size] as? Int) ?? 0
    print(bytes)
} catch {
    fail(error.localizedDescription)
}
