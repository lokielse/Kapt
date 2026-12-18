import CoreMedia
import Foundation
import ImageIO
import Synchronization
import Testing
@testable import KaptCore

private let hasGifski = Gifski.locate() != nil
private let sourceSize = PixelSize(width: 640, height: 400)

private func gifOptions(fps: Int = 10, size: PixelSize = PixelSize(width: 320, height: 200),
                        seconds: Double = 2, lossy: Int? = nil, loops: Bool = true) -> ExportOptions {
    ExportOptions(format: .gif, timeRange: CMTimeRange(start: .zero, duration: .seconds(seconds)), fps: fps,
                  size: size, isMuted: true, gifLossyQuality: lossy, loops: loops)
}

private func exporter() -> GIFExporter { GIFExporter(gifskiURL: Gifski.locate()!) }

private func frames(_ url: URL) -> (count: Int, width: Int, height: Int, totalDelay: Double, source: CGImageSource) {
    let source = CGImageSourceCreateWithURL(url as CFURL, nil)!
    let count = CGImageSourceGetCount(source)
    let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as! [CFString: Any]
    var delay = 0.0
    for i in 0..<count {
        let p = CGImageSourceCopyPropertiesAtIndex(source, i, nil) as! [CFString: Any]
        let gif = p[kCGImagePropertyGIFDictionary] as! [CFString: Any]
        delay += (gif[kCGImagePropertyGIFUnclampedDelayTime] as? Double) ?? (gif[kCGImagePropertyGIFDelayTime] as! Double)
    }
    return (count, props[kCGImagePropertyPixelWidth] as! Int, props[kCGImagePropertyPixelHeight] as! Int, delay, source)
}

private func centerPixel(_ source: CGImageSource, _ index: Int) -> (Int, Int, Int) {
    let image = CGImageSourceCreateImageAtIndex(source, index, nil)!
    let context = CGContext(data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    let x = image.width / 2, y = image.height / 2
    context.draw(image, in: CGRect(x: -x, y: -(image.height - 1 - y), width: image.width, height: image.height))
    let p = context.data!.assumingMemoryBound(to: UInt8.self)
    return (Int(p[0]), Int(p[1]), Int(p[2]))
}

@Test func argumentsLooping() {
    let o = ExportOptions(format: .gif, timeRange: CMTimeRange(start: .zero, duration: .seconds(1)), fps: 15,
                          size: PixelSize(width: 720, height: 450), isMuted: true)
    #expect(GIFExporter.arguments(options: o, output: URL(filePath: "/t/o.gif")) ==
        ["--fps", "15", "--width", "720", "--height", "450", "--quality", "90", "--repeat", "0",
         "--y4m-color-override", "bt709", "--quiet", "-o", "/t/o.gif", "-"])
}

@Test func argumentsLossyNoLoop() {
    let o = gifOptions(fps: 15, size: PixelSize(width: 721, height: 451), lossy: 70, loops: false)
    #expect(GIFExporter.arguments(options: o, output: URL(filePath: "/t/o.gif")) ==
        ["--fps", "15", "--width", "720", "--height", "450", "--quality", "90", "--lossy-quality", "70",
         "--repeat", "-1", "--y4m-color-override", "bt709", "--quiet", "-o", "/t/o.gif", "-"])
}

@Test func locateFindsEnvironmentOverride() throws {
    let fake = tmp("gifski")
    try Data("#!/bin/sh\n".utf8).write(to: fake)
    try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: fake.path)
    #expect(Gifski.locate(bundle: Bundle(for: BundleToken.self), environment: ["KAPT_GIFSKI": fake.path]) == fake)
}

private final class BundleToken {}

@Test(.enabled(if: hasGifski))
func exportsGIF() async throws {
    let source = try await TestMedia.makeRecording(at: tmp("s.mov"), size: sourceSize, fps: 30, seconds: 2, audio: [])
    let out = tmp("o.gif")
    try await exporter().export(source: source, options: gifOptions(), to: out) { _ in }
    let f = frames(out)
    #expect((18...20).contains(f.count))
    #expect(f.width == 320 && f.height == 200)
    #expect(abs(f.totalDelay - 2.0) <= 0.1)
}

@Test(.enabled(if: hasGifski))
func gifColorRoundTrip() async throws {
    let colors: [TestMedia.RGB] = [(255, 0, 0), (0, 255, 0), (0, 0, 255), (128, 128, 128)]
    let source = try await TestMedia.makeRecording(at: tmp("c.mov"), size: sourceSize, fps: 30, seconds: 4, audio: [],
                                                   colors: colors.flatMap { Array(repeating: $0, count: 30) })
    let out = tmp("c.gif")
    try await exporter().export(source: source, options: gifOptions(fps: 1, seconds: 4), to: out) { _ in }
    let f = frames(out)
    #expect(f.count == 4)
    for (i, expected) in colors.enumerated() {
        let actual = centerPixel(f.source, i)
        let delta = (abs(actual.0 - Int(expected.0)) + abs(actual.1 - Int(expected.1)) + abs(actual.2 - Int(expected.2))) / 3
        #expect(delta <= 6, "frame \(i): expected \(expected), got \(actual)")
    }
}

@Test(.enabled(if: hasGifski))
func gifOverwritesExistingFile() async throws {
    let source = try await TestMedia.makeRecording(at: tmp("s.mov"), size: sourceSize, fps: 30, seconds: 1, audio: [])
    let out = tmp("o.gif")
    try Data("junk".utf8).write(to: out)
    try await exporter().export(source: source, options: gifOptions(seconds: 1), to: out) { _ in }
    #expect(frames(out).count > 1)
}

@Test(.enabled(if: hasGifski))
func gifProgressEndsAtOne() async throws {
    let source = try await TestMedia.makeRecording(at: tmp("s.mov"), size: sourceSize, fps: 30, seconds: 1, audio: [])
    let values = Mutex<[Double]>([])
    try await exporter().export(source: source, options: gifOptions(seconds: 1), to: tmp("p.gif")) { p in
        values.withLock { $0.append(p) }
    }
    let collected = values.withLock { $0 }
    #expect(collected == collected.sorted())
    #expect(collected.last == 1.0)
}

@Test(.enabled(if: hasGifski))
func gifCancelKillsProcessAndDeletesFile() async throws {
    let source = try await TestMedia.makeRecording(at: tmp("s.mov"), size: sourceSize, fps: 30, seconds: 3, audio: [])
    let out = tmp("cancel.gif")
    let started = Mutex(false)
    let release = DispatchSemaphore(value: 0)
    let gif = exporter()
    let task = Task {
        try await gif.export(source: source, options: gifOptions(seconds: 3), to: out) { _ in
            let first = started.withLock { s -> Bool in defer { s = true }; return !s }
            if first { _ = release.wait(timeout: .now() + 5) }
        }
    }
    while !started.withLock({ $0 }) { try await Task.sleep(for: .milliseconds(5)) }
    task.cancel()
    release.signal()
    await #expect(throws: CancellationError.self) { try await task.value }
    #expect(!FileManager.default.fileExists(atPath: out.path))
}

@Test func missingGifskiThrows() async throws {
    let source = try await TestMedia.makeRecording(at: tmp("s.mov"), size: sourceSize, fps: 30, seconds: 1, audio: [])
    await #expect(throws: ExportError.gifskiNotFound) {
        try await GIFExporter(gifskiURL: URL(filePath: "/nonexistent/gifski"))
            .export(source: source, options: gifOptions(seconds: 1), to: tmp("x.gif")) { _ in }
    }
}

@Test func serviceRoutesFormats() async throws {
    let source = try await TestMedia.makeRecording(at: tmp("s.mov"), size: sourceSize, fps: 30, seconds: 1, audio: [])
    let service = ExportService(gifskiURL: nil)
    await #expect(throws: ExportError.gifskiNotFound) {
        try await service.export(source: source, options: gifOptions(seconds: 1), to: tmp("x.gif")) { _ in }
    }
    let mp4 = tmp("x.mp4")
    var options = gifOptions(seconds: 1)
    options.format = .mp4H264
    try await service.export(source: source, options: options, to: mp4) { _ in }
    #expect(FileManager.default.fileExists(atPath: mp4.path))
}

@Test func gifCancelDuringFinalEncodeTerminatesProcess() async throws {
    // A fake gifski that consumes all input, then keeps "encoding" for 6 s.
    let fake = tmp("slow-gifski")
    try Data("#!/bin/sh\ncat >/dev/null\nsleep 6\n".utf8).write(to: fake)
    try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: fake.path)
    let source = try await TestMedia.makeRecording(at: tmp("s.mov"), size: sourceSize, fps: 30, seconds: 1, audio: [])
    let out = tmp("slow.gif")
    let fed = Mutex(false)
    let task = Task {
        try await GIFExporter(gifskiURL: fake).export(source: source, options: gifOptions(seconds: 1), to: out) { p in
            if p >= 0.999 { fed.withLock { $0 = true } }
        }
    }
    while !fed.withLock({ $0 }) { try await Task.sleep(for: .milliseconds(5)) }
    try await Task.sleep(for: .milliseconds(100))
    let clock = ContinuousClock()
    let start = clock.now
    task.cancel()
    await #expect(throws: CancellationError.self) { try await task.value }
    #expect(clock.now - start < .seconds(2))
    #expect(!FileManager.default.fileExists(atPath: out.path))
}
