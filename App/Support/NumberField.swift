import KaptCore
import SwiftUI

/// A size field that accepts arithmetic (`1280/2`), commits after 500 ms of no typing, on Return or on
/// focus loss, and shakes when the value is rejected or clamped (Kap `KeyboardNumberInput`).
struct NumberField: View {
    let label: String
    /// The current value to show while not editing.
    let value: Int?
    var width: CGFloat = 64
    var height: CGFloat = 32
    /// Returns `true` when the value was clamped (the field shakes).
    let commit: (Int) -> Bool

    @State private var text = ""
    @State private var shakes = 0
    @State private var debounce: Task<Void, Never>?
    @FocusState private var focused: Bool

    var body: some View {
        TextField(label, text: $text)
            .textFieldStyle(.roundedBorder)
            .font(.system(size: 12).monospacedDigit())
            .frame(width: width, height: height)
            .focused($focused)
            .shake(shakes)
            .accessibilityLabel(label)
            .onAppear { text = value.map(String.init) ?? "" }
            .onChange(of: value) { _, new in
                if !focused { text = new.map(String.init) ?? "" }
            }
            .onChange(of: text) { _, _ in
                guard focused else { return }
                debounce?.cancel()
                debounce = Task {
                    try? await Task.sleep(for: .milliseconds(500))
                    guard !Task.isCancelled, !text.isEmpty else { return }
                    apply(restoreOnFailure: false)
                }
            }
            .onSubmit { apply(restoreOnFailure: true) }
            .onChange(of: focused) { _, isFocused in
                if !isFocused { apply(restoreOnFailure: true) }
            }
    }

    private func apply(restoreOnFailure: Bool) {
        debounce?.cancel()
        guard let number = ArithmeticInput.evaluate(text), number.isFinite, abs(number) < 1e7 else {
            if restoreOnFailure || !text.isEmpty {
                shakes += 1
                text = value.map(String.init) ?? ""
            }
            return
        }
        let rounded = Int(number.rounded())
        if commit(rounded) { shakes += 1 }
        if restoreOnFailure { text = value.map(String.init) ?? text }
    }
}
