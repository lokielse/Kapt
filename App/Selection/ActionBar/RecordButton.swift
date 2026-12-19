import SwiftUI

/// Kap's record button (`components/action-bar/record-button.js`): a 48 pt ring with a 24 pt red dot,
/// hollow until a selection exists. Fires on mouse-down, like Kap.
struct RecordButton: View {
    let hasSelection: Bool
    let showsRipples: Bool
    let action: () -> Void

    @State private var pressed = false
    @FocusState private var focused: Bool

    var body: some View {
        ZStack {
            if showsRipples && hasSelection {
                Ripple(delay: 0)
                Ripple(delay: 0.9)
            }
            Circle()
                .strokeBorder(focused ? Color.accentColor : Color.secondary.opacity(0.6), lineWidth: 2)
                .frame(width: 48, height: 48)
            if hasSelection {
                Circle().fill(Color(nsColor: .systemRed)).frame(width: 24, height: 24)
            } else {
                Circle().strokeBorder(Color.secondary, lineWidth: 2).frame(width: 24, height: 24)
            }
        }
        .frame(width: 64, height: 64)
        .contentShape(Circle())
        .gesture(DragGesture(minimumDistance: 0)
            .onChanged { _ in
                guard !pressed else { return }
                pressed = true
                if hasSelection { action() }
            }
            .onEnded { _ in pressed = false })
        .focusable(hasSelection)
        .focused($focused)
        .focusEffectDisabled() // the ring's own colour shows focus; no system focus halo
        .onKeyPress(.return) { fire() }
        .onKeyPress(.space) { fire() }
        .help("Start recording")
        .accessibilityLabel("Record")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { if hasSelection { action() } }
    }

    private func fire() -> KeyPress.Result {
        guard hasSelection else { return .ignored }
        action()
        return .handled
    }
}

/// One expanding ring: scale 1 → 1.3 and fade out over 1.8 s, repeating (Kap `ripple` animation).
private struct Ripple: View {
    let delay: Double
    @State private var animating = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Circle()
            .stroke(Color.secondary, lineWidth: 1)
            .frame(width: 48, height: 48)
            .scaleEffect(animating ? 1.3 : 1)
            .opacity(animating ? 0 : 1)
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.linear(duration: 1.8).delay(delay).repeatForever(autoreverses: false)) { animating = true }
            }
    }
}
