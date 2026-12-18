import AppKit
import SwiftUI

@main
struct KaptApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        Settings { EmptyView() }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var controller: DevRecorderController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        let controller = DevRecorderController(statusItem: item)
        self.controller = controller
        controller.runAutomaticRecordingIfRequested()
    }
}
