/// A size in device pixels.
public struct PixelSize: Hashable, Sendable, Codable, CustomStringConvertible {
    public var width: Int
    public var height: Int

    public init(width: Int, height: Int) {
        self.width = width
        self.height = height
    }

    public var description: String { "\(width)×\(height)" }

    /// Each side floored to an even number, minimum 2 (H.264/HEVC 4:2:0 requires even dimensions).
    public var evened: PixelSize {
        PixelSize(width: PixelSize.even(width), height: PixelSize.even(height))
    }

    static func even(_ value: Int) -> Int { max(2, value - value % 2) }
}
