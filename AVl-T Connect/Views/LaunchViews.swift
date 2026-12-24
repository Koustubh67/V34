import SwiftUI

// MARK: - Splash

/// Shown at launch for at least 3.5 seconds (`LaunchGateModel`): the app icon above the
/// app name, with paint dots pulsing while launch work finishes.
///
/// It continues the iOS launch screen (Info.plist `UILaunchScreen`: LaunchBackground + LaunchLogo),
/// so the logo is the same image at the same spot, the exact center of the screen, and the splash
/// is always dark like the launch screen, whatever the Appearance setting.
struct SplashView: View {
    @State private var showTitle = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            ZStack(alignment: Alignment(horizontal: .center, vertical: .logoCenter)) {
                Theme.canvas
                VStack(spacing: 18) {
                    // The app icon, pre-rounded to a 132pt continuous square (Assets: LaunchLogo).
                    Image("LaunchLogo")
                        .alignmentGuide(.logoCenter) { $0[VerticalAlignment.center] }
                        .accessibilityHidden(true)
                    VStack(spacing: 6) {
                        Text("AVl-T Connect")
                            .font(.display(.largeTitle))
                        Text("See it. Measure it. Buy it right.")
                            .font(.subheadline)
                            .foregroundStyle(Theme.textSecondary)
                    }
                    .multilineTextAlignment(.center)
                    .opacity(showTitle ? 1 : 0)
                    .offset(y: showTitle ? 0 : 10)
                }
                .padding(.horizontal, 24)
            }
            // The launch screen centers its image on the whole screen, not the safe area.
            .ignoresSafeArea()
        }
        .overlay(alignment: .bottom) {
            PaintDots()
                .padding(.bottom, 48)
                .opacity(showTitle ? 1 : 0)
        }
        .onAppear {
            if reduceMotion {
                showTitle = true
            } else {
                withAnimation(.easeOut(duration: 0.6).delay(0.5)) { showTitle = true }
            }
        }
        .environment(\.colorScheme, .dark)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("AVl-T Connect")
        .accessibilityValue("Loading")
        .accessibilityIdentifier("launch.splash")
    }
}

private extension VerticalAlignment {
    /// The splash logo's center, lined up with the center of the screen.
    enum LogoCenter: AlignmentID {
        static func defaultValue(in context: ViewDimensions) -> CGFloat { context[VerticalAlignment.center] }
    }

    static let logoCenter = VerticalAlignment(LogoCenter.self)
}

/// Three paint dots that swell in turn: the splash is busy, not stuck.
private struct PaintDots: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let hexes = ["#C2693E", "#A3B18A", "#7FA3BE"]

    var body: some View {
        TimelineView(.animation(paused: reduceMotion)) { context in
            let time = context.date.timeIntervalSinceReferenceDate
            HStack(spacing: 10) {
                ForEach(hexes.indices, id: \.self) { index in
                    let wave = reduceMotion ? 1 : (sin(time * 4.2 - Double(index) * 0.9) + 1) / 2
                    Circle()
                        .fill(Color(hex: hexes[index]))
                        .frame(width: 9, height: 9)
                        .scaleEffect(0.7 + 0.45 * wave)
                        .opacity(0.4 + 0.6 * wave)
                }
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Onboarding

/// Three first-run screens: see color on your wall, know what to buy, make it yours.
struct OnboardingView: View {
    let store: ProjectStore
    let onFinish: () -> Void

    @State private var page = LaunchFlow.debugStartPage
    @State private var currency = AppPreferences.currencySymbol
    @State private var unit = AppPreferences.unitSystem
    @State private var name = ""
    /// Wall color shown on page 1; the background glow follows it.
    @State private var wallIndex = 0

    private let lastPage = 2
    private static let wallColors: [PaletteColor] = [
        PaletteColor(name: "Sage Green", hex: "#A3B18A"),
        PaletteColor(name: "Coastal Blue", hex: "#7FA3BE"),
        PaletteColor(name: "Terracotta", hex: "#C2693E"),
        PaletteColor(name: "Dusty Rose", hex: "#D3A1A0"),
        PaletteColor(name: "Butter Cream", hex: "#F6E7B8"),
    ]

    private var glow: Color {
        page == 0 ? Color(hex: Self.wallColors[wallIndex].hex) : Color.accentColor
    }

    var body: some View {
        ZStack {
            background
            VStack(spacing: 0) {
                topBar
                TabView(selection: $page) {
                    wallPage.tag(0)
                    cansPage.tag(1)
                    setupPage.tag(2)
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                bottomBar
            }
            .frame(maxWidth: 560)
        }
        .frame(maxWidth: .infinity)
        .sensoryFeedback(.selection, trigger: page)
    }

    // MARK: Chrome

    private var background: some View {
        ZStack {
            Theme.canvas
            Circle()
                .fill(glow.opacity(0.32))
                .frame(width: 380, height: 380)
                .blur(radius: 70)
                .offset(x: -130, y: -260)
            Circle()
                .fill(Color.accentColor.opacity(0.16))
                .frame(width: 320, height: 320)
                .blur(radius: 70)
                .offset(x: 150, y: 330)
        }
        .animation(.easeInOut(duration: 0.9), value: glow)
        .ignoresSafeArea()
    }

    private var topBar: some View {
        HStack(spacing: 14) {
            HStack(spacing: 6) {
                ForEach(0...lastPage, id: \.self) { index in
                    Capsule()
                        .fill(index <= page ? Color.accentColor : Color.primary.opacity(0.14))
                        .frame(height: 4)
                }
            }
            .animation(.snappy, value: page)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Step \(page + 1) of \(lastPage + 1)")

            Button("Skip") { finish() }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.textSecondary)
                .opacity(page < lastPage ? 1 : 0)
                .disabled(page == lastPage)
        }
        .padding(.horizontal, 24)
        .padding(.top, 12)
        .frame(height: 44)
    }

    private var bottomBar: some View {
        Button {
            if page < lastPage {
                withAnimation(.snappy) { page += 1 }
            } else {
                finish()
            }
        } label: {
            HStack(spacing: 8) {
                Text(page < lastPage ? "Continue" : "Get Started")
                Image(systemName: page < lastPage ? "arrow.right" : "checkmark")
                    .font(.subheadline.weight(.bold))
            }
        }
        .buttonStyle(PrimaryButtonStyle())
        .padding(.horizontal, 24)
        .padding(.bottom, 16)
        .padding(.top, 8)
    }

    private func finish() {
        store.updatePreferences(unit: unit, currencySymbol: currency)
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { AppPreferences.userName = trimmed }
        onFinish()
    }

    // MARK: Page 1: color on your wall

    private var wallPage: some View {
        let color = Self.wallColors[wallIndex]
        return OnboardingPage(
            eyebrow: "See it",
            title: "Try colors on your own wall",
            message: "Pick a shade, or photograph your room and watch the wall change. Shadows and furniture stay put.",
            isActive: page == 0
        ) {
            VStack(spacing: 16) {
                WallScene(hex: color.hex, room: .hall)
                    .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(Theme.hairline)
                    }
                    .shadow(color: .black.opacity(0.18), radius: 24, y: 12)
                    .overlay(alignment: .bottomLeading) {
                        HStack(spacing: 8) {
                            Circle().fill(Color(hex: color.hex)).frame(width: 14, height: 14)
                                .overlay(Circle().strokeBorder(Color.primary.opacity(0.2)))
                            Text(color.name).font(.footnote.weight(.semibold))
                            Text(color.hex).font(.caption.monospaced()).foregroundStyle(.secondary)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(.regularMaterial, in: Capsule())
                        .padding(14)
                    }

                HStack(spacing: 10) {
                    ForEach(Array(Self.wallColors.enumerated()), id: \.offset) { index, swatch in
                        Circle()
                            .fill(Color(hex: swatch.hex))
                            .frame(width: 30, height: 30)
                            .overlay(Circle().strokeBorder(Color.primary.opacity(0.12)))
                            .overlay {
                                if index == wallIndex {
                                    Circle().strokeBorder(Color.accentColor, lineWidth: 2.5).padding(-5)
                                }
                            }
                            .padding(5)
                    }
                }
                .accessibilityHidden(true)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("A living room wall changing color")
        }
        .task(id: page == 0) {
            guard page == 0 else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1.9))
                guard !Task.isCancelled else { return }
                withAnimation(.easeInOut(duration: 0.9)) { wallIndex = (wallIndex + 1) % Self.wallColors.count }
            }
        }
    }

    // MARK: Page 2: what to buy

    private var cansPage: some View {
        OnboardingPage(
            eyebrow: "Plan it",
            title: "Know exactly what to buy",
            message: "Enter the room size and count doors and windows. You get the right cans, coats and cost, with nothing wasted.",
            isActive: page == 1
        ) {
            ShoppingListPreview(isActive: page == 1)
        }
    }

    // MARK: Page 3: make it yours

    private var setupPage: some View {
        OnboardingPage(
            eyebrow: "Make it yours",
            title: "Set up in ten seconds",
            message: "We chose these for your region. Change them any time in Settings.",
            isActive: page == 2,
            heroFirst: false
        ) {
            VStack(alignment: .leading, spacing: 22) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("What should we call you?").eyebrow()
                    TextField("Your name (optional)", text: $name)
                        .textInputAutocapitalization(.words)
                        .submitLabel(.done)
                        .padding(14)
                        .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.innerRadius, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: Theme.innerRadius, style: .continuous).strokeBorder(Theme.hairline)
                        }
                }

                VStack(alignment: .leading, spacing: 10) {
                    Text("Currency").eyebrow()
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            ForEach(CurrencyCatalog.supportedSymbols, id: \.self) { symbol in
                                CurrencyChip(symbol: symbol, isSelected: currency == symbol) {
                                    withAnimation(.snappy) { currency = symbol }
                                }
                            }
                        }
                        .padding(.horizontal, 24)
                    }
                    .padding(.horizontal, -24)
                }

                VStack(alignment: .leading, spacing: 10) {
                    Text("Measurements").eyebrow()
                    HStack(spacing: 12) {
                        UnitCard(
                            title: "Feet", detail: "sq ft · gallons", systemImage: "ruler",
                            isSelected: unit == .feet
                        ) { withAnimation(.snappy) { unit = .feet } }
                        UnitCard(
                            title: "Meters", detail: "m² · liters", systemImage: "ruler.fill",
                            isSelected: unit == .meters
                        ) { withAnimation(.snappy) { unit = .meters } }
                    }
                }
            }
        }
    }
}

// MARK: - Pieces

/// Eyebrow, serif headline and message above a hero. Content eases in when the page becomes active.
private struct OnboardingPage<Hero: View>: View {
    let eyebrow: LocalizedStringKey
    let title: LocalizedStringKey
    let message: LocalizedStringKey
    let isActive: Bool
    /// Artwork pages show the hero first; form pages read title first.
    var heroFirst = true
    @ViewBuilder var hero: Hero

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                if heroFirst { heroView; copy } else { copy; heroView }
            }
            .padding(.horizontal, 24)
            .padding(.top, 14)
            .padding(.bottom, 24)
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.interactively)
    }

    private var heroView: some View {
        hero
            .frame(maxWidth: .infinity)
            .modifier(Reveal(isActive: isActive, delay: heroFirst ? 0 : 0.12, reduceMotion: reduceMotion))
    }

    private var copy: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(eyebrow)
                .eyebrow()
                .foregroundStyle(Color.accentColor)
            Text(title)
                .font(.display(.largeTitle, weight: .bold))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Text(message)
                .font(.body)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .modifier(Reveal(isActive: isActive, delay: heroFirst ? 0.12 : 0, reduceMotion: reduceMotion))
    }
}

/// Fade and rise, used to stagger content in.
private struct Reveal: ViewModifier {
    let isActive: Bool
    let delay: Double
    let reduceMotion: Bool

    func body(content: Content) -> some View {
        content
            .opacity(isActive || reduceMotion ? 1 : 0)
            .offset(y: isActive || reduceMotion ? 0 : 18)
            .animation(.spring(response: 0.6, dampingFraction: 0.85).delay(isActive ? delay : 0), value: isActive)
    }
}

/// A paint can drawn from shapes. `height` is relative so sizes read correctly side by side.
private struct PaintCan: View {
    let label: String
    let height: CGFloat
    var tint: Color = Theme.accentFill

    var body: some View {
        let width = height * 0.78
        VStack(spacing: 0) {
            Capsule().fill(Color(hex: "#B9BEC6")).frame(width: width * 0.9, height: height * 0.07)
            ZStack {
                RoundedRectangle(cornerRadius: width * 0.1, style: .continuous)
                    .fill(LinearGradient(colors: [Color(hex: "#E9ECEF"), Color(hex: "#C9CED6")], startPoint: .leading, endPoint: .trailing))
                VStack(spacing: 0) {
                    Rectangle().fill(tint).frame(height: height * 0.34)
                    Spacer(minLength: 0)
                }
                .padding(.top, height * 0.16)
                Text(label)
                    .font(.system(size: height * 0.17, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .offset(y: -height * 0.09)
            }
            .frame(width: width, height: height * 0.93)
            .clipShape(RoundedRectangle(cornerRadius: width * 0.1, style: .continuous))
        }
        .shadow(color: .black.opacity(0.18), radius: 8, y: 5)
    }
}

/// Cans drop in, then the total counts up: a taste of the shopping list.
private struct ShoppingListPreview: View {
    let isActive: Bool
    @State private var landed = false
    @State private var total: Double = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// 4 L + 3 × 1 L.
    private let totalLiters: Double = 7

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .bottom, spacing: 12) {
                can("4 L", height: 118, index: 0)
                can("1 L", height: 70, index: 1)
                can("1 L", height: 70, index: 2)
                can("1 L", height: 70, index: 3)
                Spacer(minLength: 0)
            }
            .frame(height: 124, alignment: .bottom)

            VStack(alignment: .leading, spacing: 4) {
                Text("You'll need").eyebrow()
                Text("1 × 4 L + 3 × 1 L")
                    .font(.figure(.title2, weight: .bold))
            }

            HStack(spacing: 8) {
                Tag(text: "2 coats", systemImage: "paintbrush.fill", tint: .accentColor)
                Tag(text: "Primer", systemImage: "drop.fill", tint: Theme.success)
            }

            Divider()

            HStack(alignment: .firstTextBaseline) {
                Text("Total paint").font(.subheadline).foregroundStyle(Theme.textSecondary)
                Spacer()
                Text("\(Int(total.rounded())) L")
                    .font(.figure(.title, weight: .bold))
                    .monospacedDigit()
                    .contentTransition(.numericText(value: total))
            }
        }
        .card(padding: 20)
        .shadow(color: .black.opacity(0.10), radius: 22, y: 10)
        .rotationEffect(.degrees(-2))
        .padding(.horizontal, 4)
        .onChange(of: isActive, initial: true) { _, active in
            if active { play() } else { landed = false; total = 0 }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Example shopping list: 1 four liter can and 3 one liter cans, 2 coats and primer, 7 liters of paint in total")
    }

    private func can(_ label: String, height: CGFloat, index: Int) -> some View {
        PaintCan(label: label, height: height, tint: index == 0 ? Theme.accentFill : Color(hex: "#2F4A3A"))
            .offset(y: landed || reduceMotion ? 0 : -160)
            .opacity(landed || reduceMotion ? 1 : 0)
            .animation(.spring(response: 0.55, dampingFraction: 0.62).delay(0.15 + Double(index) * 0.1), value: landed)
    }

    private func play() {
        landed = true
        if reduceMotion { total = totalLiters; return }
        withAnimation(.easeOut(duration: 1.1).delay(0.7)) { total = totalLiters }
    }
}

private struct CurrencyChip: View {
    let symbol: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Text(symbol)
                    .font(.figure(.title2, weight: .bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Text(CurrencyCatalog.name(for: symbol))
                    .font(.caption2)
                    .lineLimit(1)
                    .foregroundStyle(isSelected ? Color.accentColor : Theme.textSecondary)
            }
            .foregroundStyle(isSelected ? Color.accentColor : .primary)
            .frame(width: 96, height: 72)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(isSelected ? Color.accentColor.opacity(0.12) : Theme.card)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(isSelected ? Color.accentColor : Theme.hairline, lineWidth: isSelected ? 2 : 1)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableCardStyle())
        .accessibilityLabel(CurrencyCatalog.name(for: symbol))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .sensoryFeedback(.selection, trigger: isSelected)
    }
}

private struct UnitCard: View {
    let title: LocalizedStringKey
    let detail: LocalizedStringKey
    let systemImage: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 10) {
                Image(systemName: systemImage)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(isSelected ? Color.accentColor : Theme.textSecondary)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.headline)
                    Text(detail).font(.caption).foregroundStyle(Theme.textSecondary)
                }
            }
            .foregroundStyle(.primary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(isSelected ? Color.accentColor.opacity(0.12) : Theme.card)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(isSelected ? Color.accentColor : Theme.hairline, lineWidth: isSelected ? 2 : 1)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableCardStyle())
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .sensoryFeedback(.selection, trigger: isSelected)
    }
}
