import Foundation

/// Locates the gifski executable.
public enum Gifski {
    /// Lookup order: the app bundle's `Contents/Helpers/gifski`, `$KAPT_GIFSKI`, then Homebrew (development only).
    public static func locate(bundle: Bundle = .main,
                              environment: [String: String] = ProcessInfo.processInfo.environment) -> URL? {
        var candidates = [bundle.bundleURL.appending(path: "Contents/Helpers/gifski")]
        if let override = environment["KAPT_GIFSKI"], !override.isEmpty { candidates.append(URL(filePath: override)) }
        candidates.append(URL(filePath: "/opt/homebrew/bin/gifski"))
        return candidates.first { FileManager.default.isExecutableFile(atPath: $0.path) }
    }
}
