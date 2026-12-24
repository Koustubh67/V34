import UIKit

/// Builds the shareable "Paint Store Checklist & Painter Brief" PDF.
struct ExportService: Sendable {
    func makePDF(project: Project, summary: ProjectEstimateSummary) throws -> URL {
        let unit = project.unitSystem
        let currency = project.currencySymbol
        // US Letter for $, A4 elsewhere.
        let pageSize = currency == "$" ? CGSize(width: 612, height: 792) : CGSize(width: 595, height: 842)
        let safeName = project.name.components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }.joined(separator: "-")
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("AVl-T Connect-\(safeName.isEmpty ? "Project" : safeName).pdf")

        let renderer = UIGraphicsPDFRenderer(bounds: CGRect(origin: .zero, size: pageSize))
        try renderer.writePDF(to: url) { ctx in
            let writer = PDFPageWriter(context: ctx, pageSize: pageSize)
            writer.beginPage()

            // Header
            writer.text("AVl-T Connect", font: .systemFont(ofSize: 11, weight: .semibold), color: .systemOrange)
            writer.text(project.name, font: .systemFont(ofSize: 24, weight: .bold))
            writer.text(
                "\(DisplayFormat.date(Date())) · \(project.rooms.count) room\(project.rooms.count == 1 ? "" : "s") · Measurements in \(unit.displayName.lowercased())",
                font: .systemFont(ofSize: 11), color: .secondaryLabel
            )
            writer.space(14)

            // Totals
            writer.keyValueRow("Total paintable area", DisplayFormat.area(summary.totalNetArea, unit: unit), bold: true)
            writer.keyValueRow("Paint & primer to buy", DisplayFormat.volume(summary.combinedPurchasedVolume, unit: unit), bold: true)
            if summary.combinedTotal > 0 {
                writer.keyValueRow("Estimated cost", DisplayFormat.money(summary.combinedTotal, symbol: currency), bold: true)
            }
            if summary.combinedSavings > 0.005 {
                writer.text(
                    "Buying same-color rooms together saves \(DisplayFormat.money(summary.combinedSavings, symbol: currency)) vs. buying room by room.",
                    font: .systemFont(ofSize: 10), color: .systemGreen
                )
            }
            writer.space(18)

            // Store shopping list
            writer.sectionTitle("Paint Store Shopping List")
            if summary.shoppingList.isEmpty {
                writer.text("Add wall measurements to generate a shopping list.", font: .systemFont(ofSize: 11), color: .secondaryLabel)
            }
            for group in summary.shoppingList {
                writer.ensureSpace(86)
                let swatch: UIColor? = group.hex.flatMap(UIColor.init(hex:))
                writer.itemHeader(group.title, swatch: swatch)
                if let hex = group.hex {
                    writer.detail("Shade code: \(hex.uppercased())\(group.finish.map { " · Finish: \($0.displayName)" } ?? "")")
                }
                writer.detail("Rooms: \(group.roomNames.joined(separator: ", "))")
                writer.detail("Needed: \(DisplayFormat.volume(group.requiredVolume, unit: unit)) (incl. wastage)")
                writer.detail(
                    "Buy: \(DisplayFormat.cans(group.plan.items)) = \(DisplayFormat.volume(group.plan.purchasedVolume, unit: unit))",
                    bold: true
                )
                if group.plan.totalCost > 0 {
                    writer.detail("Cost: \(DisplayFormat.money(group.plan.totalCost, symbol: currency))")
                }
                writer.space(10)
            }

            // Painter scope sheet
            writer.space(8)
            writer.ensureSpace(80)
            writer.sectionTitle("Painter Scope Sheet")
            for line in summary.lines {
                let room = line.room
                let r = line.result
                writer.ensureSpace(110)
                writer.itemHeader(room.name, swatch: room.visualization.flatMap { UIColor(hex: $0.selectedHex) })
                if let viz = room.visualization {
                    let shade = viz.shadeName.isEmpty ? viz.selectedHex.uppercased() : "\(viz.shadeName) (\(viz.selectedHex.uppercased()))"
                    writer.detail("Color: \(shade) · \(viz.finishType.displayName)")
                }
                writer.detail("Walls: \(room.walls.count) · gross \(DisplayFormat.area(r.grossWallArea, unit: unit))")
                for opening in room.openings {
                    let name = opening.label.isEmpty ? opening.type.displayName : opening.label
                    writer.detail(
                        "  − \(opening.count) × \(name) \(DisplayFormat.dimensions(width: opening.width, height: opening.height, unit: unit))"
                    )
                }
                if r.deductionArea > 0 {
                    writer.detail("Deductions: \(DisplayFormat.area(r.deductionArea, unit: unit))")
                }
                writer.detail("Net wall area: \(DisplayFormat.area(r.netWallArea, unit: unit))", bold: true)
                if r.ceilingArea > 0 { writer.detail("Ceiling: \(DisplayFormat.area(r.ceilingArea, unit: unit))") }
                if r.trimArea > 0 { writer.detail("Trim / baseboards: \(DisplayFormat.area(r.trimArea, unit: unit))") }
                writer.detail(
                    "Coats: \(r.coats) finish\(room.includePrimer ? " + 1 primer" : "") · Surface: \(room.surfaceCondition.displayName)"
                )
                if r.totalCost > 0 {
                    writer.detail("Room materials: \(DisplayFormat.money(r.totalCost, symbol: currency))")
                }
                writer.space(10)
            }

            writer.space(6)
            writer.ensureSpace(40)
            writer.text(
                "Quantities include each room's wastage margin and are rounded up to whole retail cans. Prices are estimates; confirm with your store.",
                font: .systemFont(ofSize: 9), color: .secondaryLabel
            )
        }
        return url
    }
}

/// Minimal top-to-bottom PDF text layout with automatic page breaks.
private final class PDFPageWriter {
    private let context: UIGraphicsPDFRendererContext
    private let pageSize: CGSize
    private let margin: CGFloat = 44
    private var y: CGFloat = 0

    init(context: UIGraphicsPDFRendererContext, pageSize: CGSize) {
        self.context = context
        self.pageSize = pageSize
    }

    private var contentWidth: CGFloat { pageSize.width - margin * 2 }

    func beginPage() {
        context.beginPage()
        y = margin
    }

    func ensureSpace(_ height: CGFloat) {
        if y + height > pageSize.height - margin { beginPage() }
    }

    func space(_ height: CGFloat) {
        y += height
    }

    func text(_ string: String, font: UIFont, color: UIColor = .label, indent: CGFloat = 0) {
        let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color.resolvedColor(with: .init(userInterfaceStyle: .light))]
        let width = contentWidth - indent
        let bounds = (string as NSString).boundingRect(
            with: CGSize(width: width, height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading], attributes: attributes, context: nil
        )
        ensureSpace(ceil(bounds.height))
        (string as NSString).draw(
            with: CGRect(x: margin + indent, y: y, width: width, height: ceil(bounds.height)),
            options: [.usesLineFragmentOrigin, .usesFontLeading], attributes: attributes, context: nil
        )
        y += ceil(bounds.height) + 2
    }

    func sectionTitle(_ title: String) {
        ensureSpace(40)
        text(title, font: .systemFont(ofSize: 16, weight: .bold))
        let cg = context.cgContext
        cg.setStrokeColor(UIColor.separator.resolvedColor(with: .init(userInterfaceStyle: .light)).cgColor)
        cg.setLineWidth(0.5)
        cg.move(to: CGPoint(x: margin, y: y + 2))
        cg.addLine(to: CGPoint(x: pageSize.width - margin, y: y + 2))
        cg.strokePath()
        y += 10
    }

    func itemHeader(_ title: String, swatch: UIColor?) {
        ensureSpace(24)
        var indent: CGFloat = 0
        if let swatch {
            let rect = CGRect(x: margin, y: y + 1, width: 16, height: 16)
            let path = UIBezierPath(roundedRect: rect, cornerRadius: 4)
            swatch.setFill()
            path.fill()
            UIColor.black.withAlphaComponent(0.15).setStroke()
            path.lineWidth = 0.5
            path.stroke()
            indent = 24
        }
        text(title, font: .systemFont(ofSize: 13, weight: .semibold), indent: indent)
    }

    func detail(_ string: String, bold: Bool = false) {
        text(string, font: .systemFont(ofSize: 11, weight: bold ? .semibold : .regular), indent: 24)
    }

    func keyValueRow(_ key: String, _ value: String, bold: Bool = false) {
        ensureSpace(18)
        let font = UIFont.systemFont(ofSize: 12, weight: bold ? .semibold : .regular)
        let keyAttrs: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 12), .foregroundColor: UIColor.darkGray]
        let valueAttrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: UIColor.black]
        (key as NSString).draw(at: CGPoint(x: margin, y: y), withAttributes: keyAttrs)
        let valueSize = (value as NSString).size(withAttributes: valueAttrs)
        (value as NSString).draw(at: CGPoint(x: pageSize.width - margin - valueSize.width, y: y), withAttributes: valueAttrs)
        y += 18
    }
}

extension UIColor {
    convenience init?(hex: String) {
        guard let rgb = ColorMath.rgb(fromHex: hex) else { return nil }
        self.init(red: rgb.r, green: rgb.g, blue: rgb.b, alpha: 1)
    }
}
