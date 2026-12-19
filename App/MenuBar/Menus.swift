import AppKit
import AVFoundation

/// An NSMenuItem that runs a closure.
final class ActionMenuItem: NSMenuItem {
    private let handler: () -> Void

    init(_ title: String, key: String = "", modifiers: NSEvent.ModifierFlags = .command, handler: @escaping () -> Void) {
        self.handler = handler
        super.init(title: title, action: #selector(fire), keyEquivalent: key)
        keyEquivalentModifierMask = modifiers
        target = self
    }

    @available(*, unavailable) required init(coder: NSCoder) { fatalError() }

    @objc private func fire() { handler() }
}

/// App-level actions the menus trigger. Set by later features; items are disabled while `nil`.
@MainActor
enum AppActions {
    static var openSettings: (() -> Void)?
    static var openVideo: (() -> Void)?
    static var showExportHistory: (() -> Void)?
}

@MainActor
enum Menus {
    /// Kap's cog menu (`main/menus/cog.ts`), plus System Audio.
    static func cog() -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false
        menu.addItem(ActionMenuItem("About Kapt") {
            NSApp.activate()
            NSApp.orderFrontStandardAboutPanel(nil)
        })
        menu.addItem(.separator())
        menu.addItem(optional("Settings…", key: ",", AppActions.openSettings))
        menu.addItem(.separator())
        if AVCaptureDevice.authorizationStatus(for: .audio) == .authorized {
            menu.addItem(microphoneItem())
        }
        let systemAudio = ActionMenuItem("System Audio") { Defaults.systemAudio.toggle() }
        systemAudio.state = Defaults.systemAudio ? .on : .off
        menu.addItem(systemAudio)
        menu.addItem(.separator())
        menu.addItem(optional("Open Video…", key: "o", AppActions.openVideo))
        menu.addItem(optional("Export History", key: "", AppActions.showExportHistory))
        menu.addItem(.separator())
        menu.addItem(ActionMenuItem("Quit Kapt", key: "q") { NSApp.terminate(nil) })
        return menu
    }

    /// Kap's record menu (`main/menus/record.ts`): elapsed time, Pause/Resume, Stop, Quit.
    static func record(coordinator: SessionCoordinator) -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false
        let duration = NSMenuItem(title: format(coordinator.elapsed), action: nil, keyEquivalent: "")
        duration.isEnabled = false
        menu.addItem(duration)
        menu.addItem(.separator())
        if coordinator.state == .paused {
            menu.addItem(ActionMenuItem("Resume") { coordinator.resume() })
        } else {
            menu.addItem(ActionMenuItem("Pause") { coordinator.pause() })
        }
        menu.addItem(ActionMenuItem("Stop") { coordinator.stop() })
        menu.addItem(.separator())
        menu.addItem(ActionMenuItem("Quit Kapt", key: "q") { NSApp.terminate(nil) })

        // Keep the elapsed time live while the menu is open.
        TimerMenuDelegate.shared.track(duration, coordinator: coordinator)
        menu.delegate = TimerMenuDelegate.shared
        return menu
    }

    static func format(_ seconds: TimeInterval) -> String {
        let s = Int(seconds)
        return String(format: "%d:%02d", s / 60, s % 60)
    }

    private static func optional(_ title: String, key: String, _ action: (() -> Void)?) -> NSMenuItem {
        let item = ActionMenuItem(title, key: key) { action?() }
        item.isEnabled = action != nil
        return item
    }

    private static func microphoneItem() -> NSMenuItem {
        let item = NSMenuItem(title: "Microphone", action: nil, keyEquivalent: "")
        let submenu = NSMenu()
        submenu.autoenablesItems = false
        let enabled = Defaults.recordAudio
        let selected = Defaults.audioInputDeviceID
        let none = ActionMenuItem("None") { Defaults.recordAudio = false }
        none.state = enabled ? .off : .on
        submenu.addItem(none)
        let defaultName = AVCaptureDevice.default(for: .audio)?.localizedName
        let systemDefault = ActionMenuItem("System Default" + (defaultName.map { " (\($0))" } ?? "")) {
            Defaults.recordAudio = true
            Defaults.audioInputDeviceID = nil
        }
        systemDefault.state = enabled && selected == nil ? .on : .off
        submenu.addItem(systemDefault)
        for device in AudioDevices.inputs() {
            let deviceItem = ActionMenuItem(device.localizedName) {
                Defaults.recordAudio = true
                Defaults.audioInputDeviceID = device.uniqueID
            }
            deviceItem.state = enabled && selected == device.uniqueID ? .on : .off
            submenu.addItem(deviceItem)
        }
        item.submenu = submenu
        return item
    }
}

enum AudioDevices {
    static func inputs() -> [AVCaptureDevice] {
        AVCaptureDevice.DiscoverySession(deviceTypes: [.microphone, .external], mediaType: .audio, position: .unspecified).devices
    }

    /// The device to record: the chosen one if still connected, else the system default.
    static func selectedInputID() -> String? {
        if let id = Defaults.audioInputDeviceID, inputs().contains(where: { $0.uniqueID == id }) { return id }
        return AVCaptureDevice.default(for: .audio)?.uniqueID
    }
}

/// Stops the record menu's refresh timer when the menu closes.
@MainActor
private final class TimerMenuDelegate: NSObject, NSMenuDelegate {
    static let shared = TimerMenuDelegate()
    private var timer: Timer?
    private weak var item: NSMenuItem?
    private weak var coordinator: SessionCoordinator?

    func track(_ item: NSMenuItem, coordinator: SessionCoordinator) {
        self.item = item
        self.coordinator = coordinator
        timer?.invalidate()
        let timer = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        RunLoop.main.add(timer, forMode: .eventTracking)
        self.timer = timer
    }

    private func refresh() {
        guard let item, let coordinator else { return }
        item.title = Menus.format(coordinator.elapsed)
    }

    func menuDidClose(_ menu: NSMenu) {
        timer?.invalidate()
        timer = nil
    }
}
