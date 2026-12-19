import AppKit
@preconcurrency import UserNotifications

/// "File saved successfully!" (Kap `save-file-plugin.ts`); clicking reveals the file.
@MainActor
final class Notifications: NSObject, UNUserNotificationCenterDelegate {
    static let shared = Notifications()

    static func fileSaved(_ url: URL) {
        UNUserNotificationCenter.current().delegate = shared
        // Async APIs only: completion-handler closures written here would inherit main-actor isolation and
        // trap when the framework calls them on a background queue (Swift 6 runtime check).
        Task {
            let center = UNUserNotificationCenter.current()
            guard (try? await center.requestAuthorization(options: [.alert])) == true else { return }
            let content = UNMutableNotificationContent()
            content.title = "File saved successfully!"
            content.body = url.lastPathComponent
            content.userInfo = ["path": url.path]
            try? await center.add(UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil))
        }
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        guard let path = response.notification.request.content.userInfo["path"] as? String else { return }
        await MainActor.run { NSWorkspace.shared.activateFileViewerSelecting([URL(filePath: path)]) }
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                            willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner]
    }
}
