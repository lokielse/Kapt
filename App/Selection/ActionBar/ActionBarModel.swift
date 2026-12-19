import AppKit

/// Action bar state (Kap `containers/action-bar.js`). Position is display-local, top-left origin.
@MainActor @Observable
final class ActionBarModel {
    static let size = CGSize(width: 464, height: 64)

    var isAdvanced = false
    /// `nil` = Kap's default: horizontally centred, top at 80 % of the display height.
    var origin: CGPoint? = Defaults.actionBar.origin

    func origin(in bounds: CGSize) -> CGPoint {
        let o = origin ?? CGPoint(x: (bounds.width - Self.size.width) / 2, y: ceil(bounds.height * 0.8))
        return CGPoint(x: min(max(0, o.x), bounds.width - Self.size.width),
                       y: min(max(0, o.y), bounds.height - Self.size.height))
    }

    func saveOrigin(_ point: CGPoint) {
        origin = point
        var bar = Defaults.actionBar
        bar.origin = point
        Defaults.actionBar = bar
    }
}
