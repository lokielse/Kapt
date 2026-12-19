import SwiftUI

/// Horizontal shake for rejected input (Kap's `shake` class on fields).
struct ShakeEffect: GeometryEffect {
    var progress: CGFloat
    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func effectValue(size: CGSize) -> ProjectionTransform {
        let offsets: [CGFloat] = [0, -6, 6, -4, 4, 0]
        let t = progress.truncatingRemainder(dividingBy: 1) * CGFloat(offsets.count - 1)
        let i = min(Int(t), offsets.count - 2)
        let x = offsets[i] + (offsets[i + 1] - offsets[i]) * (t - CGFloat(i))
        return ProjectionTransform(CGAffineTransform(translationX: progress == 0 ? 0 : x, y: 0))
    }
}

extension View {
    /// Shakes each time `trigger` increments.
    func shake(_ trigger: Int) -> some View {
        modifier(ShakeEffect(progress: CGFloat(trigger)))
            .animation(.linear(duration: 0.3), value: trigger)
    }
}
