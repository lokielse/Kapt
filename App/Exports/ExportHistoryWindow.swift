import AppKit
import KaptCore
import QuickLookThumbnailing
import SwiftUI

/// Kap's Exports window (`main/windows/exports.ts`, `components/exports/**`): 320 × 360, a list of
/// conversions, newest first. Click reveals the file; rows can be dragged into other apps.
@MainActor
final class ExportHistoryController: NSObject, NSWindowDelegate {
    static let shared = ExportHistoryController()
    private var window: NSWindow?
    private(set) var store = ExportHistoryStore(file: Paths.applicationSupport.appending(path: "exports.json"))
    let history = ExportHistoryModel()

    override init() {
        super.init()
        history.records = store.records
    }

    func record(_ job: ExportJob) {
        let status: String = switch job.status {
        case .done: "done"
        case let .failed(message): "failed: \(message)"
        case .cancelled: "cancelled"
        case .running: "running"
        }
        let bytes: Int64? = if case let .done(_, bytes) = job.status { bytes } else { nil }
        store.add(ExportRecord(id: job.id, title: job.title, fileURL: job.resultURL, bytes: bytes, createdAt: job.createdAt, status: status))
        try? store.save()
        history.records = store.records
    }

    func show() {
        if let window {
            window.makeKeyAndOrderFront(nil)
            NSApp.activate()
            return
        }
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 320, height: 360),
                              styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
        window.title = "Exports"
        window.titlebarAppearsTransparent = true
        window.isReleasedWhenClosed = false
        window.collectionBehavior = [.fullScreenNone]
        let effect = NSVisualEffectView()
        effect.material = .windowBackground
        effect.blendingMode = .behindWindow
        let hosting = NSHostingView(rootView: ExportHistoryView(queue: .shared, history: history))
        hosting.frame = effect.bounds
        hosting.autoresizingMask = [.width, .height]
        effect.addSubview(hosting)
        window.contentView = effect
        window.delegate = self
        window.center()
        self.window = window
        DockPolicy.windowOpened()
        window.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        window = nil
        DockPolicy.windowClosed()
    }
}

@MainActor @Observable
final class ExportHistoryModel {
    var records: [ExportRecord] = []
}

private struct ExportHistoryView: View {
    let queue: ExportQueue
    let history: ExportHistoryModel

    var body: some View {
        let liveIDs = Set(queue.jobs.map(\.id))
        let past = history.records.filter { !liveIDs.contains($0.id) }
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(queue.jobs) { job in
                    ExportRow(title: job.title, subtitle: subtitle(job), fileURL: job.resultURL, progress: progress(job),
                              cancel: job.isRunning ? { queue.cancel(job) } : nil)
                }
                ForEach(past) { record in
                    ExportRow(title: record.title, subtitle: subtitle(record), fileURL: record.fileURL, progress: nil, cancel: nil)
                }
                if queue.jobs.isEmpty && past.isEmpty {
                    Text("No exports yet").foregroundStyle(.secondary).padding(.top, 120)
                }
            }
        }
        .padding(.top, 28)
        .frame(width: 320, height: 360)
    }

    private func progress(_ job: ExportJob) -> Double? {
        if case let .running(p) = job.status { p } else { nil }
    }

    private func subtitle(_ job: ExportJob) -> String {
        switch job.status {
        case let .running(p): "Converting… \(Int(p * 100))%"
        case let .done(_, bytes): ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file) + " · " + relative(job.createdAt)
        case let .failed(message): "Failed - \(message)"
        case .cancelled: "Cancelled"
        }
    }

    private func subtitle(_ record: ExportRecord) -> String {
        if record.status == "done" {
            return (record.bytes.map { ByteCountFormatter.string(fromByteCount: $0, countStyle: .file) + " · " } ?? "") + relative(record.createdAt)
        }
        if record.status.hasPrefix("failed: ") { return "Failed - " + record.status.dropFirst("failed: ".count) }
        return record.status.capitalized
    }

    private func relative(_ date: Date) -> String {
        date.formatted(.relative(presentation: .named))
    }
}

private struct ExportRow: View {
    let title: String
    let subtitle: String
    let fileURL: URL?
    let progress: Double?
    let cancel: (() -> Void)?
    @State private var hovering = false
    @State private var thumbnail: NSImage?

    private var fileExists: Bool { fileURL.map { FileManager.default.fileExists(atPath: $0.path) } ?? false }

    var body: some View {
        HStack(spacing: 16) {
            ZStack {
                RoundedRectangle(cornerRadius: 4).fill(.quaternary)
                if let thumbnail { Image(nsImage: thumbnail).resizable().aspectRatio(contentMode: .fill) }
                if let progress {
                    ProgressView(value: progress).progressViewStyle(.circular).controlSize(.small)
                }
                if let cancel, hovering {
                    Button(action: cancel) {
                        Image(systemName: "xmark.circle.fill").font(.system(size: 20))
                    }
                    .buttonStyle(.plain)
                    .help("Cancel")
                }
            }
            .frame(width: 48, height: 48)
            .clipShape(RoundedRectangle(cornerRadius: 4))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).lineLimit(1).truncationMode(.middle)
                Text(subtitle).foregroundStyle(.secondary).lineLimit(1)
            }
            .font(.system(size: 12))
            Spacer(minLength: 0)
        }
        .padding(16)
        .frame(height: 80)
        .overlay(alignment: .bottom) { Divider() }
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .onTapGesture { if fileExists, let fileURL { NSWorkspace.shared.activateFileViewerSelecting([fileURL]) } }
        .onDrag { fileExists ? (fileURL.flatMap { NSItemProvider(contentsOf: $0) } ?? NSItemProvider()) : NSItemProvider() }
        .opacity(fileURL == nil || fileExists || progress != nil ? 1 : 0.5)
        .task(id: fileURL) { await loadThumbnail() }
    }

    private func loadThumbnail() async {
        guard fileExists, let fileURL else { return }
        let request = QLThumbnailGenerator.Request(fileAt: fileURL, size: CGSize(width: 48, height: 48), scale: 2,
                                                   representationTypes: .thumbnail)
        if let rep = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: request) {
            thumbnail = rep.nsImage
        }
    }
}
