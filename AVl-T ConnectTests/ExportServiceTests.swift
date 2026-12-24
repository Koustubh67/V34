import XCTest
import PDFKit
@testable import AVlTConnect

final class ExportServiceTests: XCTestCase {
    func testPDFContainsShoppingListAndScopeSheet() throws {
        let engine = PaintCalculatorEngine()
        var living = PaintCalculatorEngine.makeRoom(name: "Living Room", unit: .meters, finish: .eggshell)
        living.walls = engine.fourWallRoom(length: 5, width: 4, height: 2.75)
        living.openings = [Opening(type: .door, label: "Standard Door", width: 0.9, height: 2.1)]
        living.visualization = WallVisualization(selectedHex: "#A3B18A", shadeName: "Sage Green", finishType: .eggshell)
        living.userPricePerUnit = 380
        var bedroom = living
        bedroom.id = "bedroom"
        bedroom.name = "Master Bedroom"
        bedroom.includePrimer = true
        bedroom.primerPricePerUnit = 190
        let project = Project(name: "3BHK Apartment Repaint", currencySymbol: "₹", unitSystem: .meters, rooms: [living, bedroom])

        let url = try ExportService().makePDF(project: project, summary: engine.summary(for: project))
        let document = try XCTUnwrap(PDFDocument(url: url))
        XCTAssertGreaterThanOrEqual(document.pageCount, 1)
        let text = document.string ?? ""
        XCTAssertTrue(text.contains("Paint Store Shopping List"))
        XCTAssertTrue(text.contains("Painter Scope Sheet"))
        XCTAssertTrue(text.contains("Sage Green"))

        if let folder = ProcessInfo.processInfo.environment["AVLTCONNECT_EXPORT_SAMPLE"] {
            try? FileManager.default.removeItem(atPath: folder + "/sample.pdf")
            try FileManager.default.copyItem(at: url, to: URL(fileURLWithPath: folder + "/sample.pdf"))
        }
    }
}
