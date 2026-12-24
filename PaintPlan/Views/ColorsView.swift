import SwiftUI
import UIKit

/// Browse colors on painted walls. The big room at the top shows the chosen shade in the room
/// type you pick; popular colors are shown straight away, palettes open like boxes, and
/// "Make your own color" comes last.
struct ColorsView: View {
    @State private var advisorModel: ColorAdvisorViewModel
    @State private var showingAdvisor = false
    @State private var selected = PaletteColor(name: "Sage Green", hex: "#A3B18A")
    @State private var room: RoomKind = LaunchFlow.debugRoomKind
    @State private var openPalettes: Set<String> = LaunchFlow.debugOpenPalette
    @State private var showCustom = false
    @State private var pickerColor = Color(hex: "#A3B18A")
    @State private var customHex = ""
    @State private var customName = ""
    @State private var justCopied = false
    @AppStorage("savedCustomColors") private var savedData = ""

    private let columns = [GridItem(.adaptive(minimum: 150), spacing: 12)]

    init(advisor: any ColorAdvising) {
        _advisorModel = State(initialValue: ColorAdvisorViewModel(advisor: advisor))
    }

    private var saved: [PaletteColor] {
        savedData.split(separator: "\n").compactMap { line in
            let parts = line.split(separator: ";", maxSplits: 1).map(String.init)
            guard let hex = parts.first.flatMap(ColorMath.normalizedHex) else { return nil }
            return PaletteColor(name: parts.count > 1 ? parts[1] : hex, hex: hex)
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 22) {
                    roomPicker
                    advisorCard
                    myColorsSection
                    popularSection
                    ForEach(ColorPaletteCatalog.palettes) { palette in
                        paletteBox(palette)
                    }
                    customBox
                }
                .padding(.horizontal, 16)
                .padding(.top, 14)
                .padding(.bottom, 24)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Theme.canvas.ignoresSafeArea())
            .safeAreaInset(edge: .top, spacing: 0) { hero }
            .navigationTitle("Colors")
            .navigationBarTitleDisplayMode(.inline)
            .sensoryFeedback(.selection, trigger: selected)
            .sensoryFeedback(.selection, trigger: room)
            #if DEBUG
            .onAppear { if DemoMode.opens("advisor") { showingAdvisor = true } }
            #endif
            .sheet(isPresented: $showingAdvisor) {
                ColorAdvisorSheet(
                    viewModel: advisorModel,
                    isSaved: { hex in saved.contains { $0.hex == hex } },
                    onUse: { color, kind in
                        withAnimation(.snappy) { room = kind }
                        select(color)
                    },
                    onSave: { color in
                        if !saved.contains(where: { $0.hex == color.hex }) { save(color) }
                    }
                )
            }
        }
    }

    // MARK: Advisor

    private var advisorCard: some View {
        let ideas = advisorModel.results?.suggestions ?? []
        return Button {
            if advisorModel.results == nil { advisorModel.room = room }
            showingAdvisor = true
        } label: {
            HStack(spacing: 14) {
                IconTile(systemImage: "sparkles", size: 44, tint: .accentColor)
                VStack(alignment: .leading, spacing: 6) {
                    Text(ideas.isEmpty ? "Get color ideas" : "Your color ideas").font(.headline)
                    if ideas.isEmpty {
                        Text("Tell us about your room and we'll suggest colors that suit it.")
                            .font(.caption)
                            .foregroundStyle(Theme.textSecondary)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                    } else {
                        HStack(spacing: -6) {
                            ForEach(ideas) { idea in
                                Circle()
                                    .fill(Color(hex: idea.hex))
                                    .frame(width: 26, height: 26)
                                    .overlay(Circle().strokeBorder(Theme.card, lineWidth: 2))
                            }
                        }
                        .accessibilityHidden(true)
                    }
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(.tertiary)
            }
            .contentShape(Rectangle())
            .card()
        }
        .buttonStyle(PressableCardStyle())
    }

    // MARK: Pinned preview

    private var hero: some View {
        VStack(spacing: 0) {
            WallScene(hex: selected.hex, room: room, keepsAspect: false)
                .frame(maxWidth: .infinity)
                .frame(height: 170)
                .clipped()
                .id(room)
                .transition(.opacity)
            HStack(alignment: .center, spacing: 10) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(selected.name).font(.display(.headline, weight: .semibold))
                    Text(selected.hex).font(.caption.monospaced()).foregroundStyle(Theme.textSecondary)
                }
                Spacer(minLength: 8)
                Button {
                    UIPasteboard.general.string = selected.hex
                    justCopied = true
                } label: {
                    Label(justCopied ? "Copied" : "Copy", systemImage: justCopied ? "checkmark" : "doc.on.doc")
                }
                .buttonStyle(QuietButtonStyle())
                .task(id: justCopied) {
                    guard justCopied else { return }
                    try? await Task.sleep(for: .seconds(1.5))
                    justCopied = false
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(Theme.card)
        }
        .animation(.easeInOut(duration: 0.25), value: room)
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.hairline).frame(height: 1) }
        .shadow(color: Theme.shadow, radius: 10, y: 4)
        .accessibilityElement(children: .contain)
    }

    // MARK: Room type

    private var roomPicker: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(RoomKind.allCases) { kind in
                    ChoiceChip(title: "", systemImage: kind.symbol, isSelected: room == kind, label: kind.title) {
                        withAnimation(.snappy) { room = kind }
                    }
                }
            }
            .padding(.horizontal, 16)
        }
        .padding(.horizontal, -16)
    }

    // MARK: Popular

    private var popularSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Popular colors")
                .font(.display(.title3, weight: .semibold))
                .accessibilityAddTraits(.isHeader)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(ColorPaletteCatalog.featured) { color in
                        tileButton(color)
                            .frame(width: 190)
                    }
                }
                .padding(.horizontal, 16)
            }
            .padding(.horizontal, -16)
        }
    }

    private func tileButton(_ color: PaletteColor) -> some View {
        Button {
            select(color)
        } label: {
            WallTile(color: color, isSelected: selected.hex == color.hex, room: room)
        }
        .buttonStyle(PressableCardStyle())
        .accessibilityLabel("\(color.name), \(color.hex)")
        .accessibilityAddTraits(selected.hex == color.hex ? .isSelected : [])
    }

    // MARK: Palette boxes

    private func paletteBox(_ palette: ColorPalette) -> some View {
        let isOpen = openPalettes.contains(palette.name)
        return VStack(alignment: .leading, spacing: 14) {
            Button {
                withAnimation(.snappy) {
                    if isOpen { openPalettes.remove(palette.name) } else { openPalettes.insert(palette.name) }
                }
            } label: {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(LocalizedStringKey(palette.name)).font(.display(.headline, weight: .semibold))
                        HStack(spacing: -6) {
                            ForEach(palette.colors) { color in
                                Circle()
                                    .fill(Color(hex: color.hex))
                                    .frame(width: 26, height: 26)
                                    .overlay(Circle().strokeBorder(Theme.card, lineWidth: 2))
                            }
                        }
                    }
                    Spacer(minLength: 4)
                    Image(systemName: "chevron.down")
                        .font(.footnote.weight(.bold))
                        .foregroundStyle(Theme.textSecondary)
                        .rotationEffect(.degrees(isOpen ? 180 : 0))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(PressableCardStyle())
            .accessibilityValue(isOpen ? "Expanded" : "Collapsed")

            if isOpen {
                LazyVGrid(columns: columns, spacing: 12) {
                    ForEach(palette.colors) { color in tileButton(color) }
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .card()
    }

    // MARK: Custom

    private var customBox: some View {
        VStack(alignment: .leading, spacing: 14) {
            Button {
                withAnimation(.snappy) { showCustom.toggle() }
            } label: {
                HStack(spacing: 12) {
                    IconTile(systemImage: "eyedropper", size: 44, tint: .accentColor)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Make your own color").font(.headline)
                        Text("Pick any shade or enter a brand's hex code. The wall above updates live.")
                            .font(.caption)
                            .foregroundStyle(Theme.textSecondary)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 4)
                    Image(systemName: "chevron.down")
                        .font(.footnote.weight(.bold))
                        .foregroundStyle(Theme.textSecondary)
                        .rotationEffect(.degrees(showCustom ? 180 : 0))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(PressableCardStyle())
            .accessibilityValue(showCustom ? "Expanded" : "Collapsed")

            if showCustom {
                customFields
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .card()
    }

    private var customFields: some View {
        VStack(alignment: .leading, spacing: 14) {
            ColorPicker("Pick any color", selection: $pickerColor, supportsOpacity: false)
                .font(.body.weight(.medium))
                .onChange(of: pickerColor) { _, new in
                    let hex = new.hexString
                    guard hex != selected.hex else { return }
                    customHex = hex
                    selected = PaletteColor(name: trimmedName ?? "Custom color", hex: hex)
                }

            TextField("Hex code, e.g. #A3B18A", text: $customHex)
                .textInputAutocapitalization(.characters)
                .autocorrectionDisabled()
                .font(.body.monospaced())
                .padding(14)
                .background(Theme.inset, in: RoundedRectangle(cornerRadius: Theme.innerRadius, style: .continuous))
                .onChange(of: customHex) { _, new in
                    guard let hex = ColorMath.normalizedHex(new), hex != selected.hex else { return }
                    pickerColor = Color(hex: hex)
                    selected = PaletteColor(name: trimmedName ?? "Custom color", hex: hex)
                }

            TextField("Shade name or code (optional)", text: $customName)
                .padding(14)
                .background(Theme.inset, in: RoundedRectangle(cornerRadius: Theme.innerRadius, style: .continuous))
                .onChange(of: customName) { _, _ in
                    if isCustomSelected { selected.name = trimmedName ?? "Custom color" }
                }

            Button {
                save(selected)
            } label: {
                Label("Save to My Colors", systemImage: "plus")
            }
            .buttonStyle(SecondaryButtonStyle(fullWidth: true))
            .disabled(!isCustomSelected || saved.contains { $0.hex == selected.hex })

        }
    }

    /// Always open, so saved colors are never hidden inside another box.
    private var myColorsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("My Colors").font(.display(.title3, weight: .semibold))
                Spacer()
                if !saved.isEmpty {
                    Text("\(saved.count)").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.textSecondary)
                }
            }
            if saved.isEmpty {
                Text("Colors you save from Color Ideas or \"Make your own color\" appear here.")
                    .font(.subheadline)
                    .foregroundStyle(Theme.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .card()
            } else {
                LazyVGrid(columns: columns, spacing: 12) {
                    ForEach(saved) { color in
                        tileButton(color)
                            .contextMenu {
                                Button(role: .destructive) { remove(color) } label: {
                                    Label("Remove", systemImage: "trash")
                                }
                            }
                    }
                }
                Text("Touch and hold a color to remove it.")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
        }
    }

    private var trimmedName: String? {
        let t = customName.trimmingCharacters(in: .whitespaces)
        return t.isEmpty ? nil : t
    }

    /// True while the wall shows a color that isn't one of the catalog shades.
    private var isCustomSelected: Bool {
        !ColorPaletteCatalog.palettes.flatMap(\.colors).contains { $0.hex == selected.hex }
    }

    // MARK: Actions

    private func select(_ color: PaletteColor) {
        withAnimation(.easeInOut(duration: 0.3)) { selected = color }
        pickerColor = Color(hex: color.hex)
    }

    private func save(_ color: PaletteColor) {
        let name = color.name.replacingOccurrences(of: ";", with: " ").replacingOccurrences(of: "\n", with: " ")
        let line = "\(color.hex);\(name)"
        savedData = savedData.isEmpty ? line : savedData + "\n" + line
    }

    private func remove(_ color: PaletteColor) {
        savedData = savedData.split(separator: "\n")
            .filter { !$0.hasPrefix(color.hex + ";") }
            .joined(separator: "\n")
    }
}
