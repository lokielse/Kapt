import CoreGraphics

public enum ScreenCapturePermission {
    public static var isGranted: Bool { CGPreflightScreenCaptureAccess() }

    /// Shows the system prompt (first time only) and returns the current state.
    @discardableResult
    public static func request() -> Bool { CGRequestScreenCaptureAccess() }
}
