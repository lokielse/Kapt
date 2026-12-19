import SwiftUI

/// The editor's content: the video with hover controls, and the options bar under it.
struct EditorView: View {
    @Bindable var document: EditorDocument
    let thumbnails: ThumbnailCache
    @State private var hovering = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if case let .converting(id) = document.mode, let job = ExportQueue.shared.jobs.first(where: { $0.id == id }) {
            ConversionView(document: document, job: job, thumbnails: thumbnails)
        } else {
            editor
        }
    }

    private var editor: some View {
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

    /// Starts a conversion (wired by the conversion feature).
    var convert: () -> Void = {}

    @ViewBuilder private var optionsBar: some View {
        OptionsBar(document: document, options: $document.options, userEditedSize: $document.userEditedSize, convert: convert)
    }
}
