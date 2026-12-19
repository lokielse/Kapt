import CoreGraphics
import Foundation
import KaptCore

/// The selection saved per display (Kap persists `cropper` the same way).
struct SavedCropper: Codable, Equatable {
    var rect: CGRect
    var ratio: AspectRatio
}

/// Action bar position (display-local, top-left) and ratio lock (Kap `actionBar`).
struct SavedActionBar: Codable, Equatable {
    var origin: CGPoint?
    var ratioLocked = false
}

/// Typed access to UserDefaults. Keys mirror Kap's settings where they exist.
enum Defaults {
    nonisolated(unsafe) static var store = UserDefaults.standard

    enum Key {
        static let showCursor = "showCursor"
        static let highlightClicks = "highlightClicks"
        static let enableShortcuts = "enableShortcuts"
        static let loopExports = "loopExports"
        static let recordAudio = "recordAudio"
        static let audioInputDeviceID = "audioInputDeviceID"
        static let systemAudio = "systemAudio"
        static let record60fps = "record60fps"
        static let saveDirectory = "saveDirectory"
        static let lastSaveDirectory = "lastSaveDirectory"
        static let lossyGIF = "lossyGIF"
        static let actionBar = "actionBar"
        static let editorFormat = "editor.format"
        static let editorDestination = "editor.destination"
        static func cropper(_ displayUUID: String) -> String { "cropper.\(displayUUID)" }
    }

    static var defaultSaveDirectory: URL {
        URL.moviesDirectory.appending(path: "Kapt", directoryHint: .isDirectory)
    }

    static func register() {
        store.register(defaults: [
            Key.showCursor: true,
            Key.highlightClicks: false,
            Key.enableShortcuts: true,
            Key.loopExports: true,
            Key.recordAudio: false,
            Key.systemAudio: false,
            Key.record60fps: false,
            Key.lossyGIF: false,
        ])
    }

    static var showCursor: Bool { get { store.bool(forKey: Key.showCursor) } set { store.set(newValue, forKey: Key.showCursor) } }
    static var highlightClicks: Bool { get { store.bool(forKey: Key.highlightClicks) } set { store.set(newValue, forKey: Key.highlightClicks) } }
    static var enableShortcuts: Bool { get { store.bool(forKey: Key.enableShortcuts) } set { store.set(newValue, forKey: Key.enableShortcuts) } }
    static var loopExports: Bool { get { store.bool(forKey: Key.loopExports) } set { store.set(newValue, forKey: Key.loopExports) } }
    static var recordAudio: Bool { get { store.bool(forKey: Key.recordAudio) } set { store.set(newValue, forKey: Key.recordAudio) } }
    static var systemAudio: Bool { get { store.bool(forKey: Key.systemAudio) } set { store.set(newValue, forKey: Key.systemAudio) } }
    static var record60fps: Bool { get { store.bool(forKey: Key.record60fps) } set { store.set(newValue, forKey: Key.record60fps) } }
    static var lossyGIF: Bool { get { store.bool(forKey: Key.lossyGIF) } set { store.set(newValue, forKey: Key.lossyGIF) } }

    /// `nil` = the system default input device.
    static var audioInputDeviceID: String? {
        get { store.string(forKey: Key.audioInputDeviceID) }
        set { store.set(newValue, forKey: Key.audioInputDeviceID) }
    }

    static var saveDirectory: URL {
        get { store.url(forKey: Key.saveDirectory) ?? defaultSaveDirectory }
        set { store.set(newValue, forKey: Key.saveDirectory) }
    }

    static var lastSaveDirectory: URL? {
        get { store.url(forKey: Key.lastSaveDirectory) }
        set { store.set(newValue, forKey: Key.lastSaveDirectory) }
    }

    static var actionBar: SavedActionBar {
        get { decode(Key.actionBar) ?? SavedActionBar() }
        set { encode(newValue, Key.actionBar) }
    }

    static func cropper(displayUUID: String) -> SavedCropper? { decode(Key.cropper(displayUUID)) }
    static func setCropper(_ value: SavedCropper?, displayUUID: String) {
        if let value { encode(value, Key.cropper(displayUUID)) } else { store.removeObject(forKey: Key.cropper(displayUUID)) }
    }

    private static func decode<T: Decodable>(_ key: String) -> T? {
        store.data(forKey: key).flatMap { try? JSONDecoder().decode(T.self, from: $0) }
    }

    private static func encode<T: Encodable>(_ value: T, _ key: String) {
        store.set(try? JSONEncoder().encode(value), forKey: key)
    }
}
