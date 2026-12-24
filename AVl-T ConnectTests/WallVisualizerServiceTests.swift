import XCTest
import UIKit
@testable import AVlTConnect

final class WallVisualizerServiceTests: XCTestCase {
    /// 400×300 photo: left half sage wall with a top-to-bottom shadow, right half terracotta wall.
    private func makeRoomPhoto() -> UIImage {
        let size = CGSize(width: 400, height: 300)
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            for y in 0..<300 {
                let shade = 1.0 - 0.3 * CGFloat(y) / 300
                UIColor(red: 0.64 * shade, green: 0.69 * shade, blue: 0.54 * shade, alpha: 1).setFill()
                ctx.fill(CGRect(x: 0, y: CGFloat(y), width: 200, height: 1))
            }
            UIColor(red: 0.76, green: 0.41, blue: 0.24, alpha: 1).setFill()
            ctx.fill(CGRect(x: 200, y: 0, width: 200, height: 300))
        }
    }

    private func pixel(_ image: UIImage, x: Int, y: Int) -> (r: Double, g: Double, b: Double) {
        guard let cg = image.cgImage else { return (0, 0, 0) }
        var data = [UInt8](repeating: 0, count: 4)
        let ctx = CGContext(
            data: &data, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        )!
        ctx.draw(cg, in: CGRect(x: -x, y: -(cg.height - 1 - y), width: cg.width, height: cg.height))
        return (Double(data[0]) / 255, Double(data[1]) / 255, Double(data[2]) / 255)
    }

    func testTapSelectsOnlyTheTappedWallAndKeepsShadows() async throws {
        let service = WallVisualizerService()
        let session = try await service.prepare(image: makeRoomPhoto())

        let fraction = await service.selectWall(at: CGPoint(x: 0.25, y: 0.5), tolerance: 0.5, in: session)
        XCTAssertGreaterThan(fraction, 0.42, "Should grow across the whole shaded wall")
        XCTAssertLessThan(fraction, 0.55, "Should stop at the edge of the other wall")
        XCTAssertNotNil(session.sampledWallHex)

        let renderedImage = await service.render(session: session, hex: "#24344D", finish: .matte)
        let rendered = try XCTUnwrap(renderedImage)

        let paintedTop = pixel(rendered, x: 100, y: 20)
        let paintedBottom = pixel(rendered, x: 100, y: 280)
        XCTAssertGreaterThan(paintedTop.b, paintedTop.r, "Wall should now be navy")
        XCTAssertGreaterThan(paintedTop.b, paintedBottom.b, "Shadow gradient should be preserved")

        let untouched = pixel(rendered, x: 300, y: 150)
        XCTAssertEqual(untouched.r, 0.76, accuracy: 0.03, "Other wall must keep its color")
        XCTAssertEqual(untouched.b, 0.24, accuracy: 0.03)
    }

    func testUndoAndClear() async throws {
        let service = WallVisualizerService()
        let session = try await service.prepare(image: makeRoomPhoto())
        _ = await service.selectWall(at: CGPoint(x: 0.25, y: 0.5), tolerance: 0.5, in: session)
        _ = await service.selectWall(at: CGPoint(x: 0.75, y: 0.5), tolerance: 0.5, in: session)
        XCTAssertTrue(session.canUndo)

        service.undo(in: session)
        XCTAssertTrue(session.hasSelection)
        service.clearSelection(in: session)
        XCTAssertFalse(session.hasSelection)
        let rendered = await service.render(session: session, hex: "#24344D", finish: .satin)
        XCTAssertNotNil(rendered, "With nothing selected the original photo is returned")
    }
}
