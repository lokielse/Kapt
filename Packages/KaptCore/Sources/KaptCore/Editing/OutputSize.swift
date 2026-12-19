import Foundation

/// Export size presets and linked W/H fields, as in Kap's editor (`components/editor/options/left.tsx`).
/// Heights use `ceil` for landscape sources and `floor` for portrait ones, widths the opposite (Kap's rule).
public enum OutputSize {
    public static let percents = [100, 75, 50, 33, 25, 20, 10]

    public static func preset(percent: Int, source: PixelSize) -> PixelSize {
        let width = Int((Double(source.width) * Double(percent) / 100).rounded())
        return PixelSize(width: width, height: height(forWidth: width, source: source))
    }

    public static func fitting(width: Int, source: PixelSize) -> (size: PixelSize, clamped: Bool) {
        let ratio = Double(source.width) / Double(source.height)
        let minimum = max(1, Int(ceil(ratio)))
        let w = min(max(width, minimum), source.width)
        return (PixelSize(width: w, height: height(forWidth: w, source: source)), w != width)
    }

    public static func fitting(height: Int, source: PixelSize) -> (size: PixelSize, clamped: Bool) {
        let ratio = Double(source.width) / Double(source.height)
        let minimum = max(1, Int(ceil(1 / ratio)))
        let h = min(max(height, minimum), source.height)
        let raw = Double(h) * ratio
        let w = Int(ratio > 1 ? floor(raw) : ceil(raw))
        return (PixelSize(width: w, height: h), h != height)
    }

    public static func label(for size: PixelSize, source: PixelSize) -> String {
        let percent = Int((Double(size.width) / Double(source.width) * 100).rounded())
        return "\(size.width) x \(size.height) (\(percent == 100 ? "Original" : "\(percent)%"))"
    }

    public static func percentLabel(width: Int, source: PixelSize) -> String {
        "\(Int((Double(width) / Double(source.width) * 100).rounded()))%"
    }

    private static func height(forWidth width: Int, source: PixelSize) -> Int {
        let ratio = Double(source.width) / Double(source.height)
        let raw = Double(width) / ratio
        return Int(ratio > 1 ? ceil(raw) : floor(raw))
    }
}

/// Frame rates offered in the editor's FPS pop-up, capped at the recording's rate.
public enum FrameRateOptions {
    public static let standard = [5, 10, 12, 15, 20, 24, 25, 30, 50, 60]

    public static func values(sourceFPS: Int) -> [Int] {
        var values = standard.filter { $0 <= sourceFPS }
        if sourceFPS > 5, !values.contains(sourceFPS) { values.append(sourceFPS) }
        return values.isEmpty ? [5] : values.sorted()
    }
}

/// Kap's timestamped file name (`main/utils/timestamped-name.ts`): `Kapt 2026-12-19 at 10.15.30`.
public enum RecordingName {
    public static func make(date: Date, prefix: String = "Kapt", ext: String? = nil, timeZone: TimeZone = .current) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = timeZone
        formatter.dateFormat = "yyyy-MM-dd 'at' HH.mm.ss"
        return "\(prefix) \(formatter.string(from: date))" + (ext.map { ".\($0)" } ?? "")
    }
}
