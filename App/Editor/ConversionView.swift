import KaptCore
import SwiftUI

/// Kap's conversion view (`components/editor/conversion/**`): a 370 pt column with a title row, a preview
/// with progress, and the file details. The finished preview can be dragged into any app.
struct ConversionView: View {
    @Bindable var document: EditorDocument
    let job: ExportJob
    let thumbnails: ThumbnailCache
    @State private var preview: NSImage?
    @State private var confirmingCancel = false

    var body: some View {
        VStack(spacing: 16) {
            titleRow
            previewArea
            details
        }
        .frame(width: 370)
        .padding(.top, 28) // clear the title bar (traffic lights) so the column is centred in the visible area
        .frame(maxWidth: .infinity, maxHeight: .infinity)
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
        let aspect = CGFloat(max(1, job.options.size.width)) / CGFloat(max(1, job.options.size.height))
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
        .frame(width: 370, height: min(370 / aspect, 300))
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
