import SwiftUI

struct SettingsView: View {
    @State private var viewModel: SettingsViewModel
    @Environment(\.dismiss) private var dismiss
    @AppStorage(AppPreferences.appearanceKey) private var appearance = AppPreferences.defaultAppearance
    @AppStorage(LaunchFlow.onboardingKey) private var hasCompletedOnboarding = true
    @AppStorage(AppPreferences.advisorConsentKey) private var advisorConsent = 0

    @State private var showingNameAlert = false
    @State private var nameDraft = ""
    @State private var showingDeleteAll = false
    /// False when shown as a tab, where there is nothing to dismiss.
    private let showsDone: Bool

    init(store: ProjectStore, showsDone: Bool = true) {
        self.showsDone = showsDone
        _viewModel = State(initialValue: SettingsViewModel(store: store))
    }

    var body: some View {
        NavigationStack {
            // Rows use the theme card rather than the system grouped gray, which clashes with
            // the navy canvas in dark mode. The appearance picker keeps its own clear row.
            Form {
                profileSection.listRowBackground(Theme.card)
                defaultsSection.listRowBackground(Theme.card)
                colorIdeasSection.listRowBackground(Theme.card)
                appearanceSection
                resetSection.listRowBackground(Theme.card)

                Section {
                    LabeledContent("Version", value: viewModel.appVersion)
                }
                .listRowBackground(Theme.card)
            }
            .scrollContentBackground(.hidden)
            .background(Theme.canvas.ignoresSafeArea())
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(showsDone ? .inline : .large)
            .toolbar {
                if showsDone {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { dismiss() }
                    }
                }
            }
            .alert("Your name", isPresented: $showingNameAlert) {
                TextField("Name", text: $nameDraft)
                    .textInputAutocapitalization(.words)
                Button("Save") { viewModel.setName(nameDraft) }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Shown on your profile. Leave empty to stay a guest.")
            }
            .confirmationDialog("Erase all data?", isPresented: $showingDeleteAll, titleVisibility: .visible) {
                Button("Erase All Data", role: .destructive) {
                    viewModel.resetEverything()
                    // Back to the welcome screens, as on a first launch.
                    withAnimation(.easeInOut(duration: 0.4)) { hasCompletedOnboarding = false }
                }
            } message: {
                Text("This removes every project, photo, saved color and your name from this device, then takes you back to the welcome screens. It can't be undone.")
            }
        }
        .presentationCornerRadius(28)
    }

    // MARK: Profile

    private var profileSection: some View {
        Section {
            Button {
                nameDraft = viewModel.userName
                showingNameAlert = true
            } label: {
                HStack(spacing: 14) {
                    avatar
                    VStack(alignment: .leading, spacing: 3) {
                        Text(viewModel.isGuest ? "Guest" : LocalizedStringKey(viewModel.displayName))
                            .font(.display(.title3, weight: .semibold))
                            .foregroundStyle(.primary)
                        Text(viewModel.isGuest ? "Tap to add your name" : "Tap to change your name")
                            .font(.subheadline)
                            .foregroundStyle(Theme.textSecondary)
                    }
                    Spacer(minLength: 4)
                    Image(systemName: "pencil")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.accentColor)
                }
                .padding(.vertical, 6)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Profile, \(viewModel.displayName)")
            .accessibilityHint("Edits your name")
        }
    }

    private var avatar: some View {
        ZStack {
            Circle().fill(Color.accentColor.opacity(0.15))
            if viewModel.initials.isEmpty {
                Image(systemName: "person.fill")
                    .font(.title2)
                    .foregroundStyle(Color.accentColor)
            } else {
                Text(viewModel.initials)
                    .font(.display(.title2, weight: .bold))
                    .foregroundStyle(Color.accentColor)
            }
        }
        .frame(width: 60, height: 60)
        .accessibilityHidden(true)
    }

    // MARK: Defaults and look

    private var defaultsSection: some View {
        Section {
            Picker("Currency", selection: $viewModel.currency) {
                ForEach(viewModel.currencyOptions, id: \.self) { symbol in
                    Text("\(symbol)  \(CurrencyCatalog.name(for: symbol))").tag(symbol)
                }
            }
            Picker("Measurements", selection: $viewModel.unit) {
                ForEach(UnitSystem.allCases) { unit in
                    Text(unit.displayName).tag(unit)
                }
            }
        } header: {
            Text("Defaults for New Projects")
        } footer: {
            Text("Existing projects keep the currency and units they were created with.")
        }
    }

    private var colorIdeasSection: some View {
        Section {
            Toggle("Online color ideas", isOn: Binding(
                get: { advisorConsent == 1 },
                set: { advisorConsent = $0 ? 1 : 2 }
            ))
        } header: {
            Text("Color Ideas")
        } footer: {
            Text("When on, the answers you give for color ideas (room, daylight, mood and any note) are sent to an AI service through AVl-T Connect's secure server. Photos, your name and your projects are never sent. When off, built-in ideas are used.")
        }
    }

    private var appearanceSection: some View {
        Section {
            Picker("Appearance", selection: $appearance) {
                Text("System").tag(0)
                Text("Light").tag(1)
                Text("Dark").tag(2)
            }
            .pickerStyle(.segmented)
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets())
        } header: {
            Text("Appearance")
        }
    }

    // MARK: Delete

    private var resetSection: some View {
        Section {
            Button(role: .destructive) {
                showingDeleteAll = true
            } label: {
                Label("Erase All Data", systemImage: "trash")
                    .foregroundStyle(Theme.danger)
            }
        } footer: {
            Text("Removes your projects, photos, saved colors and name, and restores the welcome screens. Your Light or Dark choice is kept.")
        }
    }
}
