import CoreGraphics

/// Coordinate conversions between AppKit, Core Graphics and ScreenCaptureKit.
///
/// - AppKit global space: origin at the bottom-left of the primary display, y grows upward.
/// - CG / `SCWindow.frame` global space: origin at the top-left of the primary display, y grows downward.
/// - `SCStreamConfiguration.sourceRect`: display-local points, origin at the display's top-left.
public enum CaptureGeometry {
    /// Converts an AppKit global rect to a display-local, top-left-origin rect for `sourceRect`.
    public static func sourceRect(forGlobalRect rect: CGRect, displayFrame: CGRect) -> CGRect {
        CGRect(x: rect.minX - displayFrame.minX,
               y: displayFrame.maxY - rect.maxY,
               width: rect.width,
               height: rect.height)
    }

    /// Inverse of ``sourceRect(forGlobalRect:displayFrame:)``.
    public static func globalRect(forSourceRect rect: CGRect, displayFrame: CGRect) -> CGRect {
        CGRect(x: rect.minX + displayFrame.minX,
               y: displayFrame.maxY - rect.maxY,
               width: rect.width,
               height: rect.height)
    }

    /// Converts a top-left-origin global rect (CG / `SCWindow.frame`) to AppKit global coordinates.
    public static func appKitRect(fromTopLeftGlobal rect: CGRect, primaryDisplayHeight: CGFloat) -> CGRect {
        CGRect(x: rect.minX, y: primaryDisplayHeight - rect.maxY, width: rect.width, height: rect.height)
    }

    /// Pixel size for a point size at a backing scale, each side floored to even (minimum 2).
    public static func evenPixelSize(points: CGSize, scale: CGFloat) -> PixelSize {
        PixelSize(width: Int((points.width * scale).rounded(.down)),
                  height: Int((points.height * scale).rounded(.down))).evened
    }

    /// Aspect-preserving resize to a target width; both sides even (minimum 2).
    public static func scaled(_ size: PixelSize, toWidth width: Int) -> PixelSize {
        let w = PixelSize.even(width)
        let h = Int((Double(w) * Double(size.height) / Double(size.width)).rounded())
        return PixelSize(width: w, height: PixelSize.even(h))
    }
}
