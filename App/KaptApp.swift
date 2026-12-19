import AppKit
import SwiftUI

@main
struct KaptApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        // Kapt is a menu bar app; its windows are AppKit-managed (see AppDelegate).
        Settings { EmptyView() }
            .commands {
                CommandGroup(replacing: .appSettings) {
                    Button("Settings…") { SettingsController.shared.show() }
                        .keyboardShortcut(",")
                }
                CommandGroup(replacing: .newItem) {
                    Button("Open Video…") { AppDelegate.showOpenPanel() }
                        .keyboardShortcut("o")
                }
                CommandGroup(replacing: .saveItem) {
                    Button("Save Original…") { EditorController.shared.saveOriginalForKeyWindow() }
                        .keyboardShortcut("s")
                }
            }
    }
}
