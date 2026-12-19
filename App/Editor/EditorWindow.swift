import AppKit
import SwiftUI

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
        let hosting = NSHostingView(rootView: EditorView(document: document, thumbnails: ThumbnailCache(asset: document.asset)))
        hosting.translatesAutoresizingMaskIntoConstraints = false
        effect.addSubview(hosting)
        NSLayoutConstraint.activate([
            hosting.leadingAnchor.constraint(equalTo: effect.leadingAnchor),
            hosting.trailingAnchor.constraint(equalTo: effect.trailingAnchor),
            hosting.topAnchor.constraint(equalTo: effect.topAnchor),
            hosting.bottomAnchor.constraint(equalTo: effect.bottomAnchor),
        ])
        contentView = effect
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

    /// Keys that reach the window unhandled: Space play/pause, I/O trim, ←/→ frame step.
    override func keyDown(with event: NSEvent) {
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
