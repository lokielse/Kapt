import AVFoundation
import SwiftUI

/// Kap's play bar (`components/editor/controls/play-bar.tsx`): 4 pt track, gradient range, white 5 × 16
/// handles, playhead, and a 132 × 88 hover thumbnail with a time label.
struct TrimBar: View {
    @Bindable var document: EditorDocument
    let thumbnails: ThumbnailCache

    @State private var hoverX: CGFloat?
    @State private var dragging: Handle?
    @State private var thumbnail: NSImage?
    @State private var thumbnailTask: Task<Void, Never>?

    private enum Handle { case start, end }
    static let gradient = LinearGradient(stops: [
        .init(color: Color(red: 0x93 / 255, green: 0, blue: 1), location: 0),
        .init(color: Color(red: 0x52 / 255, green: 0x72 / 255, blue: 0xE2 / 255), location: 0.49),
        .init(color: Color(red: 0x05 / 255, green: 0xE6 / 255, blue: 0xB5 / 255), location: 0.98),
    ], startPoint: .leading, endPoint: .trailing)

    var body: some View {
        GeometryReader { geo in
            let width = geo.size.width
            let start = x(document.trimStart, width), end = x(document.trimEnd, width)
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.2)).frame(height: 4)
                Capsule().fill(Self.gradient)
                    .overlay(Capsule().strokeBorder(.white.opacity(0.1), lineWidth: 0.5))
                    .frame(width: max(0, end - start), height: 4)
                    .offset(x: start)
                Rectangle().fill(.white).frame(width: 1, height: 10)
                    .offset(x: x(document.currentTime, width) - 0.5)
                handle(at: start, width: width, which: .start)
                handle(at: end, width: width, which: .end)
            }
            .frame(height: 16)
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .onTapGesture { location in document.seek(to: time(location.x, width)) }
            .onContinuousHover { phase in
                if case let .active(location) = phase { hover(location.x, width) } else { hoverX = nil }
            }
            .overlay(alignment: .topLeading) { preview(width: width) }
        }
        .frame(height: 24)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Trim")
        .accessibilityValue("\(document.trimStart.clockString) to \(document.trimEnd.clockString)")
    }

    private func handle(at position: CGFloat, width: CGFloat, which: Handle) -> some View {
        RoundedRectangle(cornerRadius: 2)
            .fill(.white)
            .frame(width: 5, height: 16)
            .shadow(color: .black.opacity(0.1), radius: 1, y: 1)
            .offset(x: position - 2.5)
            .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .named("trim"))
                .onChanged { value in
                    dragging = which
                    document.player.pause()
                    let t = time(value.location.x, width)
                    let gap = document.frameDuration
                    if which == .start {
                        document.trimStart = max(.zero, min(t, document.trimEnd - gap))
                        document.seek(to: document.trimStart)
                    } else {
                        document.trimEnd = min(document.duration, max(t, document.trimStart + gap))
                        document.seek(to: document.trimEnd)
                    }
                }
                .onEnded { _ in dragging = nil })
            .coordinateSpace(name: "trim")
    }

    @ViewBuilder
    private func preview(width: CGFloat) -> some View {
        if let hoverX, dragging == nil {
            let t = time(hoverX, width)
            let inRange = t >= document.trimStart && t <= document.trimEnd
            let label = inRange ? (t - document.trimStart) : t
            VStack(spacing: 4) {
                Group {
                    if let thumbnail {
                        Image(nsImage: thumbnail).resizable().aspectRatio(contentMode: .fill)
                    } else {
                        Color.black
                    }
                }
                .frame(width: 132, height: 88)
                .clipShape(RoundedRectangle(cornerRadius: 4))
                Text(label.clockString).font(.system(size: 11).monospacedDigit()).foregroundStyle(.white)
                    .shadow(radius: 1)
            }
            .offset(x: min(max(0, hoverX - 66), width - 132), y: -(88 + 20 + 8))
            .allowsHitTesting(false)
        }
    }

    private func hover(_ px: CGFloat, _ width: CGFloat) {
        hoverX = px
        let seconds = time(px, width).seconds
        thumbnailTask?.cancel()
        thumbnailTask = Task {
            let image = await thumbnails.image(at: seconds)
            if !Task.isCancelled { thumbnail = image }
        }
    }

    private func x(_ t: CMTime, _ width: CGFloat) -> CGFloat {
        let d = document.duration.seconds
        guard d > 0, t.seconds.isFinite else { return 0 }
        return CGFloat(t.seconds / d) * width
    }

    private func time(_ px: CGFloat, _ width: CGFloat) -> CMTime {
        guard width > 0 else { return .zero }
        let fraction = min(max(0, px / width), 1)
        return CMTime(seconds: fraction * document.duration.seconds, preferredTimescale: 600)
    }
}
