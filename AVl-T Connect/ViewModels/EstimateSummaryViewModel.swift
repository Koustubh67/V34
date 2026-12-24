import Foundation
import Observation

/// Project-level totals, combined shopping list and PDF export.
@MainActor
@Observable
final class EstimateSummaryViewModel {
    let projectID: String
    private let store: ProjectStore
    private let engine: PaintCalculatorEngine
    private let exporter: ExportService

    private(set) var pdfURL: URL?
    private(set) var isExporting = false
    private(set) var exportError: String?

    init(projectID: String, store: ProjectStore, engine: PaintCalculatorEngine, exporter: ExportService) {
        self.projectID = projectID
        self.store = store
        self.engine = engine
        self.exporter = exporter
    }

    var project: Project? { store.project(id: projectID) }
    var summary: ProjectEstimateSummary? { project.map(engine.summary(for:)) }
    var unit: UnitSystem { project?.unitSystem ?? .feet }
    var currency: String { project?.currencySymbol ?? "$" }

    func money(_ value: Double) -> String { DisplayFormat.money(value, symbol: currency) }
    func area(_ value: Double) -> String { DisplayFormat.area(value, unit: unit) }
    func volume(_ value: Double) -> String { DisplayFormat.volume(value, unit: unit) }

    var shareTitle: String { "AVl-T Connect – \(project?.name ?? "Project")" }

    func exportPDF() async {
        guard let project, let summary else { return }
        isExporting = true
        exportError = nil
        let exporter = self.exporter
        do {
            pdfURL = try await Task.detached(priority: .userInitiated) {
                try exporter.makePDF(project: project, summary: summary)
            }.value
        } catch {
            exportError = "Couldn't create the PDF: \(error.localizedDescription)"
        }
        isExporting = false
    }
}
