import SwiftUI
import UIKit

extension Color {
    /// Color from a hex string; falls back to a neutral placeholder when invalid.
    init(hex: String?) {
        if let hex, let rgb = ColorMath.rgb(fromHex: hex) {
            self.init(.sRGB, red: rgb.r, green: rgb.g, blue: rgb.b, opacity: 1)
        } else {
            self.init(.systemGray5)
        }
    }
}

/// Rounded paint swatch. Shows a dashed outline when no color is set.
struct SwatchView: View {
    let hex: String?
    var size: CGFloat = 36
    var cornerRadius: CGFloat = 10

    private var isValid: Bool { hex.flatMap { ColorMath.rgb(fromHex: $0) } != nil }

    var body: some View {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .fill(isValid ? Color(hex: hex) : Color.clear)
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(
                        isValid ? Color.primary.opacity(0.12) : Theme.textSecondary.opacity(0.5),
                        style: StrokeStyle(lineWidth: 1, dash: isValid ? [] : [4, 3])
                    )
            }
            .overlay {
                if !isValid {
                    Image(systemName: "paintbrush")
                        .font(.system(size: size * 0.4))
                        .foregroundStyle(Theme.textSecondary)
                }
            }
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

/// Numeric text field bound to a Double. Accepts "." or "," as decimal separator.
struct DecimalField: View {
    let title: String
    @Binding var value: Double
    var suffix: String?
    var width: CGFloat?
    /// Spoken by VoiceOver instead of the short placeholder (e.g. "Wall 1 width").
    var accessibilityName: String?
    var alignment: TextAlignment = .trailing
    var font: Font?
    /// Unit drawn right after the typed digits (e.g. "12 ft") while the field still fills the row.
    var inlineSuffix: String?
    var onFocusChange: ((Bool) -> Void)?

    @State private var text = ""
    @FocusState private var isFocused: Bool

    var body: some View {
        HStack(spacing: 4) {
            TextField(title, text: $text)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(alignment)
                .font(font)
                .monospacedDigit()
                .focused($isFocused)
                .frame(width: width)
                .frame(maxWidth: width == nil ? .infinity : nil)
                .accessibilityLabel(accessibilityName ?? title)
                .accessibilityIdentifier(accessibilityName ?? title)
                .overlay(alignment: .leading) {
                    if let inlineSuffix {
                        HStack(alignment: .firstTextBaseline, spacing: 4) {
                            // Invisible copy of the text measures where the digits end.
                            Text(text.isEmpty ? title : text)
                                .font(font)
                                .monospacedDigit()
                                .hidden()
                            Text(inlineSuffix)
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(Theme.textSecondary)
                                .lineLimit(1)
                                .fixedSize()
                        }
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                    }
                }
                .onChange(of: text) { _, newValue in
                    let normalized = newValue.replacingOccurrences(of: ",", with: ".")
                    if let parsed = Double(normalized), parsed.isFinite {
                        if parsed != value { value = parsed }
                    } else if newValue.isEmpty, value != 0 {
                        value = 0
                    }
                }
            if let suffix {
                Text(suffix)
                    .foregroundStyle(Theme.textSecondary)
                    .font(.subheadline)
            }
        }
        .onAppear { text = Self.format(value) }
        .onChange(of: value) { _, newValue in
            if !isFocused { text = Self.format(newValue) }
        }
        .onChange(of: isFocused) { _, focused in
            if !focused { text = Self.format(value) }
            onFocusChange?(focused)
        }
    }

    private static func format(_ value: Double) -> String {
        guard value != 0 else { return "" }
        return value.formatted(.number.grouping(.never).precision(.fractionLength(0...2)))
    }
}

/// Before/after comparison with a draggable divider. Before is on the left.
struct BeforeAfterSlider: View {
    let before: UIImage
    let after: UIImage
    @Binding var position: Double

    var body: some View {
        GeometryReader { geo in
            let x = geo.size.width * position
            ZStack(alignment: .topLeading) {
                Image(uiImage: after)
                    .resizable()
                    .frame(width: geo.size.width, height: geo.size.height)
                Image(uiImage: before)
                    .resizable()
                    .frame(width: geo.size.width, height: geo.size.height)
                    .mask(alignment: .leading) {
                        Rectangle().frame(width: max(0, x))
                    }
                Rectangle()
                    .fill(.white)
                    .frame(width: 3, height: geo.size.height)
                    .shadow(radius: 2)
                    .offset(x: x - 1.5)
                Circle()
                    .fill(.white)
                    .frame(width: 34, height: 34)
                    .shadow(radius: 3)
                    .overlay {
                        Image(systemName: "arrow.left.and.right")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(.black)
                    }
                    .offset(x: x - 17, y: geo.size.height / 2 - 17)
                HStack {
                    tag("Before")
                    Spacer()
                    tag("After")
                }
                .padding(8)
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { drag in
                        position = min(max(drag.location.x / max(geo.size.width, 1), 0), 1)
                    }
            )
            .accessibilityElement()
            .accessibilityLabel("Before and after comparison")
            .accessibilityValue("\(Int(position * 100)) percent before")
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: position = min(1, position + 0.1)
                case .decrement: position = max(0, position - 0.1)
                @unknown default: break
                }
            }
        }
    }

    private func tag(_ text: String) -> some View {
        Text(text)
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(.ultraThinMaterial, in: Capsule())
    }
}

/// Wraps UIImagePickerController for live camera capture.
struct CameraPicker: UIViewControllerRepresentable {
    let onImage: (UIImage) -> Void
    @Environment(\.dismiss) private var dismiss

    static var isAvailable: Bool { UIImagePickerController.isSourceTypeAvailable(.camera) }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        private let parent: CameraPicker
        init(_ parent: CameraPicker) { self.parent = parent }

        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let image = info[.originalImage] as? UIImage {
                parent.onImage(image)
            }
            parent.dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.dismiss()
        }
    }
}

/// Horizontal row of swatches for one palette.
struct PaletteSwatchRow: View {
    let palette: ColorPalette
    let selectedHex: String?
    var horizontalPadding: CGFloat = 16
    let onSelect: (PaletteColor) -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(palette.colors) { color in
                    let isSelected = color.hex.caseInsensitiveCompare(selectedHex ?? "") == .orderedSame
                    Button {
                        onSelect(color)
                    } label: {
                        VStack(spacing: 2) {
                            SwatchDot(hex: color.hex, isSelected: isSelected, size: 48)
                            Text(color.name)
                                .font(.caption2.weight(isSelected ? .semibold : .regular))
                                .foregroundStyle(isSelected ? Color.primary : Theme.textSecondary)
                                .lineLimit(1)
                                .frame(width: 66)
                        }
                    }
                    .buttonStyle(PressableCardStyle())
                    .accessibilityLabel(color.name)
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
            .padding(.horizontal, horizontalPadding - 5)
            .padding(.vertical, 2)
        }
        .scrollClipDisabled()
    }
}

/// Labeled value row used in summaries.
struct ValueRow: View {
    let title: String
    let value: String
    var emphasized = false

    var body: some View {
        HStack {
            Text(title)
                .foregroundStyle(emphasized ? Color.primary : Theme.textSecondary)
            Spacer()
            Text(value)
                .fontWeight(emphasized ? .semibold : .regular)
                .monospacedDigit()
        }
        .accessibilityElement(children: .combine)
    }
}

extension View {
    /// Adds a "Done" button above the keyboard for decimal pads.
    func keyboardDoneButton() -> some View {
        toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") {
                    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                }
            }
        }
    }
}
