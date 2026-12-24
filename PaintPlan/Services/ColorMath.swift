import Foundation

/// Pure color conversions (sRGB ⇄ linear ⇄ CIE Lab) shared by the calculator and visualizer.
enum ColorMath {
    struct RGB: Hashable, Sendable {
        /// Gamma-encoded sRGB components in 0...1.
        var r: Double
        var g: Double
        var b: Double
    }

    struct Lab: Hashable, Sendable {
        var l: Double
        var a: Double
        var b: Double
    }

    // MARK: Hex

    static func rgb(fromHex hex: String) -> RGB? {
        var s = hex.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if s.hasPrefix("#") { s.removeFirst() }
        if s.count == 3 { s = s.map { "\($0)\($0)" }.joined() }
        guard s.count == 6, let value = UInt32(s, radix: 16) else { return nil }
        return RGB(
            r: Double((value >> 16) & 0xFF) / 255,
            g: Double((value >> 8) & 0xFF) / 255,
            b: Double(value & 0xFF) / 255
        )
    }

    static func hex(from rgb: RGB) -> String {
        func byte(_ v: Double) -> Int { Int((min(max(v, 0), 1) * 255).rounded()) }
        return String(format: "#%02X%02X%02X", byte(rgb.r), byte(rgb.g), byte(rgb.b))
    }

    static func normalizedHex(_ hex: String) -> String? {
        rgb(fromHex: hex).map(Self.hex(from:))
    }

    // MARK: Linear / luminance

    static func toLinear(_ c: Double) -> Double {
        c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
    }

    static func linearComponents(_ rgb: RGB) -> (r: Double, g: Double, b: Double) {
        (toLinear(rgb.r), toLinear(rgb.g), toLinear(rgb.b))
    }

    static func relativeLuminance(_ rgb: RGB) -> Double {
        let lin = linearComponents(rgb)
        return 0.2126 * lin.r + 0.7152 * lin.g + 0.0722 * lin.b
    }

    /// True when dark text reads better than light text on this color.
    static func prefersDarkText(hex: String) -> Bool {
        guard let rgb = rgb(fromHex: hex) else { return true }
        return relativeLuminance(rgb) > 0.4
    }

    // MARK: Lab

    static func lab(from rgb: RGB) -> Lab {
        let lin = linearComponents(rgb)
        return labFromLinear(r: lin.r, g: lin.g, b: lin.b)
    }

    static func labFromLinear(r: Double, g: Double, b: Double) -> Lab {
        // sRGB (D65) → XYZ, normalized by the D65 white point.
        let x = (0.4124564 * r + 0.3575761 * g + 0.1804375 * b) / 0.95047
        let y = (0.2126729 * r + 0.7151522 * g + 0.0721750 * b)
        let z = (0.0193339 * r + 0.1191920 * g + 0.9503041 * b) / 1.08883
        func f(_ t: Double) -> Double { t > 0.008856 ? cbrt(t) : (7.787 * t + 16.0 / 116.0) }
        let fx = f(x), fy = f(y), fz = f(z)
        return Lab(l: 116 * fy - 16, a: 500 * (fx - fy), b: 200 * (fy - fz))
    }

    static func lab(fromHex hex: String) -> Lab? {
        rgb(fromHex: hex).map(lab(from:))
    }

    /// CIE76 color difference.
    static func deltaE(_ x: Lab, _ y: Lab) -> Double {
        let dl = x.l - y.l, da = x.a - y.a, db = x.b - y.b
        return (dl * dl + da * da + db * db).squareRoot()
    }
}
