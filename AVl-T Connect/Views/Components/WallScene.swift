import SwiftUI
import UIKit

extension Color {
    /// "#RRGGBB" for any SwiftUI color (used by the custom color picker).
    var hexString: String {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(self).getRed(&r, green: &g, blue: &b, alpha: &a)
        return String(format: "#%02X%02X%02X", Int((r * 255).rounded()), Int((g * 255).rounded()), Int((b * 255).rounded()))
    }
}

/// The kind of room a shade is previewed in.
enum RoomKind: String, CaseIterable, Identifiable {
    case hall, bedroom, kitchen, balcony, dining

    var id: String { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .hall: return "Living Room"
        case .bedroom: return "Bedroom"
        case .kitchen: return "Kitchen"
        case .balcony: return "Balcony"
        case .dining: return "Dining"
        }
    }

    var symbol: String {
        switch self {
        case .hall: return "sofa.fill"
        case .bedroom: return "bed.double.fill"
        case .kitchen: return "refrigerator.fill"
        case .balcony: return "sun.max.fill"
        case .dining: return "fork.knife"
        }
    }

    /// Picks the closest preview for a room name like "Master Bedroom".
    static func inferred(from name: String) -> RoomKind {
        let n = name.lowercased()
        if n.contains("bed") || n.contains("kid") || n.contains("nursery") { return .bedroom }
        if n.contains("kitchen") { return .kitchen }
        if n.contains("balcony") || n.contains("terrace") || n.contains("patio") { return .balcony }
        if n.contains("dining") { return .dining }
        return .hall
    }
}

/// An illustrated room with the main wall painted in `hex`, so a shade is judged on a wall
/// with window light, furniture and a floor instead of as a flat chip.
struct WallScene: View {
    let hex: String
    var room: RoomKind = .hall
    /// Tiles keep a 4:3 room; the large preview passes false to fill whatever frame it is given.
    var keepsAspect = true

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            ZStack(alignment: .topLeading) {
                // Wall, with light falling in from the window side.
                Color(hex: hex)
                LinearGradient(
                    colors: [.white.opacity(0.22), .white.opacity(0.02), .black.opacity(0.20)],
                    startPoint: .topLeading, endPoint: .bottomTrailing
                )
                RadialGradient(
                    colors: [.white.opacity(0.22), .clear],
                    center: UnitPoint(x: 0.22, y: 0.35), startRadius: 0, endRadius: size.width * 0.55
                )
                switch room {
                case .hall: HallProps(size: size)
                case .bedroom: BedroomProps(size: size)
                case .kitchen: KitchenProps(size: size)
                case .balcony: BalconyProps(size: size)
                case .dining: DiningProps(size: size)
                }
            }
            .frame(width: size.width, height: size.height)
            .clipped()
        }
        .modifier(OptionalAspect(enabled: keepsAspect))
        .accessibilityHidden(true)
    }
}

private struct OptionalAspect: ViewModifier {
    let enabled: Bool
    func body(content: Content) -> some View {
        if enabled { content.aspectRatio(4.0 / 3.0, contentMode: .fit) } else { content }
    }
}

// MARK: - Building blocks (all positions are fractions of the scene)

private struct Block<S: ShapeStyle>: View {
    let size: CGSize
    let x: Double, y: Double, w: Double, h: Double
    var r: Double = 0.01
    var rotation: Double = 0
    var shadow = false
    let fill: S

    var body: some View {
        RoundedRectangle(cornerRadius: size.width * r, style: .continuous)
            .fill(fill)
            .frame(width: size.width * w, height: size.height * h)
            .rotationEffect(.degrees(rotation))
            .shadow(color: .black.opacity(shadow ? 0.22 : 0), radius: size.width * 0.012, y: size.width * 0.008)
            .offset(x: size.width * x, y: size.height * y)
    }
}

private struct Dot: View {
    let size: CGSize
    let x: Double, y: Double, d: Double
    let fill: Color
    var body: some View {
        Ellipse().fill(fill)
            .frame(width: size.width * d, height: size.width * d)
            .offset(x: size.width * x, y: size.height * y)
    }
}

private enum Tone {
    static let white = Color(hex: "#F4F1EA")
    static let cabinet = Color(hex: "#EFEAE2")
    static let wood = LinearGradient(colors: [Color(hex: "#B98E64"), Color(hex: "#8A6644")], startPoint: .top, endPoint: .bottom)
    static let sky = LinearGradient(colors: [Color(hex: "#CFE6F5"), Color(hex: "#F1F8FD")], startPoint: .top, endPoint: .bottom)
    static let art = LinearGradient(colors: [Color(hex: "#D9D2C5"), Color(hex: "#B9AE9B")], startPoint: .top, endPoint: .bottom)
    static let fabric = Color(hex: "#5D636B")
    static let fabricLight = Color(hex: "#7A808A")
    static let cream = Color(hex: "#E8DCC6")
    static let green = Color(hex: "#6FA36A")
    static let leaf = Color(hex: "#8DBB80")
    static let pot = Color(hex: "#B8654A")
}

/// Window with a cross frame.
private struct WindowFrame: View {
    let size: CGSize
    let x: Double, y: Double, w: Double, h: Double
    var body: some View {
        let frame = Tone.white.opacity(0.95)
        ZStack {
            RoundedRectangle(cornerRadius: size.width * 0.012, style: .continuous).fill(frame)
            RoundedRectangle(cornerRadius: size.width * 0.008, style: .continuous).fill(Tone.sky).padding(size.width * 0.012)
            Rectangle().fill(frame).frame(width: size.width * 0.008)
            Rectangle().fill(frame).frame(height: size.width * 0.008)
        }
        .frame(width: size.width * w, height: size.height * h)
        .shadow(color: .black.opacity(0.12), radius: size.width * 0.012, y: size.width * 0.004)
        .offset(x: size.width * x, y: size.height * y)
    }
}

private struct FramedArt: View {
    let size: CGSize
    let x: Double, y: Double, w: Double, h: Double
    var body: some View {
        let ix = 0.012
        let iy = size.height > 0 ? 0.012 * size.width / size.height : 0.012
        ZStack(alignment: .topLeading) {
            Block(size: size, x: 0, y: 0, w: w, h: h, r: 0.006, shadow: true, fill: Tone.white.opacity(0.95))
            Block(size: size, x: ix, y: iy, w: w - 2 * ix, h: h - 2 * iy, r: 0.004, fill: Tone.art)
        }
        .offset(x: size.width * x, y: size.height * y)
    }
}

private struct Floor: View {
    let size: CGSize
    let top: Double
    var fill: AnyShapeStyle = AnyShapeStyle(Tone.wood)
    var body: some View {
        ZStack(alignment: .topLeading) {
            Block(size: size, x: 0, y: top - 0.035, w: 1, h: 0.035, r: 0, fill: Tone.white)
            Block(size: size, x: 0, y: top, w: 1, h: 1 - top, r: 0, fill: fill)
            Block(size: size, x: 0, y: top, w: 1, h: 0.05, r: 0,
                  fill: LinearGradient(colors: [.black.opacity(0.22), .clear], startPoint: .top, endPoint: .bottom))
        }
    }
}

// MARK: - Rooms

private struct HallProps: View {
    let size: CGSize
    var body: some View {
        let f = 0.78
        ZStack(alignment: .topLeading) {
            WindowFrame(size: size, x: 0.08, y: 0.14, w: 0.26, h: 0.42)
            FramedArt(size: size, x: 0.66, y: 0.16, w: 0.17, h: 0.25)
            Floor(size: size, top: f)
            Block(size: size, x: 0.44, y: f - 0.27, w: 0.46, h: 0.27, r: 0.03, shadow: true, fill: Tone.fabric)
            Block(size: size, x: 0.42, y: f - 0.08, w: 0.5, h: 0.15, r: 0.025, shadow: true, fill: Tone.fabricLight)
            Block(size: size, x: 0.5, y: f - 0.2, w: 0.09, h: 0.12, r: 0.012, rotation: -8, fill: Tone.cream)
        }
    }
}

private struct BedroomProps: View {
    let size: CGSize
    var body: some View {
        let f = 0.80
        ZStack(alignment: .topLeading) {
            WindowFrame(size: size, x: 0.07, y: 0.14, w: 0.2, h: 0.4)
            // Curtains
            Block(size: size, x: 0.045, y: 0.1, w: 0.05, h: 0.58, r: 0.01, fill: Tone.cream.opacity(0.95))
            Block(size: size, x: 0.25, y: 0.1, w: 0.05, h: 0.58, r: 0.01, fill: Tone.cream.opacity(0.95))
            FramedArt(size: size, x: 0.5, y: 0.1, w: 0.14, h: 0.2)
            FramedArt(size: size, x: 0.68, y: 0.1, w: 0.14, h: 0.2)
            Floor(size: size, top: f)
            // Bed: headboard, base, blanket, pillows
            Block(size: size, x: 0.38, y: f - 0.42, w: 0.54, h: 0.36, r: 0.03, shadow: true, fill: Color(hex: "#8A6F5A"))
            Block(size: size, x: 0.36, y: f - 0.2, w: 0.58, h: 0.2, r: 0.02, shadow: true, fill: Color(hex: "#EDE8E0"))
            Block(size: size, x: 0.36, y: f - 0.12, w: 0.58, h: 0.13, r: 0.02, fill: Color(hex: "#9AA7B5"))
            Block(size: size, x: 0.42, y: f - 0.27, w: 0.2, h: 0.09, r: 0.02, fill: Color.white.opacity(0.95))
            Block(size: size, x: 0.65, y: f - 0.27, w: 0.2, h: 0.09, r: 0.02, fill: Color.white.opacity(0.95))
            // Nightstand and lamp
            Block(size: size, x: 0.27, y: f - 0.15, w: 0.08, h: 0.14, r: 0.01, shadow: true, fill: Color(hex: "#8A6F5A"))
            Block(size: size, x: 0.295, y: f - 0.25, w: 0.03, h: 0.1, r: 0.004, fill: Tone.fabric)
            Block(size: size, x: 0.275, y: f - 0.34, w: 0.07, h: 0.1, r: 0.012, fill: Tone.cream)
        }
    }
}

private struct KitchenProps: View {
    let size: CGSize
    var body: some View {
        let f = 0.86
        ZStack(alignment: .topLeading) {
            // Backsplash tiles between counter and wall cabinets
            Block(size: size, x: 0, y: 0.46, w: 1, h: 0.16, r: 0, fill: Tone.white.opacity(0.9))
            ForEach(1..<10, id: \.self) { i in
                Block(size: size, x: Double(i) * 0.1, y: 0.46, w: 0.004, h: 0.16, r: 0, fill: Color.black.opacity(0.08))
            }
            Block(size: size, x: 0, y: 0.54, w: 1, h: 0.004, r: 0, fill: Color.black.opacity(0.08))
            WindowFrame(size: size, x: 0.08, y: 0.1, w: 0.28, h: 0.32)
            // Wall cabinets
            Block(size: size, x: 0.5, y: 0.07, w: 0.46, h: 0.3, r: 0.008, shadow: true, fill: Tone.cabinet)
            Block(size: size, x: 0.73, y: 0.07, w: 0.004, h: 0.3, r: 0, fill: Color.black.opacity(0.12))
            Block(size: size, x: 0.71, y: 0.3, w: 0.012, h: 0.05, r: 0.004, fill: Color(hex: "#9C9A94"))
            Block(size: size, x: 0.745, y: 0.3, w: 0.012, h: 0.05, r: 0.004, fill: Color(hex: "#9C9A94"))
            // Counter, base cabinets, floor
            Floor(size: size, top: f, fill: AnyShapeStyle(Color(hex: "#C9C5BE")))
            Block(size: size, x: 0, y: 0.62, w: 1, h: 0.04, r: 0, fill: Color(hex: "#4D4F53"))
            Block(size: size, x: 0, y: 0.66, w: 1, h: f - 0.66, r: 0, fill: Tone.cabinet)
            ForEach(1..<4, id: \.self) { i in
                Block(size: size, x: Double(i) * 0.25, y: 0.66, w: 0.004, h: f - 0.66, r: 0, fill: Color.black.opacity(0.12))
                Block(size: size, x: Double(i) * 0.25 - 0.03, y: 0.69, w: 0.012, h: 0.05, r: 0.004, fill: Color(hex: "#9C9A94"))
            }
            // Faucet
            Block(size: size, x: 0.2, y: 0.5, w: 0.012, h: 0.12, r: 0.004, fill: Color(hex: "#B5B8BD"))
            Block(size: size, x: 0.2, y: 0.5, w: 0.05, h: 0.012, r: 0.004, fill: Color(hex: "#B5B8BD"))
        }
    }
}

private struct BalconyProps: View {
    let size: CGSize
    var body: some View {
        let f = 0.8
        ZStack(alignment: .topLeading) {
            // Open side with sky, trees and a railing
            Block(size: size, x: 0.42, y: 0.08, w: 0.54, h: f - 0.08, r: 0.012, fill: Tone.white.opacity(0.95))
            Block(size: size, x: 0.44, y: 0.1, w: 0.5, h: f - 0.12, r: 0.008, fill: Tone.sky)
            Dot(size: size, x: 0.5, y: 0.42, d: 0.2, fill: Tone.green)
            Dot(size: size, x: 0.64, y: 0.38, d: 0.26, fill: Tone.leaf)
            Dot(size: size, x: 0.78, y: 0.44, d: 0.18, fill: Tone.green)
            Block(size: size, x: 0.44, y: 0.6, w: 0.5, h: f - 0.62, r: 0.004, fill: Color(hex: "#B7D9A8").opacity(0.8))
            ForEach(0..<11, id: \.self) { i in
                Block(size: size, x: 0.455 + Double(i) * 0.045, y: 0.5, w: 0.008, h: f - 0.5, r: 0.002, fill: Color(hex: "#2C2F33"))
            }
            Block(size: size, x: 0.44, y: 0.49, w: 0.5, h: 0.018, r: 0.004, fill: Color(hex: "#2C2F33"))
            Floor(size: size, top: f, fill: AnyShapeStyle(LinearGradient(colors: [Color(hex: "#C98467"), Color(hex: "#A8644B")], startPoint: .top, endPoint: .bottom)))
            // Plants and a small table
            Block(size: size, x: 0.06, y: f - 0.12, w: 0.1, h: 0.12, r: 0.01, shadow: true, fill: Tone.pot)
            Dot(size: size, x: 0.04, y: f - 0.34, d: 0.14, fill: Tone.green)
            Dot(size: size, x: 0.1, y: f - 0.4, d: 0.12, fill: Tone.leaf)
            Dot(size: size, x: 0.02, y: f - 0.26, d: 0.11, fill: Tone.leaf)
            Block(size: size, x: 0.5, y: f - 0.17, w: 0.16, h: 0.022, r: 0.01, shadow: true, fill: Color(hex: "#3E4247"))
            Block(size: size, x: 0.572, y: f - 0.15, w: 0.012, h: 0.14, r: 0.002, fill: Color(hex: "#3E4247"))
            Block(size: size, x: 0.53, y: f - 0.014, w: 0.1, h: 0.014, r: 0.006, fill: Color(hex: "#3E4247"))
        }
    }
}

private struct DiningProps: View {
    let size: CGSize
    var body: some View {
        let f = 0.8
        ZStack(alignment: .topLeading) {
            // Pendant lamp
            Block(size: size, x: 0.497, y: 0, w: 0.005, h: 0.14, r: 0, fill: Color.black.opacity(0.55))
            Block(size: size, x: 0.42, y: 0.13, w: 0.16, h: 0.07, r: 0.04, shadow: true, fill: Color(hex: "#D6B25E"))
            FramedArt(size: size, x: 0.3, y: 0.24, w: 0.4, h: 0.2)
            Floor(size: size, top: f)
            // Chairs
            Block(size: size, x: 0.2, y: f - 0.3, w: 0.09, h: 0.26, r: 0.012, fill: Tone.fabric)
            Block(size: size, x: 0.71, y: f - 0.3, w: 0.09, h: 0.26, r: 0.012, fill: Tone.fabric)
            // Table
            Block(size: size, x: 0.24, y: f - 0.2, w: 0.52, h: 0.03, r: 0.008, shadow: true, fill: Color(hex: "#8A6644"))
            Block(size: size, x: 0.28, y: f - 0.17, w: 0.014, h: 0.17, r: 0.002, fill: Color(hex: "#6E4F33"))
            Block(size: size, x: 0.706, y: f - 0.17, w: 0.014, h: 0.17, r: 0.002, fill: Color(hex: "#6E4F33"))
            // Table setting
            Block(size: size, x: 0.32, y: f - 0.215, w: 0.08, h: 0.014, r: 0.006, fill: Color.white.opacity(0.95))
            Block(size: size, x: 0.6, y: f - 0.215, w: 0.08, h: 0.014, r: 0.006, fill: Color.white.opacity(0.95))
            Block(size: size, x: 0.47, y: f - 0.3, w: 0.05, h: 0.1, r: 0.01, fill: Tone.green)
        }
    }
}

// MARK: - Tile

/// A room preview with the shade's name underneath: the unit shown in color grids.
struct WallTile: View {
    let color: PaletteColor
    let isSelected: Bool
    var room: RoomKind = .hall

    var body: some View {
        VStack(spacing: 0) {
            WallScene(hex: color.hex, room: room)
                .overlay(alignment: .topTrailing) {
                    if isSelected {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.title3)
                            .symbolRenderingMode(.palette)
                            .foregroundStyle(.white, Color.accentColor)
                            .padding(6)
                            .transition(.scale.combined(with: .opacity))
                    }
                }
            VStack(alignment: .leading, spacing: 1) {
                Text(color.name)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Text(color.hex)
                    .font(.caption2.monospaced())
                    .foregroundStyle(Theme.textSecondary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.card)
        }
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(isSelected ? Color.accentColor : Theme.hairline, lineWidth: isSelected ? 2.5 : 1)
        }
        .animation(.snappy, value: isSelected)
    }
}
