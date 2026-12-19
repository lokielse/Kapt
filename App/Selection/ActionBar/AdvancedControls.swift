import KaptCore
import SwiftUI

/// Advanced mode, left half (Kap `controls/advanced.js`): Back · ratio pop-up · ratio lock.
struct AdvancedLeft: View {
    @Bindable var bar: ActionBarModel
    let selection: SelectionModel?

    var body: some View {
        HStack(spacing: 0) {
            BarIcon(symbol: "chevron.left", help: "Back") { bar.isAdvanced = false }
                .padding(.horizontal, 8)
            ratioMenu
                .padding(.horizontal, 8)
            lockToggle
            Spacer(minLength: 0)
        }
        .padding(.leading, 8)
    }

    private var ratioMenu: some View {
        Menu {
            ForEach(AspectRatio.presets, id: \.self) { ratio in
                Toggle(ratio.label, isOn: Binding(get: { selection?.ratio == ratio }, set: { _ in pick(ratio) }))
            }
            if let current = selection?.ratio, !current.isPreset {
                Divider()
                Toggle("Custom \(current.label)", isOn: .constant(true))
            }
        } label: {
            Text(selection?.ratio.label ?? AspectRatio.defaultRatio.label)
                .font(.system(size: 12).monospacedDigit())
        }
        .menuStyle(.button)
        .frame(width: 96, height: 32)
        .help("Aspect ratio")
        .accessibilityLabel("Aspect ratio")
    }

    private var lockToggle: some View {
        let locked = selection?.ratioLocked == true
        return Button {
            selection?.ratioLocked.toggle()
        } label: {
            Image(systemName: "link")
                .font(.system(size: 14, weight: .medium))
                .frame(width: 32, height: 32)
                .foregroundStyle(locked ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
                .background(RoundedRectangle(cornerRadius: 6).fill(locked ? AnyShapeStyle(.tint) : AnyShapeStyle(.quaternary)))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(locked ? "Unlock aspect ratio" : "Lock aspect ratio")
        .accessibilityLabel("Lock aspect ratio")
        .accessibilityValue(locked ? "On" : "Off")
    }

    /// Kap `setRatio`: apply keeping the width, and lock the ratio.
    private func pick(_ ratio: AspectRatio) {
        guard let selection else { return }
        selection.ratio = ratio
        selection.ratioLocked = true
        if let rect = selection.rect {
            selection.setRect(CropperGeometry.apply(ratio: ratio, to: rect, bounds: selection.bounds), updateRatio: false)
            selection.commit()
        }
    }
}

/// Advanced mode, right half: W · swap · H.
struct AdvancedRight: View {
    let selection: SelectionModel?

    var body: some View {
        HStack(spacing: 8) {
            NumberField(label: "Width", value: selection?.rect.map { Int($0.width.rounded()) }) { value in
                update(\.width) { rect, model in
                    CropperGeometry.setWidth(value, of: rect, ratio: model.ratio, ratioLocked: model.ratioLocked, bounds: model.bounds)
                }
            }
            Button(action: swap) {
                Image(systemName: "arrow.left.arrow.right")
                    .font(.system(size: 13, weight: .medium))
                    .frame(width: 32, height: 32)
                    .background(RoundedRectangle(cornerRadius: 6).fill(.quaternary))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Swap width and height")
            .accessibilityLabel("Swap width and height")
            NumberField(label: "Height", value: selection?.rect.map { Int($0.height.rounded()) }) { value in
                update(\.height) { rect, model in
                    CropperGeometry.setHeight(value, of: rect, ratio: model.ratio, ratioLocked: model.ratioLocked, bounds: model.bounds)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.leading, 8)
    }

    /// Without a selection, typing a size creates one from the display centre (Kap's default x/y).
    private func update(_ dimension: KeyPath<CGRect, CGFloat>,
                        _ change: (CGRect, SelectionModel) -> (rect: CGRect, clamped: Bool)) -> (applied: Int, clamped: Bool) {
        guard let model = selection, !model.isFullscreen else {
            return (Int((selection?.rect?[keyPath: dimension] ?? 0).rounded()), true)
        }
        let rect = model.rect ?? CGRect(x: model.bounds.width / 2, y: model.bounds.height / 2, width: 0, height: 0)
        let result = change(rect, model)
        model.setRect(result.rect, updateRatio: true)
        model.commit()
        return (Int(result.rect[keyPath: dimension].rounded()), result.clamped)
    }

    private func swap() {
        guard let model = selection, let rect = model.rect, !model.isFullscreen else { return }
        let result = CropperGeometry.swapDimensions(rect, ratio: model.ratio, bounds: model.bounds)
        model.setRect(result.rect, updateRatio: false)
        model.ratio = result.ratio
        model.commit()
    }
}
