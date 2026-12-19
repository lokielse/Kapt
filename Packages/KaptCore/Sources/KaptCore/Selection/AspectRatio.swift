import Foundation

/// A width:height ratio, as shown in Kap's action bar.
public struct AspectRatio: Equatable, Hashable, Sendable, Codable {
    public var width: Int
    public var height: Int

    public init(width: Int, height: Int) {
        self.width = width
        self.height = height
    }

    /// Kap's ratio menu, in Kap's order (`renderer/utils/inputs.js` RATIOS).
    public static let presets: [AspectRatio] = [
        .init(width: 16, height: 9), .init(width: 5, height: 4), .init(width: 5, height: 3),
        .init(width: 4, height: 3), .init(width: 3, height: 2), .init(width: 1, height: 1),
    ]

    /// Kap's default ratio before anything is drawn.
    public static let defaultRatio = AspectRatio(width: 4, height: 3)

    public var swapped: AspectRatio { AspectRatio(width: height, height: width) }
    public var label: String { "\(width):\(height)" }
    public var isPreset: Bool { Self.presets.contains(self) }

    /// Port of npm `nearest-normal-aspect-ratio` (used by Kap): the closest j:i with both terms ≤ `maxTerm`.
    public static func nearestNormal(width: Double, height: Double, maxTerm: Int = 16) -> AspectRatio {
        guard width > 0, height > 0, width.isFinite, height.isFinite else { return AspectRatio(width: 1, height: 1) }
        let rotate = width > height
        let target = rotate ? height / width : width / height
        var best = (j: 1, i: 1)
        var bestValue = 1.0
        for i in 1...maxTerm {
            for j in 1...maxTerm {
                let value = Double(j) / Double(i)
                if abs(value - target) < abs(bestValue - target) {
                    bestValue = value
                    best = (j, i)
                }
            }
        }
        return rotate ? AspectRatio(width: best.i, height: best.j) : AspectRatio(width: best.j, height: best.i)
    }
}
