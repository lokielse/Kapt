import AppKit
import KaptCore

/// Opens one editor per file (re-opening focuses it) and handles closing (Kap `main/windows/editor.ts`).
@MainActor
final class EditorController: NSObject, NSWindowDelegate {
    static let shared = EditorController()
    private var windows: [URL: EditorWindow] = [:]
    private var confirmedClose: Set<URL> = []
    /// Decides whether a closed new recording's `.mov` can be deleted now (exports may still read it).
    var sourceClosed: (EditorDocument) -> Void = { document in
        ExportQueue.shared.sourceEditorClosed(document.sourceURL, isNewRecording: document.isNewRecording)
    }

    func saveOriginalForKeyWindow() {
        (NSApp.keyWindow as? EditorWindow)?.saveOriginal()
    }

    func open(_ url: URL, isNewRecording: Bool, pointScale: CGFloat = 1) {
        if let window = windows[url] {
            window.makeKeyAndOrderFront(nil)
            NSApp.activate()
            return
        }
        let document = EditorDocument(sourceURL: url, isNewRecording: isNewRecording, pointScale: pointScale)
        Task {
            do {
                try await document.load()
            } catch {
                Alerts.show("Kapt can’t open “\(url.lastPathComponent)”.", info: error.localizedDescription)
                return
            }
            let window = EditorWindow(document: document)
            window.delegate = self
            windows[url] = window
            window.applyInitialSize()
            DockPolicy.windowOpened()
            window.makeKeyAndOrderFront(nil)
            // Kapt is usually not the active app when a recording stops (the click went to the menu bar),
            // so the editor would open behind the frontmost app's windows.
            NSApp.activate()
        }
    }

    var openDocuments: [EditorDocument] { windows.values.map(\.document) }

    // MARK: NSWindowDelegate

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        guard let window = sender as? EditorWindow, window.document.isNewRecording,
              !confirmedClose.contains(window.document.sourceURL) else { return true }
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "Are you sure that you want to discard this recording?"
        alert.informativeText = "You will no longer be able to edit and export the original recording."
        alert.addButton(withTitle: "Discard")
        alert.addButton(withTitle: "Cancel")
        alert.beginSheetModal(for: window) { [weak self, weak window] response in
            guard response == .alertFirstButtonReturn, let self, let window else { return }
            self.confirmedClose.insert(window.document.sourceURL)
            window.close()
        }
        return false
    }

    func windowWillClose(_ notification: Notification) {
        guard let window = notification.object as? EditorWindow else { return }
        let document = window.document
        document.close()
        windows[document.sourceURL] = nil
        confirmedClose.remove(document.sourceURL)
        sourceClosed(document)
        DockPolicy.windowClosed()
    }
}
