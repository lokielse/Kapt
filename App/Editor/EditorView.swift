import SwiftUI

/// The editor's content: the video with hover controls, and the options bar under it.
struct EditorView: View {
    @Bindable var document: EditorDocument
    let thumbnails: ThumbnailCache
    @State private var hovering = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .bottom) {
                PlayerView(player: document.player)
                PlaybackControls(document: document, thumbnails: thumbnails)
                    .opacity(hovering ? 1 : 0)
                    .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: hovering)
            }
            .onHover { hovering = $0 }
            optionsBar
        }
        .background(Color(white: 0x22 / 255))
    }

    @ViewBuilder private var optionsBar: some View {
        Color.clear.frame(height: EditorWindow.optionsBarHeight)
    }
}
