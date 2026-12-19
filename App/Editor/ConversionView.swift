import KaptCore
import SwiftUI

/// Kap's conversion view (`components/editor/conversion/**`): a column with a title row, a preview with
/// progress, and the file details. The finished preview can be dragged into any app. Kap fixes the column
/// at 370 pt, which leaves wide margins in a 900 pt window; Kapt sizes it to the window instead.
struct ConversionView: View {
    @Bindable var document: EditorDocument
    let job: ExportJob
    let thumbnails: ThumbnailCache
    @State private var preview: NSImage?
    @State private var confirmingCancel = false

    private static let margin: CGFloat = 40
    private static let titleBar: CGFloat = 28
    /// Title row, details and the spacing between them.
    private static let chrome: CGFloat = 28 + 40 + 2 * 16

    private var aspect: CGFloat {
        CGFloat(max(1, job.options.size.width)) / CGFloat(max(1, job.options.size.height))
    }

    var body: some View {
        GeometryReader { geometry in
            let available = CGSize(width: geometry.size.width - 2 * Self.margin,
                                   height: geometry.size.height - Self.titleBar - 2 * Self.margin - Self.chrome)
            let width = max(320, min(available.width, available.height * aspect))
            VStack(spacing: 16) {
                titleRow
                previewArea(width: width)
                details
            }
            .frame(width: width)
            .padding(.top, Self.titleBar) // centred in the area below the title bar (traffic lights)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Color(white: 0x22 / 255))
        .task { preview = await thumbnails.previewImage(at: job.options.timeRange.start.seconds) }
        .onExitCommand { if job.isRunning { confirmingCancel = true } }
        .confirmationDialog("Are you sure you want to discard this conversion?", isPresented: $confirmingCancel) {
            Button("Discard", role: .destructive) {
                ExportQueue.shared.cancel(job)
                document.mode = .editing
            }
        } message: {
            Text("Any progress will be lost.")
        }
    }

    private var titleRow: some View {
        HStack {
            if job.isRunning {
                Button("Cancel") { confirmingCancel = true }
            } else {
                Button {
                    document.mode = .editing
                } label: {
                    Label("Back", systemImage: "chevron.left")
                }
            }
            Spacer()
            switch job.status {
            case let .done(url, _):
                Button("Copy") { ExportQueue.copy(url) }
                Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
            case .failed:
                Button("Retry") { ExportQueue.shared.retry(job) }
            case .running, .cancelled:
                EmptyView()
            }
        }
        .controlSize(.regular)
    }

    private func previewArea(width: CGFloat) -> some View {
        ZStack {
            Group {
                if let preview {
                    Image(nsImage: preview).resizable().aspectRatio(contentMode: .fit)
                } else {
                    Color.black
                }
            }
            .opacity(job.isRunning ? 0.5 : 1)
            if case let .running(progress) = job.status {
                ProgressView(value: progress)
                    .progressViewStyle(.circular)
                    .controlSize(.large)
                    .accessibilityLabel("Converting")
            }
            if case .failed = job.status {
                Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 32)).foregroundStyle(.yellow)
            }
        }
        .frame(width: width, height: width / aspect)
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .onDrag {
            guard let url = job.resultURL else { return NSItemProvider() }
            return NSItemProvider(contentsOf: url) ?? NSItemProvider()
        }
        .help(job.resultURL == nil ? "" : "Drag the file into any app")
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(job.title).font(.system(size: 13, weight: .semibold)).lineLimit(1).truncationMode(.middle)
            switch job.status {
            case let .failed(message):
                Text(message).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
            case .cancelled:
                Text("Cancelled").foregroundStyle(.secondary)
            case let .done(_, bytes):
                Text(([job.formatTitle, ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)] + specs)
                    .joined(separator: " · "))
                    .foregroundStyle(.secondary)
            case let .running(progress):
                Text(([job.formatTitle, "\(Int(progress * 100))%"] + specs).joined(separator: " · ")).foregroundStyle(.secondary)
            }
        }
        .font(.system(size: 12))
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var specs: [String] {
        ["\(job.options.size.width) × \(job.options.size.height)", "\(job.options.fps) fps", job.durationText]
    }
}
