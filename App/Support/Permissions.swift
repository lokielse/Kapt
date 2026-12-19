import AppKit
import AVFoundation
import KaptCore

/// Checks run before the overlay opens (Kap `ensureScreenCapturePermissions`, cropper.ts mic dialog).
@MainActor
enum Permissions {
    static func ensureForOverlay() -> Bool {
        guard ensureScreenRecording() else { return false }
        ensureMicrophoneIfEnabled()
        return true
    }

    private static let promptedBuildKey = "screenCapturePromptedBuild"

    private static func ensureScreenRecording() -> Bool {
        if ScreenCapturePermission.isGranted { return true }
        // macOS shows its own prompt once per app identity, so our alert would only stack on
        // top of it. Ad-hoc builds get a new identity per build, so the system prompts again
        // after an update: key the "already prompted" flag by build number.
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? ""
        let systemWillPrompt = Defaults.store.string(forKey: promptedBuildKey) != build
        ScreenCapturePermission.request()
        if systemWillPrompt {
            Defaults.store.set(build, forKey: promptedBuildKey)
            return false
        }
        let alert = NSAlert()
        alert.messageText = "Kapt needs Screen Recording permission"
        alert.informativeText = "Allow Kapt in System Settings → Privacy & Security → Screen & System Audio Recording. macOS may ask you to quit and reopen Kapt."
        alert.addButton(withTitle: "Open System Settings")
        alert.addButton(withTitle: "Cancel")
        NSApp.activate()
        if alert.runModal() == .alertFirstButtonReturn {
            open("Privacy_ScreenCapture")
        }
        return false
    }

    private static func ensureMicrophoneIfEnabled() {
        guard Defaults.recordAudio else { return }
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized:
            return
        case .notDetermined:
            Task { if await !AVCaptureDevice.requestAccess(for: .audio) { Defaults.recordAudio = false } }
        default:
            let alert = NSAlert()
            alert.alertStyle = .warning
            alert.messageText = "Kapt cannot access the microphone."
            alert.informativeText = "Audio recording is enabled but Kapt does not have access to the microphone. Continue without audio or grant Kapt access to the microphone in System Settings."
            alert.addButton(withTitle: "Open System Settings")
            alert.addButton(withTitle: "Continue")
            NSApp.activate()
            if alert.runModal() == .alertFirstButtonReturn {
                open("Privacy_Microphone")
            }
            Defaults.recordAudio = false
        }
    }

    private static func open(_ pane: String) {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)") {
            NSWorkspace.shared.open(url)
        }
    }
}
