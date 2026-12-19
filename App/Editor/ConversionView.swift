import KaptCore
import SwiftUI

/// Kap's conversion view (`components/editor/conversion/**`): a column with a title row, a preview with
/// progress, and the file details. The finished preview can be dragged into any app. Kap keeps the 900 pt
/// editor window around a 370 pt column; Kapt shrinks the window to fit the column instead (`EditorWindow`),
/// fixed size while converting.
struct ConversionView: View {
    @Bindable var document: EditorDocument
    let job: ExportJob
    let thumbnails: ThumbnailCache
    @State private var preview: NSImage?
    @State private var confirmingCancel = false

    private static let columnWidth: CGFloat = 480
    private static let maxPreviewHeight: CGFloat = 400
    private static let margin: CGFloat = 32
    private static let top: CGFloat = 40 // below the traffic lights
    private static let titleRowHeight: CGFloat = 28
    private static let detailsHeight: CGFloat = 36
    private static let spacing: CGFloat = 16

    static func previewSize(aspect: CGFloat) -> CGSize {
        let height = min(columnWidth / aspect, maxPreviewHeight)
        return CGSize(width: height * aspect, height: height)
    }

    /// The window content size for a video of this aspect ratio.
    static func contentSize(aspect: CGFloat) -> CGSize {
        CGSize(width: columnWidth + 2 * margin,
               height: top + titleRowHeight + spacing + previewSize(aspect: aspect).height + spacing + detailsHeight + margin)
    }

    static func aspect(of job: ExportJob) -> CGFloat {
        CGFloat(max(1, job.options.size.width)) / CGFloat(max(1, job.options.size.height))
    }

    var body: some View {
        VStack(spacing: Self.spacing) {
            titleRow.frame(height: Self.titleRowHeight)
            previewArea
            details.frame(height: Self.detailsHeight, alignment: .top)
        }
        .frame(width: Self.columnWidth)
        .padding(.top, Self.top)
        .padding(.bottom, Self.margin)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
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

    private var previewArea: some View {
        let size = Self.previewSize(aspect: Self.aspect(of: job))
        return ZStack {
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
        .frame(width: size.width, height: size.height)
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
