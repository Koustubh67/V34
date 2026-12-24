import SwiftUI

/// Itemized estimate for one room, explained step by step: area, paint, cans, cost.
struct EstimateBreakdownView: View {
    let result: PaintEstimateResult
    let unit: UnitSystem
    let currency: String

    private func area(_ v: Double) -> String { DisplayFormat.area(v, unit: unit) }
    private func volume(_ v: Double) -> String { DisplayFormat.volume(v, unit: unit) }
    private func money(_ v: Double) -> String { DisplayFormat.money(v, symbol: currency) }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                if !result.warnings.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(result.warnings, id: \.self) { warning in
                            Label(warning, systemImage: "exclamationmark.triangle.fill")
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(Theme.warning)
                        }
                    }
                    .card()
                }

                heroCard
                areaCard
                paintCard
                canCard("Wall paint", icon: "paintbrush.fill", plan: result.paintPlan)
                if !result.trimPlan.isEmpty { canCard("Trim paint", icon: "ruler", plan: result.trimPlan) }
                if !result.primerPlan.isEmpty { canCard("Primer", icon: "drop.fill", plan: result.primerPlan) }
            }
            .padding(16)
        }
        .background(Theme.canvas.ignoresSafeArea())
    }

    private var heroCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text(result.totalCost > 0 ? "Total cost" : "Paint to buy").eyebrow()
                Text(result.totalCost > 0 ? money(result.totalCost) : volume(result.totalPurchasedVolume))
                    .font(.display(.largeTitle))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            HStack(spacing: 12) {
                StatView(title: "Paintable", value: area(result.netPaintableArea + result.trimArea))
                StatView(title: "Coats", value: "\(result.coats)\(result.primerVolume > 0 ? " + primer" : "")")
                StatView(title: "To buy", value: volume(result.totalPurchasedVolume))
            }
            if result.primerCost > 0 {
                Text("Paint \(money(result.basePaintCost)) · Primer \(money(result.primerCost))")
                    .font(.subheadline)
                    .foregroundStyle(Theme.textSecondary)
            }
        }
        .card()
    }

    private var areaCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            cardTitle("Area", icon: "square.dashed")
            row("Walls", area(result.grossWallArea))
            if result.deductionArea > 0 {
                row("Doors & windows", "− " + area(result.deductionArea))
            }
            if result.ceilingArea > 0 {
                row("Ceiling", "+ " + area(result.ceilingArea))
            }
            Divider()
            row("Paintable area", area(result.netPaintableArea), emphasized: true)
            if result.trimArea > 0 {
                row("Trim & baseboards", area(result.trimArea))
            }
        }
        .card()
    }

    private var paintCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            cardTitle("Paint needed", icon: "drop.halffull")
            Text("\(area(result.netPaintableArea)) × \(result.coats) coat\(result.coats == 1 ? "" : "s") ÷ \(DisplayFormat.number(result.effectiveCoverage)) \(unit.coverageLabel) + \(DisplayFormat.number(result.wastagePercent, maxFractionDigits: 0))% extra")
                .font(.footnote.monospacedDigit())
                .foregroundStyle(Theme.textSecondary)
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Theme.inset, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .accessibilityLabel("Paintable area times coats, divided by coverage, plus extra for spills")
            row("Wall paint", volume(result.paintVolume), emphasized: true)
            if result.trimVolume > 0 {
                row("Trim paint", volume(result.trimVolume))
            }
            if result.primerVolume > 0 {
                row("Primer (1 coat)", volume(result.primerVolume))
            }
        }
        .card()
    }

    private func canCard(_ title: String, icon: String, plan: CanPlan) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                cardTitle("\(title) to buy", icon: icon)
                Spacer()
                if plan.totalCost > 0 {
                    Text(money(plan.totalCost))
                        .font(.figure(.headline, weight: .bold))
                        .monospacedDigit()
                }
            }
            if plan.isEmpty {
                Text("Nothing to buy yet.").foregroundStyle(Theme.textSecondary)
            } else {
                ForEach(plan.items) { item in
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text("\(item.count)×")
                            .font(.figure(.title3, weight: .bold))
                            .foregroundStyle(Color.accentColor)
                            .monospacedDigit()
                        Text(item.size.label)
                            .font(.headline)
                        Spacer()
                        if item.unitPrice > 0 {
                            Text(money(item.subtotal))
                                .font(.subheadline)
                                .foregroundStyle(Theme.textSecondary)
                                .monospacedDigit()
                        }
                    }
                    .accessibilityElement(children: .combine)
                }
                Divider()
                row("You'll have", volume(plan.purchasedVolume))
                row("Left over", volume(plan.leftoverVolume))
                if let tip = savingsTip(plan) {
                    Label(tip, systemImage: "lightbulb.fill")
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(Theme.success)
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Theme.success.opacity(0.1), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
            }
        }
        .card()
    }

    private func cardTitle(_ title: String, icon: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.accentColor)
                .accessibilityHidden(true)
            Text(title)
                .font(.display(.title3, weight: .semibold))
        }
        .accessibilityAddTraits(.isHeader)
    }

    private func row(_ title: String, _ value: String, emphasized: Bool = false) -> some View {
        HStack {
            Text(title)
                .font(emphasized ? .body.weight(.semibold) : .body)
                .foregroundStyle(emphasized ? Color.primary : Theme.textSecondary)
            Spacer()
            Text(value)
                .font(emphasized ? .figure(.headline, weight: .bold) : .body)
                .monospacedDigit()
        }
        .accessibilityElement(children: .combine)
    }

    private func savingsTip(_ plan: CanPlan) -> String? {
        let alternative = DisplayFormat.cans(plan.singleSizeAlternative)
        if plan.savingsVsSingleSize > 0.005 {
            var tip = "Saves \(money(plan.savingsVsSingleSize)) vs. buying \(alternative)"
            if plan.leftoverReductionVsSingleSize > 0.001 {
                tip += " and leaves \(volume(plan.leftoverReductionVsSingleSize)) less leftover"
            }
            return tip + "."
        }
        if plan.leftoverReductionVsSingleSize > 0.001 {
            return "Leaves \(volume(plan.leftoverReductionVsSingleSize)) less leftover than \(alternative)."
        }
        return nil
    }
}
