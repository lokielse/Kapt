import SwiftUI

/// What the action bar's controls do; provided by `ActionBarController`.
@MainActor
struct ActionBarActions {
    var record: () -> Void = {}
    var showApplications: () -> Void = {}
    var toggleFullscreen: () -> Void = {}
    var showMore: () -> Void = {}
    var dragChanged: () -> Void = {}
    var dragEnded: () -> Void = {}
    var cancel: () -> Void = {}
}

/// Kap's action bar layout (`components/action-bar/**`): 464 × 64, left and right halves of 200 pt that
/// cross-fade between main and advanced controls, with the record button in the middle.
struct ActionBarView: View {
    @Bindable var bar: ActionBarModel
    let selection: SelectionModel?
    let mic: MicLevelMonitor
    let actions: ActionBarActions

    private static let fade = 0.2

    var body: some View {
        HStack(spacing: 0) {
            ZStack(alignment: .leading) {
                mainLeft.modifier(CrossFade(visible: !bar.isAdvanced))
                AdvancedLeft(bar: bar, selection: selection).modifier(CrossFade(visible: bar.isAdvanced))
            }
            .frame(width: 200, height: 64)
            RecordButton(hasSelection: selection?.rect != nil, showsRipples: mic.isAboveThreshold, action: actions.record)
            ZStack(alignment: .leading) {
                mainRight.modifier(CrossFade(visible: !bar.isAdvanced))
                AdvancedRight(selection: selection).modifier(CrossFade(visible: bar.isAdvanced))
            }
            .frame(width: 200, height: 64)
        }
        .frame(width: ActionBarModel.size.width, height: ActionBarModel.size.height)
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 2)
            .onChanged { _ in actions.dragChanged() }
            .onEnded { _ in actions.dragEnded() })
        .onExitCommand(perform: actions.cancel) // Esc closes the overlay even when the bar has focus
    }

    private var mainLeft: some View {
        HStack(spacing: 0) {
            BarIcon(symbol: "crop", help: "Crop: set an exact size or ratio") {
                guard selection?.isFullscreen != true else { return }
                bar.isAdvanced = true
            }
            .padding(.leading, 32)
            .padding(.trailing, 64)
            BarIcon(symbol: "macwindow.on.rectangle", help: "Select an app window", active: selection?.selectedAppName != nil,
                    action: actions.showApplications)
            Spacer(minLength: 0)
        }
    }

    private var mainRight: some View {
        HStack(spacing: 0) {
            let isFullscreen = selection?.isFullscreen == true
            BarIcon(help: isFullscreen ? "Exit fullscreen selection" : "Select the whole display", active: isFullscreen,
                    action: actions.toggleFullscreen) {
                FullscreenGlyph(exit: isFullscreen)
            }
                .padding(.leading, 56)
                .padding(.trailing, 64)
            BarIcon(symbol: "ellipsis", help: "More", action: actions.showMore)
            Spacer(minLength: 0)
        }
    }
}

/// Kap's 0.2 s cross-fade: the outgoing side fades first, the incoming one after a 0.2 s delay.
private struct CrossFade: ViewModifier {
    let visible: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .opacity(visible ? 1 : 0)
            .allowsHitTesting(visible)
            .disabled(!visible)
            .accessibilityHidden(!visible)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.2).delay(visible ? 0.2 : 0), value: visible)
    }
}

/// A 24 pt icon button (SF Symbol or custom glyph) with a tooltip and VoiceOver label.
struct BarIcon<Glyph: View>: View {
    let help: String
    var active = false
    let action: () -> Void
    @ViewBuilder let glyph: () -> Glyph

    init(help: String, active: Bool = false, action: @escaping () -> Void, @ViewBuilder glyph: @escaping () -> Glyph) {
        self.help = help
        self.active = active
        self.action = action
        self.glyph = glyph
    }

    var body: some View {
        Button(action: action) {
            glyph()
                .frame(width: 24, height: 24)
                .foregroundStyle(active ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(help)
        .accessibilityLabel(help)
    }
}

extension BarIcon where Glyph == AnyView {
    init(symbol: String, help: String, active: Bool = false, action: @escaping () -> Void) {
        self.init(help: help, active: active, action: action) {
            AnyView(Image(systemName: symbol).font(.system(size: 18, weight: .regular)))
        }
    }
}

/// Kap's fullscreen / exit-fullscreen glyphs (Material icons in `renderer/vectors/{fullscreen,exit-fullscreen}.js`):
/// four corner brackets, pointing outward to enter and inward to exit. Drawn on Kap's 24-unit grid.
struct FullscreenGlyph: View {
    let exit: Bool

    var body: some View {
        Canvas { context, size in
            let s = size.width / 24
            var path = Path()
            if exit {
                for (corner, a, b) in [((15.0, 15.0), (19.0, 15.0), (15.0, 19.0)), ((9.0, 15.0), (5.0, 15.0), (9.0, 19.0)),
                                       ((9.0, 9.0), (5.0, 9.0), (9.0, 5.0)), ((15.0, 9.0), (19.0, 9.0), (15.0, 5.0))] {
                    path.move(to: CGPoint(x: a.0 * s, y: a.1 * s))
                    path.addLine(to: CGPoint(x: corner.0 * s, y: corner.1 * s))
                    path.addLine(to: CGPoint(x: b.0 * s, y: b.1 * s))
                }
            } else {
                for (corner, a, b) in [((4.0, 4.0), (4.0, 9.0), (9.0, 4.0)), ((20.0, 4.0), (15.0, 4.0), (20.0, 9.0)),
                                       ((20.0, 20.0), (20.0, 15.0), (15.0, 20.0)), ((4.0, 20.0), (9.0, 20.0), (4.0, 15.0))] {
                    path.move(to: CGPoint(x: a.0 * s, y: a.1 * s))
                    path.addLine(to: CGPoint(x: corner.0 * s, y: corner.1 * s))
                    path.addLine(to: CGPoint(x: b.0 * s, y: b.1 * s))
                }
            }
            context.stroke(path, with: .foreground, style: StrokeStyle(lineWidth: 2 * s, lineCap: .butt, lineJoin: exit ? .miter : .round))
        }
        .frame(width: 22, height: 22)
    }
}
