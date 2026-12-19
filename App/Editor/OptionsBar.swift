import KaptCore
import SwiftUI

/// Kap's options bar (`components/editor/options/left.tsx`, `right.tsx`), 48 pt, native small controls.
struct OptionsBar: View {
    @Bindable var document: EditorDocument
    @Binding var options: EditorOptions
    @Binding var userEditedSize: Bool
    let convert: () -> Void

    @State private var estimate: Int64?
    @State private var estimating = false

    var body: some View {
        HStack(spacing: 8) {
            Text("Size")
            NumberField(label: "Width", value: options.size.width, width: 48, height: 22) { value in
                let result = OutputSize.fitting(width: value, source: document.sourceSize)
                setSize(result.size)
                return (result.size.width, result.clamped)
            }
            NumberField(label: "Height", value: options.size.height, width: 48, height: 22) { value in
                let result = OutputSize.fitting(height: value, source: document.sourceSize)
                setSize(result.size)
                return (result.size.height, result.clamped)
            }
            percentMenu
            Text("FPS").padding(.leading, 8)
            Picker("FPS", selection: Binding(get: { options.fps }, set: { options.fps = $0; userEditedSize = true })) {
                ForEach(FrameRateOptions.values(sourceFPS: document.sourceFPS), id: \.self) { Text("\($0)").tag($0) }
            }
            .labelsHidden()
            .frame(width: 60)
            Spacer(minLength: 8)
            Picker("Format", selection: Binding(get: { options.format }, set: { changeFormat($0) })) {
                ForEach(ExportFormat.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            .labelsHidden()
            .frame(width: 112)
            destinationMenu
            Text(estimateText)
                .foregroundStyle(.secondary)
                .frame(minWidth: 56, alignment: .trailing)
                .help("Estimated file size")
            Button("Convert", action: convert)
                .keyboardShortcut(.return, modifiers: .command) // not plain Return: that commits the size fields
                .buttonStyle(.borderedProminent)
        }
        .font(.system(size: 12))
        .controlSize(.small)
        .padding(.horizontal, 16)
        .frame(height: EditorWindow.optionsBarHeight)
        .task(id: estimateKey) { await updateEstimate() }
    }

    private var percentMenu: some View {
        let source = document.sourceSize
        let presets = OutputSize.percents.map { OutputSize.preset(percent: $0, source: source) }
        return Menu(OutputSize.percentLabel(width: options.size.width, source: source)) {
            if !presets.contains(options.size) {
                Toggle("Custom", isOn: .constant(true))
                Divider()
            }
            ForEach(presets, id: \.self) { size in
                Toggle(OutputSize.label(for: size, source: source),
                       isOn: Binding(get: { options.size == size }, set: { _ in setSize(size) }))
            }
        }
        .menuStyle(.button)
        .frame(width: 68)
        .help("Size presets")
    }

    private var destinationMenu: some View {
        Menu(options.destination.title) {
            Button("Save to Disk") { setDestination(.saveToDisk) }
            Button("Copy to Clipboard") { setDestination(.copyToClipboard) }
            Menu("Open With") {
                ForEach(Destination.openWithApps(for: options.format), id: \.self) { app in
                    Button(FileManager.default.displayName(atPath: app.path).replacingOccurrences(of: ".app", with: "")) {
                        setDestination(.openWith(app))
                    }
                }
            }
        }
        .menuStyle(.button)
        .fixedSize()
        .help("Destination")
    }

    private var estimateText: String {
        if estimating && estimate == nil { return "≈ …" }
        guard let estimate else { return "" }
        return "≈ " + ByteCountFormatter.string(fromByteCount: estimate, countStyle: .file)
    }

    private struct EstimateKey: Hashable {
        let options: EditorOptions
        let start: Double, end: Double, muted: Bool
    }

    private var estimateKey: EstimateKey {
        EstimateKey(options: options, start: document.trimStart.seconds, end: document.trimEnd.seconds, muted: document.isMuted)
    }

    private func updateEstimate() async {
        estimating = true
        defer { estimating = false }
        try? await Task.sleep(for: .milliseconds(500))
        guard !Task.isCancelled else { return }
        estimate = nil
        let value = try? await SizeEstimator(service: ExportService())
            .estimate(source: document.sourceURL, options: document.exportOptions(options))
        if !Task.isCancelled { estimate = value }
    }

    private func setSize(_ size: PixelSize) {
        options.size = size
        userEditedSize = true
    }

    private func changeFormat(_ format: ExportFormat) {
        options.format = format
        Defaults.store.set(format.rawValue, forKey: Defaults.Key.editorFormat)
        if !userEditedSize { (options.size, options.fps) = document.defaultSizeAndFPS(for: format) }
        if case let .openWith(app) = options.destination, !Destination.openWithApps(for: format).contains(app) {
            setDestination(.saveToDisk)
        }
    }

    private func setDestination(_ destination: Destination) {
        options.destination = destination
        Defaults.store.set(destination.storageValue, forKey: Defaults.Key.editorDestination)
    }
}
