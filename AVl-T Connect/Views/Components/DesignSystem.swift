import SwiftUI
import UIKit

// MARK: - Theme

/// AVl-T Connect's visual language: a warm "primed canvas" background, white cards,
/// a terracotta accent and New York serif display type, so the paint colors stay the hero.
///
/// Dark mode uses the brand palette instead: navy surfaces (primary-bg #101820, secondary-bg
/// #1B2733), reds (primary-red #D92735 for fills, accent-red #FF4655 as the dark `AccentColor`),
/// gold #F5C542, green #27C46B, and text #FFFFFF / #A7B0BB.
enum Theme {
    static let canvas = Color(light: 0xF6F2EC, dark: 0x101820)
    static let card = Color(light: 0xFFFFFF, dark: 0x1B2733)
    /// Inset fields and chips inside cards. Dark: secondary-bg lifted 9% toward text-secondary.
    static let inset = Color(light: 0xF3EFE9, dark: 0x28333F)
    static let hairline = Color(light: 0x000000, lightAlpha: 0.07, dark: 0xFFFFFF, darkAlpha: 0.08)
    static let shadow = Color(light: 0x3B2A1A, lightAlpha: 0.08, dark: 0x000000, darkAlpha: 0)
    static let success = Color(light: 0x2E7A55, dark: 0x27C46B)
    static let warning = Color(light: 0xB25E00, dark: 0xF5C542)
    static let danger = Color(light: 0xC23B2E, dark: 0xFF4655)

    /// Secondary text and icons. Light mode keeps the system secondary label.
    /// Text drawn on a blur material should keep `.secondary`, which adds vibrancy.
    static let textSecondary = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(rgb: 0xA7B0BB, alpha: 1)
            : UIColor.secondaryLabel.resolvedColor(with: traits)
    })

    /// Solid accent behind white text: primary buttons and selected segments. Light mode uses
    /// the accent itself. Dark mode uses the deeper primary-red, because white on the brighter
    /// accent-red is hard to read (3.4:1, vs 4.9:1 on primary-red).
    static let accentFill = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(rgb: 0xD92735, alpha: 1)
            : (UIColor(named: "AccentColor") ?? .tintColor).resolvedColor(with: traits)
    })

    static let radius: CGFloat = 22
    static let innerRadius: CGFloat = 14

    /// Serif navigation titles everywhere, matching the in-content display type.
    static func configureAppearance() {
        let large = UIFontMetrics(forTextStyle: .largeTitle).scaledFont(for: .serif(size: 34, weight: .bold))
        let inline = UIFontMetrics(forTextStyle: .headline).scaledFont(for: .serif(size: 17, weight: .semibold))

        let standard = UINavigationBarAppearance()
        standard.configureWithDefaultBackground()
        standard.largeTitleTextAttributes = [.font: large]
        standard.titleTextAttributes = [.font: inline]

        let edge = UINavigationBarAppearance()
        edge.configureWithTransparentBackground()
        edge.largeTitleTextAttributes = [.font: large]
        edge.titleTextAttributes = [.font: inline]

        let bar = UINavigationBar.appearance()
        bar.standardAppearance = standard
        bar.compactAppearance = standard
        bar.scrollEdgeAppearance = edge
        bar.compactScrollEdgeAppearance = edge
    }
}

extension UIFont {
    static func serif(size: CGFloat, weight: UIFont.Weight) -> UIFont {
        let base = UIFont.systemFont(ofSize: size, weight: weight)
        guard let descriptor = base.fontDescriptor.withDesign(.serif) else { return base }
        return UIFont(descriptor: descriptor, size: size)
    }
}

extension Color {
    /// Light/dark adaptive color from hex literals.
    init(light: UInt32, lightAlpha: Double = 1, dark: UInt32, darkAlpha: Double = 1) {
        self.init(UIColor { traits in
            traits.userInterfaceStyle == .dark
                ? UIColor(rgb: dark, alpha: darkAlpha)
                : UIColor(rgb: light, alpha: lightAlpha)
        })
    }
}

private extension UIColor {
    convenience init(rgb: UInt32, alpha: Double) {
        self.init(
            red: CGFloat((rgb >> 16) & 0xFF) / 255,
            green: CGFloat((rgb >> 8) & 0xFF) / 255,
            blue: CGFloat(rgb & 0xFF) / 255,
            alpha: alpha
        )
    }
}

extension Font {
    /// Serif display type for titles and hero numbers. Scales with Dynamic Type.
    static func display(_ style: Font.TextStyle = .largeTitle, weight: Font.Weight = .bold) -> Font {
        .system(style, design: .serif, weight: weight)
    }

    /// Rounded figures for measurements and quantities.
    static func figure(_ style: Font.TextStyle = .title2, weight: Font.Weight = .semibold) -> Font {
        .system(style, design: .rounded, weight: weight)
    }
}

// MARK: - Adaptive layout

/// Lays children out side by side, and stacks them vertically at accessibility text sizes
/// so measurement tiles and rows never get squeezed or truncated.
struct AdaptiveStack<Content: View>: View {
    var spacing: CGFloat = 8
    var alignment: VerticalAlignment = .center
    @ViewBuilder var content: Content
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: spacing) { content }
        } else {
            HStack(alignment: alignment, spacing: spacing) { content }
        }
    }
}

// MARK: - Cards

struct CardModifier: ViewModifier {
    var padding: CGFloat = 18

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: Theme.radius, style: .continuous)
                    .strokeBorder(Theme.hairline)
            }
            .shadow(color: Theme.shadow, radius: 14, x: 0, y: 6)
    }
}

extension View {
    func card(padding: CGFloat = 18) -> some View {
        modifier(CardModifier(padding: padding))
    }

    /// Card whose content (e.g. a photo) is clipped to the rounded corners.
    func clippedCard() -> some View {
        background(Theme.card)
            .clipShape(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: Theme.radius, style: .continuous)
                    .strokeBorder(Theme.hairline)
            }
            .shadow(color: Theme.shadow, radius: 14, x: 0, y: 6)
    }

    /// Clear list row used to place cards inside a `List` (keeps swipe actions).
    func cardRow(top: CGFloat = 6, bottom: CGFloat = 6) -> some View {
        listRowInsets(EdgeInsets(top: top, leading: 16, bottom: bottom, trailing: 16))
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
    }

    /// Small uppercase label used above values and fields.
    func eyebrow() -> some View {
        font(.caption.weight(.semibold))
            .foregroundStyle(Theme.textSecondary)
            .textCase(.uppercase)
            .tracking(0.6)
    }

    /// Backing for a bar pinned to the bottom edge: scrolling content fades out beneath it
    /// instead of peeking through below it, down past the home indicator.
    func bottomBarBackground() -> some View {
        background {
            LinearGradient(colors: [Theme.canvas.opacity(0), Theme.canvas], startPoint: .top, endPoint: .center)
                .padding(.top, -12)
                .ignoresSafeArea()
                .allowsHitTesting(false)
        }
    }
}

// MARK: - Buttons

/// Filled accent capsule for the single most important action on a screen.
struct PrimaryButtonStyle: ButtonStyle {
    var fullWidth = true
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            // Disabled reads as clearly inactive in both light and dark mode.
            .foregroundStyle(isEnabled ? Color.white : Color.primary.opacity(0.3))
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .padding(.horizontal, 22)
            .padding(.vertical, 16)
            .frame(maxWidth: fullWidth ? .infinity : nil)
            .background(Capsule().fill(isEnabled ? Theme.accentFill : Color.primary.opacity(0.07)))
            .shadow(color: Theme.accentFill.opacity(isEnabled ? 0.3 : 0), radius: 10, x: 0, y: 5)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .opacity(configuration.isPressed ? 0.9 : 1)
            .animation(.snappy(duration: 0.18), value: configuration.isPressed)
    }
}

/// Tinted capsule for secondary actions.
struct SecondaryButtonStyle: ButtonStyle {
    var fullWidth = false
    var compact = false
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(compact ? .subheadline.weight(.semibold) : .headline)
            .foregroundStyle(Color.accentColor)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .padding(.horizontal, compact ? 14 : 18)
            .padding(.vertical, compact ? 9 : 13)
            .frame(maxWidth: fullWidth ? .infinity : nil)
            .background(Capsule().fill(Color.accentColor.opacity(configuration.isPressed ? 0.2 : 0.12)))
            .opacity(isEnabled ? 1 : 0.4)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.snappy(duration: 0.18), value: configuration.isPressed)
    }
}

/// Neutral capsule for low-emphasis actions.
struct QuietButtonStyle: ButtonStyle {
    var fullWidth = false
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.primary)
            .lineLimit(1)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .frame(maxWidth: fullWidth ? .infinity : nil)
            .background(Capsule().fill(Theme.inset))
            .opacity(isEnabled ? (configuration.isPressed ? 0.7 : 1) : 0.4)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.snappy(duration: 0.18), value: configuration.isPressed)
    }
}

/// Clearly labeled destructive action, for the bottom of a screen.
struct DestructiveButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(Theme.danger)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(Capsule().fill(Theme.danger.opacity(configuration.isPressed ? 0.2 : 0.1)))
            .overlay(Capsule().strokeBorder(Theme.danger.opacity(0.35)))
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.snappy(duration: 0.18), value: configuration.isPressed)
    }
}

/// Subtle press feedback for whole cards.
struct PressableCardStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(.primary)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.snappy(duration: 0.2), value: configuration.isPressed)
    }
}

// MARK: - Chips

/// Selectable chip with an optional icon and second line.
struct ChoiceChip: View {
    let title: String
    var subtitle: String?
    var systemImage: String?
    let isSelected: Bool
    var fillsWidth = false
    /// Localizable title; when set it replaces `title`.
    var label: LocalizedStringKey?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(.subheadline.weight(.semibold))
                        .frame(width: 20)
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text(label ?? LocalizedStringKey(title))
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    if let subtitle {
                        Text(subtitle)
                            .font(.caption)
                            .foregroundStyle(isSelected ? Color.accentColor.opacity(0.85) : Theme.textSecondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                }
                if fillsWidth { Spacer(minLength: 0) }
            }
            .foregroundStyle(isSelected ? Color.accentColor : .primary)
            .padding(.horizontal, 12)
            .padding(.vertical, subtitle == nil ? 10 : 9)
            .frame(maxWidth: fillsWidth ? .infinity : nil, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(isSelected ? Color.accentColor.opacity(0.12) : Theme.inset)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(isSelected ? Color.accentColor : .clear, lineWidth: 1.5)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableCardStyle())
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .sensoryFeedback(.selection, trigger: isSelected)
    }
}

/// Small status capsule, e.g. "Optional" or "Saves ₹650".
struct Tag: View {
    let text: String
    var systemImage: String?
    var tint: Color = Theme.textSecondary

    var body: some View {
        HStack(spacing: 4) {
            if let systemImage { Image(systemName: systemImage) }
            Text(text)
        }
        .font(.caption.weight(.semibold))
        .foregroundStyle(tint)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(Capsule().fill(tint.opacity(0.12)))
    }
}

// MARK: - Step header

/// Numbered step heading for the guided room flow. Turns into a check when done.
struct StepHeader: View {
    let number: Int
    let title: LocalizedStringKey
    var subtitle: LocalizedStringKey?
    var isComplete = false
    var isOptional = false

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            ZStack {
                Circle()
                    .fill(isComplete ? Theme.success : Color.accentColor.opacity(0.13))
                if isComplete {
                    Image(systemName: "checkmark")
                        .font(.system(size: 13, weight: .heavy))
                        .foregroundStyle(.white)
                        .transition(.scale.combined(with: .opacity))
                } else {
                    Text("\(number)")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(Color.accentColor)
                }
            }
            .frame(width: 28, height: 28)
            .animation(.spring(response: 0.35, dampingFraction: 0.6), value: isComplete)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.display(.title3, weight: .semibold))
                if let subtitle {
                    Text(subtitle)
                        .font(.subheadline)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 8)
            if isOptional {
                Tag(text: "Optional")
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
        .accessibilityValue(isComplete ? "Done" : "")
    }
}

// MARK: - Inputs

/// Large measurement tile: label on top, big rounded number, unit suffix.
struct MeasureField: View {
    let label: String
    @Binding var value: Double
    var unit: String?
    var prefix: String?
    var placeholder = "0"
    let accessibilityName: String

    @State private var isFocused = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .eyebrow()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                if let prefix {
                    Text(prefix)
                        .font(.figure(.title3))
                        .foregroundStyle(Theme.textSecondary)
                }
                DecimalField(
                    title: placeholder,
                    value: $value,
                    accessibilityName: accessibilityName,
                    alignment: .leading,
                    font: .figure(.title2),
                    inlineSuffix: unit,
                    onFocusChange: { isFocused = $0 }
                )
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.inset, in: RoundedRectangle(cornerRadius: Theme.innerRadius, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: Theme.innerRadius, style: .continuous)
                .strokeBorder(isFocused ? Color.accentColor : .clear, lineWidth: 1.5)
        }
        .animation(.easeOut(duration: 0.15), value: isFocused)
    }
}

/// − count + control with haptics and VoiceOver adjustable support.
struct CounterControl: View {
    let count: Int
    let itemName: String
    var range: ClosedRange<Int> = 0...50
    let onIncrement: () -> Void
    let onDecrement: () -> Void

    /// 44pt minimum touch targets, growing with Dynamic Type.
    @ScaledMetric(relativeTo: .body) private var buttonSize: CGFloat = 44

    var body: some View {
        HStack(spacing: 0) {
            button("minus", label: "Remove \(itemName)", enabled: count > range.lowerBound, action: onDecrement)
            Text("\(count)")
                .font(.figure(.headline, weight: .bold))
                .monospacedDigit()
                .contentTransition(.numericText(value: Double(count)))
                .frame(minWidth: 30)
                .animation(.snappy, value: count)
                .accessibilityHidden(true)
            button("plus", label: "Add \(itemName)", enabled: count < range.upperBound, action: onIncrement)
        }
        .padding(3)
        .background(Capsule().fill(Theme.inset))
        .sensoryFeedback(.increase, trigger: count)
    }

    private func button(_ symbol: String, label: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.subheadline.weight(.bold))
                .frame(width: buttonSize, height: buttonSize)
                .background(Circle().fill(Theme.card))
                .foregroundStyle(enabled ? Color.accentColor : Theme.textSecondary.opacity(0.5))
        }
        .buttonStyle(PressableCardStyle())
        .disabled(!enabled)
        .accessibilityLabel(label)
    }
}

/// Toggle row with a title and explanation, used for options inside cards.
struct OptionToggle: View {
    let title: String
    var subtitle: String?
    var systemImage: String?
    @Binding var isOn: Bool

    var body: some View {
        Toggle(isOn: $isOn) {
            HStack(spacing: 12) {
                if let systemImage {
                    IconTile(systemImage: systemImage)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.body.weight(.medium))
                    if let subtitle {
                        Text(subtitle)
                            .font(.caption)
                            .foregroundStyle(Theme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
        .tint(Color.accentColor)
        .sensoryFeedback(.selection, trigger: isOn)
    }
}

/// Rounded square holding an SF Symbol.
struct IconTile: View {
    let systemImage: String
    var size: CGFloat = 40
    var tint: Color = .primary

    var body: some View {
        Image(systemName: systemImage)
            .font(.system(size: size * 0.42, weight: .semibold))
            .foregroundStyle(tint)
            .frame(width: size, height: size)
            .background(Theme.inset, in: RoundedRectangle(cornerRadius: size * 0.3, style: .continuous))
            .accessibilityHidden(true)
    }
}

// MARK: - Paint visuals

/// A paint-store chip: color block with a name label, like a fan deck card.
struct PaintChip: View {
    let color: PaletteColor
    let isSelected: Bool

    var body: some View {
        VStack(spacing: 0) {
            Rectangle()
                .fill(Color(hex: color.hex))
                .frame(height: 74)
                .overlay(alignment: .topTrailing) {
                    if isSelected {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.title3)
                            .symbolRenderingMode(.palette)
                            .foregroundStyle(.white, Color.accentColor)
                            .padding(6)
                            .transition(.scale.combined(with: .opacity))
                    }
                }
            VStack(alignment: .leading, spacing: 1) {
                Text(color.name)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Text(color.hex)
                    .font(.caption2.monospaced())
                    .foregroundStyle(Theme.textSecondary)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 7)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.card)
        }
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(isSelected ? Color.accentColor : Theme.hairline, lineWidth: isSelected ? 2.5 : 1)
        }
        .animation(.snappy, value: isSelected)
    }
}

/// Round swatch with a selection ring, for compact color rows.
struct SwatchDot: View {
    let hex: String
    let isSelected: Bool
    var size: CGFloat = 44

    var body: some View {
        Circle()
            .fill(Color(hex: hex))
            .frame(width: size, height: size)
            .overlay(Circle().strokeBorder(Color.primary.opacity(0.12)))
            .overlay {
                if isSelected {
                    Circle()
                        .strokeBorder(Color.accentColor, lineWidth: 2.5)
                        .padding(-5)
                    Image(systemName: "checkmark")
                        .font(.system(size: size * 0.32, weight: .bold))
                        .foregroundStyle(ColorMath.prefersDarkText(hex: hex) ? .black : .white)
                }
            }
            .padding(5)
            .animation(.snappy, value: isSelected)
    }
}

/// Horizontal band of colors, e.g. the rooms of a project.
struct ColorStrip: View {
    let hexes: [String]

    var body: some View {
        if hexes.isEmpty {
            ZStack {
                LinearGradient(
                    colors: [Theme.inset, Theme.inset.opacity(0.6)],
                    startPoint: .leading, endPoint: .trailing
                )
                Label("No colors picked yet", systemImage: "paintbrush")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(Theme.textSecondary)
            }
            // Decorative: cards announce their name first to VoiceOver.
            .accessibilityHidden(true)
        } else {
            HStack(spacing: 0) {
                ForEach(Array(hexes.enumerated()), id: \.offset) { _, hex in
                    Rectangle().fill(Color(hex: hex))
                }
            }
            // Keeps whites and creams reading as a swatch against the card.
            .overlay(alignment: .bottom) {
                Rectangle().fill(Theme.hairline).frame(height: 1)
            }
            .accessibilityHidden(true)
        }
    }
}

/// Signature illustration: a paint fan deck that opens on appear.
struct FanDeck: View {
    let hexes: [String]
    var chipSize = CGSize(width: 62, height: 170)
    var spread: Double = 78

    @State private var isOpen = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack(alignment: .bottom) {
            ForEach(Array(hexes.enumerated()), id: \.offset) { index, hex in
                chip(hex)
                    .rotationEffect(.degrees(isOpen ? angle(for: index) : 0), anchor: UnitPoint(x: 0.5, y: 0.9))
            }
        }
        .frame(width: chipSize.height * 1.9, height: chipSize.height * 1.15, alignment: .bottom)
        .onAppear {
            if reduceMotion {
                isOpen = true
            } else {
                withAnimation(.spring(response: 0.9, dampingFraction: 0.72).delay(0.15)) { isOpen = true }
            }
        }
        .accessibilityHidden(true)
    }

    private func angle(for index: Int) -> Double {
        guard hexes.count > 1 else { return 0 }
        return -spread / 2 + spread * Double(index) / Double(hexes.count - 1)
    }

    private func chip(_ hex: String) -> some View {
        VStack(spacing: 0) {
            Rectangle().fill(Color(hex: hex))
            Rectangle()
                .fill(Theme.card)
                .frame(height: chipSize.height * 0.2)
                .overlay {
                    Circle()
                        .fill(Theme.inset)
                        .frame(width: 9, height: 9)
                }
        }
        .frame(width: chipSize.width, height: chipSize.height)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Theme.hairline)
        }
        .shadow(color: Theme.shadow, radius: 6, x: 0, y: 3)
    }
}

// MARK: - Stats

/// Label above a value, for hero cards.
struct StatView: View {
    let title: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).eyebrow()
            Text(value)
                .font(.figure(.headline))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .contentTransition(.numericText())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Display helpers (presentation only)

extension FinishType {
    var tagline: String {
        switch self {
        case .matte: return "Hides flaws"
        case .eggshell: return "Soft glow"
        case .satin: return "Wipes clean"
        case .semiGloss: return "Kitchens, trim"
        }
    }
}

extension SurfaceCondition {
    var shortName: String {
        switch self {
        case .sameColorRefresh: return "Same color"
        case .colorChange: return "New color"
        case .darkToLight: return "Dark to light"
        case .freshPlaster: return "Bare plaster"
        }
    }

    var symbol: String {
        switch self {
        case .sameColorRefresh: return "arrow.triangle.2.circlepath"
        case .colorChange: return "paintpalette"
        case .darkToLight: return "circle.lefthalf.filled"
        case .freshPlaster: return "square.dashed"
        }
    }
}

extension OpeningType {
    var symbol: String {
        switch self {
        case .door: return "door.left.hand.closed"
        case .window: return "window.horizontal"
        case .custom: return "rectangle.dashed"
        }
    }
}

enum RoomIcon {
    static func symbol(for name: String) -> String {
        let n = name.lowercased()
        if n.contains("living") || n.contains("lounge") || n.contains("family") { return "sofa.fill" }
        if n.contains("kid") || n.contains("nursery") { return "teddybear.fill" }
        if n.contains("bed") { return "bed.double.fill" }
        if n.contains("kitchen") { return "refrigerator.fill" }
        if n.contains("dining") { return "fork.knife" }
        if n.contains("study") || n.contains("office") { return "books.vertical.fill" }
        if n.contains("bath") || n.contains("toilet") || n.contains("washroom") { return "shower.fill" }
        if n.contains("hall") || n.contains("corridor") || n.contains("entry") { return "door.left.hand.open" }
        if n.contains("balcony") || n.contains("terrace") || n.contains("patio") { return "sun.max.fill" }
        if n.contains("garage") { return "car.fill" }
        return "square.split.bottomrightquarter.fill"
    }
}
