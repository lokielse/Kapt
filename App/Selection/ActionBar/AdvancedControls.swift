import SwiftUI

/// Advanced mode, left half (filled in by the advanced-mode task).
struct AdvancedLeft: View {
    @Bindable var bar: ActionBarModel
    let selection: SelectionModel?

    var body: some View {
        HStack(spacing: 0) {
            BarIcon(symbol: "chevron.left", help: "Back") { bar.isAdvanced = false }
                .padding(.horizontal, 16)
            Spacer(minLength: 0)
        }
    }
}

/// Advanced mode, right half.
struct AdvancedRight: View {
    let selection: SelectionModel?

    var body: some View {
        Spacer(minLength: 0)
    }
}
