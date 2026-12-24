import Foundation
import RoomPlan

/// Converts a LiDAR RoomPlan capture into walls and openings in the project's units.
enum RoomScanService {
    static var isSupported: Bool { RoomCaptureSession.isSupported }

    static func measurements(from room: CapturedRoom, unit: UnitSystem) -> (walls: [Wall], openings: [Opening]) {
        let factor = unit == .feet ? PaintCalculatorEngine.feetPerMeter : 1
        func convert(_ meters: Float) -> Double {
            (Double(meters) * factor * 100).rounded() / 100
        }

        let walls = room.walls.enumerated().map { index, surface in
            Wall(
                id: surface.identifier.uuidString,
                name: "Wall \(index + 1)",
                width: convert(surface.dimensions.x),
                height: convert(surface.dimensions.y)
            )
        }
        let wallIDs = Set(walls.map(\.id))

        func opening(_ surface: CapturedRoom.Surface, type: OpeningType, label: String) -> Opening {
            let parent = surface.parentIdentifier?.uuidString
            return Opening(
                type: type,
                label: label,
                width: convert(surface.dimensions.x),
                height: convert(surface.dimensions.y),
                count: 1,
                wallID: parent.flatMap { wallIDs.contains($0) ? $0 : nil }
            )
        }

        let openings =
            room.doors.map { opening($0, type: .door, label: "Door") }
            + room.windows.map { opening($0, type: .window, label: "Window") }
            + room.openings.map { opening($0, type: .custom, label: "Opening") }

        return (walls, openings)
    }
}
