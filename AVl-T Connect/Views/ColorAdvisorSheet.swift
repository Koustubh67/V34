import SwiftUI

extension WallLight {
    var title: LocalizedStringKey {
        switch self {
        case .bright: return "Bright"
        case .average: return "Average"
        case .dim: return "Dim"
        }
    }
    var symbol: String {
        switch self {
        case .bright: return "sun.max.fill"
        case .average: return "cloud.sun.fill"
        case .dim: return "moon.fill"
        }
    }
}

extension WallMood {
    var title: LocalizedStringKey {
        switch self {
        case .calm: return "Calm"
        case .cozy: return "Cozy"
        case .fresh: return "Fresh"
        case .bold: return "Bold"
        case .elegant: return "Elegant"
        case .playful: return "Playful"
        }
    }
}

/// Ask for color ideas: pick the room, the light and the mood, and get four suggestions on painted walls.
/// Tap a card to preview it on the big wall at the top. The results stay when the sheet closes.
struct ColorAdvisorSheet: View {
    @Bindable var viewModel: ColorAdvisorViewModel
    let isSaved: (String) -> Bool
    let onUse: (PaletteColor, RoomKind) -> Void
    let onSave: (PaletteColor) -> Void

    @Environment(\.dismiss) private var dismiss
    @AppStorage(AppPreferences.advisorConsentKey) private var consent = 0
    @State private var showingConsent = false
    @State private var savedHexes: Set<String> = []

    private let columns = [GridItem(.adaptive(minimum: 104), spacing: 8)]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    if let result = viewModel.results, viewModel.phase != .loading {
                        results(result)
                    } else {
                        intro
                        form
                    }
                }
                .padding(20)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Theme.canvas.ignoresSafeArea())
            .safeAreaInset(edge: .top, spacing: 0) {
                if viewModel.results != nil, let selected = viewModel.selected {
                    selectedPreview(selected)
                }
            }
            .navigationTitle("Color Ideas")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .animation(.snappy, value: viewModel.phase)
            .sensoryFeedback(.selection, trigger: viewModel.selected)
            .alert("Use online color ideas?", isPresented: $showingConsent) {
                Button("Allow") {
                    consent = 1
                    Task { await viewModel.ask(online: true) }
                }
                Button("Built-in ideas only") {
                    consent = 2
                    Task { await viewModel.ask(online: false) }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("To suggest colors, your answers (room, daylight, mood and any note you type) are sent to an AI service through AVl-T Connect's secure server. Photos, your name and your projects are never sent. You can change this in Settings.")
            }
            #if DEBUG
            .task {
                // `-advisorAsk` submits the form on open, for screenshots.
                if ProcessInfo.processInfo.arguments.contains("-advisorAsk"), viewModel.results == nil {
                    viewModel.toggle(.calm); viewModel.toggle(.cozy); viewModel.light = .dim; viewModel.room = .bedroom
                    await viewModel.ask(online: false)
                }
            }
            #endif
        }
        .presentationCornerRadius(28)
    }

    private var intro: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Not sure which color?")
                .font(.display(.title2))
            Text("Tell us about your room and we'll suggest colors that suit it. Only your answers are used, never your photos.")
                .font(.subheadline)
                .foregroundStyle(Theme.textSecondary)
        }
    }

    // MARK: Form

    private var form: some View {
        VStack(alignment: .leading, spacing: 22) {
            group("Which room?") {
                LazyVGrid(columns: columns, spacing: 8) {
                    ForEach(RoomKind.allCases) { kind in
                        ChoiceChip(title: "", systemImage: kind.symbol, isSelected: viewModel.room == kind,
                                   fillsWidth: true, label: kind.title) { viewModel.room = kind }
                    }
                }
            }

            group("How much daylight does it get?") {
                HStack(spacing: 8) {
                    ForEach(WallLight.allCases) { light in
                        ChoiceChip(title: "", systemImage: light.symbol, isSelected: viewModel.light == light,
                                   fillsWidth: true, label: light.title) { viewModel.light = light }
                    }
                }
            }

            group("What feeling do you want? (up to 3)") {
                LazyVGrid(columns: columns, spacing: 8) {
                    ForEach(WallMood.allCases) { mood in
                        ChoiceChip(title: "", isSelected: viewModel.isSelected(mood), fillsWidth: true, label: mood.title) {
                            viewModel.toggle(mood)
                        }
                    }
                }
            }

            group("Anything else? (optional)") {
                TextField("e.g. north-facing, dark wooden furniture", text: $viewModel.notes, axis: .vertical)
                    .lineLimit(2...4)
                    .padding(14)
                    .background(Theme.inset, in: RoundedRectangle(cornerRadius: Theme.innerRadius, style: .continuous))
                Text("\(viewModel.notes.count)/\(AdvisorRequest.maxNotesLength)")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }

            Button {
                if consent == 0 {
                    showingConsent = true
                } else {
                    Task { await viewModel.ask(online: consent == 1) }
                }
            } label: {
                if viewModel.phase == .loading {
                    HStack(spacing: 10) {
                        ProgressView().tint(.white)
                        Text("Finding colors…")
                    }
                } else {
                    Label("Get Color Ideas", systemImage: "sparkles")
                }
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(viewModel.phase == .loading)
        }
    }

    private func group<Content: View>(_ title: LocalizedStringKey, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.subheadline.weight(.semibold))
            content()
        }
    }

    // MARK: Results

    /// Big wall at the top that follows whichever card is tapped.
    private func selectedPreview(_ suggestion: ColorSuggestion) -> some View {
        VStack(spacing: 0) {
            WallScene(hex: suggestion.hex, room: viewModel.room, keepsAspect: false)
                .frame(maxWidth: .infinity)
                .frame(height: 150)
                .clipped()
            HStack {
                Text(suggestion.name).font(.display(.headline, weight: .semibold))
                Spacer()
                Text(suggestion.hex).font(.caption.monospaced()).foregroundStyle(Theme.textSecondary)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(Theme.card)
        }
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.hairline).frame(height: 1) }
        .shadow(color: Theme.shadow, radius: 10, y: 4)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Previewing \(suggestion.name)")
    }

    private func results(_ result: AdvisorResult) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                Text("Ideas for your \(Text(viewModel.room.title).foregroundStyle(Color.accentColor))")
                    .font(.display(.title3, weight: .semibold))
                Spacer()
                if result.isOffline {
                    Tag(text: "Built-in ideas", systemImage: "wifi.slash")
                }
            }
            Text("Tap a color to see it on the wall above.")
                .font(.subheadline)
                .foregroundStyle(Theme.textSecondary)

            ForEach(result.suggestions) { suggestion in
                suggestionCard(suggestion)
            }

            Button {
                viewModel.editAnswers()
            } label: {
                Label("Change my answers", systemImage: "slider.horizontal.3")
            }
            .buttonStyle(QuietButtonStyle(fullWidth: true))

            Text("Suggestions are a starting point. Try a sample pot on your wall in your own light before you buy.")
                .font(.footnote)
                .foregroundStyle(Theme.textSecondary)
        }
    }

    private func suggestionCard(_ suggestion: ColorSuggestion) -> some View {
        let color = PaletteColor(name: suggestion.name, hex: suggestion.hex)
        let isSelected = viewModel.selected == suggestion
        let saved = isSaved(suggestion.hex) || savedHexes.contains(suggestion.hex)
        return VStack(alignment: .leading, spacing: 0) {
            // The whole picture and text area is one big tap target.
            Button {
                withAnimation(.easeInOut(duration: 0.25)) { viewModel.select(suggestion) }
            } label: {
                VStack(alignment: .leading, spacing: 0) {
                    WallScene(hex: suggestion.hex, room: viewModel.room)
                        .overlay(alignment: .topTrailing) {
                            if isSelected {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(.title2)
                                    .symbolRenderingMode(.palette)
                                    .foregroundStyle(.white, Color.accentColor)
                                    .padding(10)
                                    .transition(.scale.combined(with: .opacity))
                            }
                        }
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(suggestion.name).font(.display(.headline, weight: .semibold))
                            Spacer()
                            Text(suggestion.hex).font(.caption.monospaced()).foregroundStyle(Theme.textSecondary)
                        }
                        Text(suggestion.reason)
                            .font(.subheadline)
                            .foregroundStyle(Theme.textSecondary)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 14)
                    .padding(.bottom, 10)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(suggestion.name), \(suggestion.hex). \(suggestion.reason)")
            .accessibilityHint("Previews this color on the wall")
            .accessibilityAddTraits(isSelected ? .isSelected : [])

            HStack(spacing: 10) {
                Button {
                    onUse(color, viewModel.room)
                    dismiss()
                } label: {
                    Label("Use This Color", systemImage: "paintbrush.pointed.fill")
                }
                .buttonStyle(SecondaryButtonStyle(fullWidth: true, compact: true))

                Button {
                    onSave(color)
                    savedHexes.insert(suggestion.hex)
                } label: {
                    Label(saved ? "Saved" : "Save", systemImage: saved ? "checkmark" : "plus")
                }
                .buttonStyle(QuietButtonStyle(fullWidth: true))
                .disabled(saved)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 16)
        }
        .background(Theme.card)
        .clipShape(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: Theme.radius, style: .continuous)
                .strokeBorder(isSelected ? Color.accentColor : Theme.hairline, lineWidth: isSelected ? 2.5 : 1)
        }
        .shadow(color: Theme.shadow, radius: 14, x: 0, y: 6)
        .animation(.snappy, value: isSelected)
    }
}
