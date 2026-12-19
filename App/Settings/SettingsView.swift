import AVFoundation
import KeyboardShortcuts
import ServiceManagement
import SwiftUI

/// Kap's General preferences (`preferences/categories/general.js`), with Kap's wording where it applies.
struct SettingsView: View {
    @AppStorage(Defaults.Key.showCursor) private var showCursor = true
    @AppStorage(Defaults.Key.highlightClicks) private var highlightClicks = false
    @AppStorage(Defaults.Key.enableShortcuts) private var enableShortcuts = true
    @AppStorage(Defaults.Key.loopExports) private var loopExports = true
    @AppStorage(Defaults.Key.recordAudio) private var recordAudio = false
    @AppStorage(Defaults.Key.systemAudio) private var systemAudio = false
    @AppStorage(Defaults.Key.record60fps) private var record60fps = false
    @AppStorage(Defaults.Key.lossyGIF) private var lossyGIF = false
    @State private var inputDevice = Defaults.audioInputDeviceID ?? ""
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var saveDirectory = Defaults.saveDirectory

    var body: some View {
        Form {
            Section {
                Toggle(isOn: $showCursor) { row("Show cursor", "Display the mouse cursor in your recordings") }
                Toggle(isOn: $highlightClicks) { row("Highlight clicks", nil) }
                    .disabled(!showCursor)
                    .padding(.leading, 16)
            }
            Section {
                Toggle(isOn: $enableShortcuts) { row("Keyboard shortcuts", "Toggle and customise keyboard shortcuts") }
                KeyboardShortcuts.Recorder("Toggle Kapt", name: .toggleKapt)
                    .disabled(!enableShortcuts)
                    .padding(.leading, 16)
            }
            Section {
                Toggle(isOn: $loopExports) { row("Loop exports", "Infinitely loop exports when supported") }
                Toggle(isOn: $lossyGIF) { row("Lossy GIF compression", "Smaller file size for a minor quality degradation.") }
            }
            Section {
                Toggle(isOn: $recordAudio) { row("Audio recording", "Record audio from input device") }
                    .onChange(of: recordAudio) { _, on in if on { requestMicrophone() } }
                Picker("Input device", selection: $inputDevice) {
                    Text("System Default").tag("")
                    ForEach(AudioDevices.inputs(), id: \.uniqueID) { Text($0.localizedName).tag($0.uniqueID) }
                }
                .disabled(!recordAudio)
                .padding(.leading, 16)
                .onChange(of: inputDevice) { _, id in Defaults.audioInputDeviceID = id.isEmpty ? nil : id }
                Toggle(isOn: $systemAudio) { row("System audio", "Record the sound your Mac plays") }
            }
            Section {
                Picker(selection: $record60fps) {
                    Text("30 FPS").tag(false)
                    Text("60 FPS").tag(true)
                } label: {
                    row("Capture frame rate", "Increased FPS impacts performance and file size")
                }
                Toggle(isOn: $launchAtLogin) { row("Start automatically", "Launch Kapt on system startup") }
                    .onChange(of: launchAtLogin) { _, on in setLaunchAtLogin(on) }
                LabeledContent {
                    Button("Choose…", action: chooseFolder)
                } label: {
                    row("Save to…", saveDirectory.path(percentEncoded: false).replacingOccurrences(of: NSHomeDirectory(), with: "~"))
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 480)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func row(_ title: String, _ subtitle: String?) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
            if let subtitle { Text(subtitle).font(.caption).foregroundStyle(.secondary) }
        }
    }

    private func requestMicrophone() {
        guard AVCaptureDevice.authorizationStatus(for: .audio) == .notDetermined else { return }
        AVCaptureDevice.requestAccess(for: .audio) { granted in
            if !granted { Task { @MainActor in recordAudio = false } }
        }
    }

    private func setLaunchAtLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            launchAtLogin = SMAppService.mainApp.status == .enabled
        }
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.directoryURL = saveDirectory
        guard panel.runModal() == .OK, let url = panel.url else { return }
        Defaults.saveDirectory = url
        saveDirectory = url
    }
}

/// The Settings window, AppKit-hosted (the SwiftUI Settings scene can't be opened from a menu bar app).
@MainActor
final class SettingsController: NSObject, NSWindowDelegate {
    static let shared = SettingsController()
    private var window: NSWindow?

    func show() {
        if let window {
            window.makeKeyAndOrderFront(nil)
            NSApp.activate()
            return
        }
        let window = NSWindow(contentViewController: NSHostingController(rootView: SettingsView()))
        window.title = "Kapt Settings"
        window.styleMask = [.titled, .closable]
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.center()
        self.window = window
        DockPolicy.windowOpened()
        window.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        window = nil
        DockPolicy.windowClosed()
    }
}
