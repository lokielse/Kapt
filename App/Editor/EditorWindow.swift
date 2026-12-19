import AppKit
import KaptCore
import SwiftUI
import UniformTypeIdentifiers

/// Kap's editor window: dark, hidden title bar with traffic lights over the video, min 360 × 392.
final class EditorWindow: NSWindow {
    static let optionsBarHeight: CGFloat = 48
    static let minSize = CGSize(width: 360, height: 392)

    let document: EditorDocument

    init(document: EditorDocument) {
        self.document = document
        super.init(contentRect: CGRect(origin: .zero, size: CGSize(width: 900, height: 554)),
                   styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                   backing: .buffered, defer: false)
        titlebarAppearsTransparent = true
        titleVisibility = .hidden
        appearance = NSAppearance(named: .darkAqua)
        isReleasedWhenClosed = false
        title = document.title
        minSize = Self.minSize
        tabbingMode = .disallowed
        isDocumentEdited = document.isNewRecording
        let effect = NSVisualEffectView()
        effect.material = .windowBackground
        effect.blendingMode = .behindWindow
        effect.state = .active
        var root = EditorView(document: document, thumbnails: ThumbnailCache(asset: document.asset))
        root.convert = { [weak self] in self?.convert() }
        let hosting = NSHostingView(rootView: root)
        hosting.translatesAutoresizingMaskIntoConstraints = false
        hosting.sizingOptions = [] // the window size is ours (video aspect), not SwiftUI's ideal size
        effect.addSubview(hosting)
        NSLayoutConstraint.activate([
            hosting.leadingAnchor.constraint(equalTo: effect.leadingAnchor),
            hosting.trailingAnchor.constraint(equalTo: effect.trailingAnchor),
            hosting.topAnchor.constraint(equalTo: effect.topAnchor),
            hosting.bottomAnchor.constraint(equalTo: effect.bottomAnchor),
        ])
        contentView = effect
        observeMode()
    }

    // MARK: Conversion view sizing

    /// The editing frame to return to when the user goes back from the conversion view.
    private var editingFrame: NSRect?

    private func observeMode() {
        withObservationTracking {
            _ = document.mode
        } onChange: { [weak self] in
            Task { @MainActor in
                self?.modeChanged()
                self?.observeMode()
            }
        }
    }

    /// The conversion view gets a window sized to fit it, not resizable; going back restores the editor.
    private func modeChanged() {
        let animate = !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        switch document.mode {
        case let .converting(id):
            guard editingFrame == nil, let job = ExportQueue.shared.jobs.first(where: { $0.id == id }) else { return }
            editingFrame = frame
            styleMask.remove(.resizable)
            minSize = .zero
            let content = ConversionView.contentSize(aspect: ConversionView.aspect(of: job))
            var target = frameRect(forContentRect: NSRect(origin: .zero, size: content))
            target.origin = NSPoint(x: frame.midX - target.width / 2, y: frame.maxY - target.height) // keep the top centre
            setFrame(target, display: true, animate: animate)
        case .editing:
            guard let editingFrame else { return }
            self.editingFrame = nil
            styleMask.insert(.resizable)
            minSize = Self.minSize
            setFrame(editingFrame, display: true, animate: animate)
        }
    }

    /// Video aspect-fit into 900 × 506 plus the options bar, capped at 80 % of the visible screen.
    func applyInitialSize() {
        let w = Double(document.sourceSize.width), h = Double(document.sourceSize.height)
        var size = CGSize(width: 900, height: 900 * h / w)
        if size.height > 506 { size = CGSize(width: 506 * w / h, height: 506) }
        size.height += Self.optionsBarHeight
        if let visible = (screen ?? NSScreen.main)?.visibleFrame {
            size.width = min(size.width, visible.width * 0.8)
            size.height = min(size.height, visible.height * 0.8)
        }
        size.width = max(size.width, Self.minSize.width)
        size.height = max(size.height, Self.minSize.height)
        setContentSize(size)
        center()
    }

    /// Convert: Save to Disk asks for the location first (Kap `save-file-plugin.ts`), then the window
    /// switches to the conversion view.
    func convert() {
        guard document.mode == .editing else { return }
        guard document.options.destination == .saveToDisk else {
            document.mode = .converting(ExportQueue.shared.start(document: document, saveURL: nil).id)
            return
        }
        let ext = document.options.format.fileExtension
        let panel = NSSavePanel()
        panel.nameFieldStringValue = RecordingName.make(date: Date(), ext: ext)
        panel.allowedContentTypes = [document.options.format == .gif ? .gif : .mpeg4Movie]
        let directory = Defaults.lastSaveDirectory ?? Defaults.saveDirectory
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        panel.directoryURL = directory
        panel.beginSheetModal(for: self) { [weak self] response in
            guard response == .OK, let self, let url = panel.url else { return }
            Defaults.lastSaveDirectory = url.deletingLastPathComponent()
            self.document.mode = .converting(ExportQueue.shared.start(document: self.document, saveURL: url).id)
        }
    }

    /// File ▸ Save Original… (⌘S) for new recordings: a copy of the recorded `.mov`.
    func saveOriginal() {
        guard document.isNewRecording else { return }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = document.title + ".mov"
        panel.allowedContentTypes = [.quickTimeMovie]
        panel.beginSheetModal(for: self) { [document] response in
            guard response == .OK, let url = panel.url else { return }
            try? FileManager.default.removeItem(at: url)
            do {
                try FileManager.default.copyItem(at: document.sourceURL, to: url)
            } catch {
                Alerts.show("Kapt couldn’t save the original recording.", info: error.localizedDescription)
            }
        }
    }

    /// Keys that reach the window unhandled: Space play/pause, I/O trim, ←/→ frame step.
    override func keyDown(with event: NSEvent) {
        guard document.mode == .editing else { return super.keyDown(with: event) }
        switch (event.keyCode, event.charactersIgnoringModifiers?.lowercased()) {
        case (49, _): document.togglePlay()
        case (_, "i"): document.setIn()
        case (_, "o"): document.setOut()
        case (123, _): document.step(-1)
        case (124, _): document.step(1)
        default: super.keyDown(with: event)
        }
    }
}
