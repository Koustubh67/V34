import SwiftUI

/// Project totals, the combined store shopping list, room subtotals and PDF sharing.
struct ProjectSummaryView: View {
    @State private var viewModel: EstimateSummaryViewModel
    @Environment(\.dismiss) private var dismiss

    init(dependencies: AppDependencies, projectID: String) {
        _viewModel = State(initialValue: EstimateSummaryViewModel(
            projectID: projectID,
            store: dependencies.store,
            engine: dependencies.engine,
            exporter: dependencies.exporter
        ))
    }

    var body: some View {
        NavigationStack {
            Group {
                if let summary = viewModel.summary {
                    content(summary)
                } else {
                    ContentUnavailableView("Project not found", systemImage: "folder.badge.questionmark")
                }
            }
            .background(Theme.canvas.ignoresSafeArea())
            .navigationTitle("Shopping List")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .presentationCornerRadius(28)
    }

    private func content(_ summary: ProjectEstimateSummary) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                heroCard(summary)

                Text("At the paint store")
                    .font(.display(.title3, weight: .semibold))
                    .accessibilityAddTraits(.isHeader)
                    .padding(.top, 6)

                if summary.shoppingList.isEmpty {
                    Text("Add a room size to build your shopping list.")
                        .foregroundStyle(Theme.textSecondary)
                        .card()
                }
                ForEach(summary.shoppingList) { group in
                    shoppingItem(group)
                }

                if !summary.lines.isEmpty {
                    Text("By room")
                        .font(.display(.title3, weight: .semibold))
                        .accessibilityAddTraits(.isHeader)
                        .padding(.top, 6)
                    VStack(spacing: 0) {
                        ForEach(Array(summary.lines.enumerated()), id: \.element.id) { index, line in
                            if index > 0 { Divider().padding(.leading, 44) }
                            roomRow(line)
                        }
                    }
                    .card(padding: 14)
                }

                if let error = viewModel.exportError {
                    Label(error, systemImage: "exclamationmark.triangle.fill")
                        .font(.footnote)
                        .foregroundStyle(Theme.danger)
                }
                Text("Send it to your paint store or painter via WhatsApp, AirDrop, Mail or Files.")
                    .font(.footnote)
                    .foregroundStyle(Theme.textSecondary)
                    .frame(maxWidth: .infinity)
                    .multilineTextAlignment(.center)
                    .padding(.top, 4)
            }
            .padding(16)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Group {
                if let url = viewModel.pdfURL {
                    ShareLink(item: url, preview: SharePreview(viewModel.shareTitle)) {
                        Label("Share Store Checklist (PDF)", systemImage: "square.and.arrow.up")
                    }
                    .buttonStyle(PrimaryButtonStyle())
                } else if viewModel.isExporting {
                    HStack(spacing: 10) {
                        ProgressView()
                        Text("Preparing PDF…").foregroundStyle(Theme.textSecondary)
                    }
                    .frame(maxWidth: .infinity, minHeight: 52)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 8)
            .bottomBarBackground()
        }
        .task(id: summary) {
            await viewModel.exportPDF()
        }
    }

    private func heroCard(_ summary: ProjectEstimateSummary) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                if summary.grandTotal > 0 {
                    Text("Total to spend").eyebrow()
                    Text(viewModel.money(summary.combinedTotal > 0 ? summary.combinedTotal : summary.grandTotal))
                        .font(.display(.largeTitle))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                } else {
                    Text("Paint to buy").eyebrow()
                    Text(viewModel.volume(summary.combinedPurchasedVolume))
                        .font(.display(.largeTitle))
                        .monospacedDigit()
                    Text("Add paint prices in each room to see costs.")
                        .font(.subheadline)
                        .foregroundStyle(Theme.textSecondary)
                }
            }
            HStack(spacing: 12) {
                StatView(title: "Paintable", value: viewModel.area(summary.totalNetArea))
                StatView(title: "To buy", value: viewModel.volume(summary.combinedPurchasedVolume))
                StatView(title: "Rooms", value: "\(summary.lines.count)")
            }
            if summary.grandTotal > 0 && summary.combinedSavings > 0.005 {
                Label("Buying same-color rooms together saves \(viewModel.money(summary.combinedSavings)) (vs. \(viewModel.money(summary.grandTotal)) room by room)",
                      systemImage: "tag.fill")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.success)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Theme.success.opacity(0.1), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
        }
        .card()
    }

    private func shoppingItem(_ group: ShoppingGroup) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Group {
                if let hex = group.hex {
                    RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color(hex: hex))
                } else {
                    RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.inset)
                        .overlay {
                            Image(systemName: group.isPrimer ? "drop.fill" : "ruler")
                                .foregroundStyle(Theme.textSecondary)
                        }
                }
            }
            .frame(width: 52, height: 68)
            .overlay {
                RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.hairline)
            }

            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline) {
                    Text(group.title)
                        .font(.headline)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 6)
                    if group.plan.totalCost > 0 {
                        Text(viewModel.money(group.plan.totalCost))
                            .font(.figure(.headline, weight: .bold))
                            .monospacedDigit()
                    }
                }
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 6) { canPills(group.plan) }
                    VStack(alignment: .leading, spacing: 6) { canPills(group.plan) }
                }
                Text("\(viewModel.volume(group.requiredVolume)) needed · \(group.roomNames.joined(separator: ", "))")
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
            }
        }
        .card(padding: 14)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func canPills(_ plan: CanPlan) -> some View {
        ForEach(plan.items) { item in
            Text("\(item.count) × \(item.size.label)")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.accentColor)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Capsule().fill(Color.accentColor.opacity(0.12)))
                .fixedSize()
        }
    }

    private func roomRow(_ line: RoomEstimateLine) -> some View {
        HStack(spacing: 12) {
            SwatchView(hex: line.room.visualization?.selectedHex, size: 32, cornerRadius: 9)
            VStack(alignment: .leading, spacing: 2) {
                Text(line.room.name).font(.body.weight(.medium))
                Text(line.result.hasMeasurements
                     ? "\(viewModel.area(line.result.netPaintableArea)) · \(line.result.coats) coat\(line.result.coats == 1 ? "" : "s")\(line.room.includePrimer ? " + primer" : "")"
                     : "No size yet")
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
            }
            Spacer()
            if line.result.totalCost > 0 {
                Text(viewModel.money(line.result.totalCost))
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
            }
        }
        .padding(.vertical, 8)
        .accessibilityElement(children: .combine)
    }
}
