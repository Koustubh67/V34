import UIKit
import CoreImage
import Vision
import Metal

/// A prepared room photo plus the analysis buffers used for tap-to-paint.
/// Mutated only through `WallVisualizerService`, one call at a time.
final class VisualizationSession: @unchecked Sendable {
    /// Orientation-normalized photo (max 2048 px on the long side).
    let image: UIImage
    let ciImage: CIImage

    // Low-resolution analysis grid.
    let width: Int
    let height: Int
    let labL: [Float]
    let labA: [Float]
    let labB: [Float]
    let linR: [Float]
    let linG: [Float]
    let linB: [Float]
    /// Pixels Vision considers foreground objects (furniture, people, plants).
    let foreground: [Bool]?

    fileprivate(set) var mask: [UInt8]
    fileprivate(set) var history: [[UInt8]] = []
    fileprivate(set) var wallMeanLinear: (r: Double, g: Double, b: Double) = (0.5, 0.5, 0.5)
    fileprivate(set) var sampledWallHex: String?

    var hasSelection: Bool { mask.contains { $0 > 0 } }
    var canUndo: Bool { !history.isEmpty }

    fileprivate init(
        image: UIImage, ciImage: CIImage, width: Int, height: Int,
        labL: [Float], labA: [Float], labB: [Float],
        linR: [Float], linG: [Float], linB: [Float], foreground: [Bool]?
    ) {
        self.image = image
        self.ciImage = ciImage
        self.width = width
        self.height = height
        self.labL = labL
        self.labA = labA
        self.labB = labB
        self.linR = linR
        self.linG = linG
        self.linB = linB
        self.foreground = foreground
        self.mask = [UInt8](repeating: 0, count: width * height)
    }
}

enum VisualizerError: LocalizedError {
    case unreadableImage

    var errorDescription: String? {
        switch self {
        case .unreadableImage: return "This photo couldn't be read. Try a different image."
        }
    }
}

protocol WallVisualizingProtocol: Sendable {
    func prepare(image: UIImage) async throws -> VisualizationSession
    /// Grows a wall region from a tap (normalized 0…1, top-left origin) and adds it to the mask.
    /// Returns the fraction of the photo the new region covers.
    func selectWall(at point: CGPoint, tolerance: Double, in session: VisualizationSession) async -> Double
    func undo(in session: VisualizationSession)
    func clearSelection(in session: VisualizationSession)
    func render(session: VisualizationSession, hex: String, finish: FinishType) async -> UIImage?
}

/// On-device wall segmentation and shadow-preserving recoloring.
///
/// Segmentation is a seeded region grow in CIE Lab on a ~512 px grid: neighbors join the wall when
/// their chroma stays close to the tapped color (lightness may drift so shadows and gradients are
/// kept) and the local step between neighbors is small (so edges, corners and furniture stop the
/// grow). Vision's foreground instance mask is subtracted when available.
///
/// Recoloring keeps the photo's lighting: each pixel's brightness relative to the wall's average
/// becomes a shading map that is multiplied by the new color, then blended back through the mask.
final class WallVisualizerService: WallVisualizingProtocol, @unchecked Sendable {
    private let context: CIContext
    private let maxImageDimension: CGFloat = 2048
    private let analysisDimension: CGFloat = 512

    init() {
        if let device = MTLCreateSystemDefaultDevice() {
            context = CIContext(mtlDevice: device, options: [.cacheIntermediates: false])
        } else {
            context = CIContext(options: [.cacheIntermediates: false])
        }
    }

    // MARK: Prepare

    func prepare(image: UIImage) async throws -> VisualizationSession {
        let maxDimension = maxImageDimension
        let analysisDimension = analysisDimension
        return try await Task.detached(priority: .userInitiated) {
            let normalized = Self.normalize(image, maxDimension: maxDimension)
            guard let cgImage = normalized.cgImage else { throw VisualizerError.unreadableImage }

            let scale = min(1, analysisDimension / CGFloat(max(cgImage.width, cgImage.height)))
            let w = max(1, Int((CGFloat(cgImage.width) * scale).rounded()))
            let h = max(1, Int((CGFloat(cgImage.height) * scale).rounded()))
            guard let rgba = Self.rasterize(cgImage, width: w, height: h) else { throw VisualizerError.unreadableImage }

            let count = w * h
            var linR = [Float](repeating: 0, count: count)
            var linG = [Float](repeating: 0, count: count)
            var linB = [Float](repeating: 0, count: count)
            var labL = [Float](repeating: 0, count: count)
            var labA = [Float](repeating: 0, count: count)
            var labB = [Float](repeating: 0, count: count)

            var lut = [Double](repeating: 0, count: 256)
            for i in 0..<256 { lut[i] = ColorMath.toLinear(Double(i) / 255) }

            for i in 0..<count {
                let r = lut[Int(rgba[i * 4])], g = lut[Int(rgba[i * 4 + 1])], b = lut[Int(rgba[i * 4 + 2])]
                linR[i] = Float(r); linG[i] = Float(g); linB[i] = Float(b)
                let lab = ColorMath.labFromLinear(r: r, g: g, b: b)
                labL[i] = Float(lab.l); labA[i] = Float(lab.a); labB[i] = Float(lab.b)
            }

            // Light 3×3 smoothing suppresses JPEG noise and fine texture before region growing.
            labL = Self.boxBlur(labL, width: w, height: h)
            labA = Self.boxBlur(labA, width: w, height: h)
            labB = Self.boxBlur(labB, width: w, height: h)

            let foreground = Self.foregroundMask(cgImage: cgImage, width: w, height: h)

            return VisualizationSession(
                image: normalized,
                ciImage: CIImage(cgImage: cgImage),
                width: w, height: h,
                labL: labL, labA: labA, labB: labB,
                linR: linR, linG: linG, linB: linB,
                foreground: foreground
            )
        }.value
    }

    private static func normalize(_ image: UIImage, maxDimension: CGFloat) -> UIImage {
        let size = image.size
        let longest = max(size.width, size.height)
        let scale = longest > maxDimension ? maxDimension / longest : 1
        let target = CGSize(width: (size.width * scale).rounded(), height: (size.height * scale).rounded())
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: target, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: target))
        }
    }

    /// Draws into an sRGB RGBA8 buffer. Row 0 is the top of the image.
    private static func rasterize(_ cgImage: CGImage, width: Int, height: Int) -> [UInt8]? {
        var buffer = [UInt8](repeating: 0, count: width * height * 4)
        guard let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        let ok = buffer.withUnsafeMutableBytes { ptr -> Bool in
            guard let ctx = CGContext(
                data: ptr.baseAddress, width: width, height: height, bitsPerComponent: 8,
                bytesPerRow: width * 4, space: space,
                bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
            ) else { return false }
            ctx.interpolationQuality = .high
            ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        return ok ? buffer : nil
    }

    private static func boxBlur(_ src: [Float], width: Int, height: Int) -> [Float] {
        var out = src
        for y in 0..<height {
            for x in 0..<width {
                var sum: Float = 0
                var n: Float = 0
                for dy in -1...1 {
                    let yy = y + dy
                    guard yy >= 0, yy < height else { continue }
                    for dx in -1...1 {
                        let xx = x + dx
                        guard xx >= 0, xx < width else { continue }
                        sum += src[yy * width + xx]
                        n += 1
                    }
                }
                out[y * width + x] = sum / n
            }
        }
        return out
    }

    /// Vision subject-lifting mask (iOS 17+). Returns nil when unavailable (e.g. Simulator).
    private static func foregroundMask(cgImage: CGImage, width: Int, height: Int) -> [Bool]? {
        let request = VNGenerateForegroundInstanceMaskRequest()
        let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
        do {
            try handler.perform([request])
        } catch {
            return nil
        }
        guard let observation = request.results?.first else { return nil }
        let buffer = observation.instanceMask
        guard CVPixelBufferGetPixelFormatType(buffer) == kCVPixelFormatType_OneComponent8 else { return nil }

        CVPixelBufferLockBaseAddress(buffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddress(buffer) else { return nil }
        let mw = CVPixelBufferGetWidth(buffer)
        let mh = CVPixelBufferGetHeight(buffer)
        let rowBytes = CVPixelBufferGetBytesPerRow(buffer)
        let ptr = base.assumingMemoryBound(to: UInt8.self)

        var result = [Bool](repeating: false, count: width * height)
        var any = false
        for y in 0..<height {
            let my = min(mh - 1, y * mh / height)
            for x in 0..<width {
                let mx = min(mw - 1, x * mw / width)
                let isForeground = ptr[my * rowBytes + mx] != 0
                result[y * width + x] = isForeground
                any = any || isForeground
            }
        }
        return any ? result : nil
    }

    // MARK: Select

    func selectWall(at point: CGPoint, tolerance: Double, in session: VisualizationSession) async -> Double {
        await Task.detached(priority: .userInitiated) {
            Self.grow(at: point, tolerance: tolerance, session: session)
        }.value
    }

    private static func grow(at point: CGPoint, tolerance: Double, session s: VisualizationSession) -> Double {
        let w = s.width, h = s.height, count = w * h
        let sx = min(max(Int(point.x * CGFloat(w)), 0), w - 1)
        let sy = min(max(Int(point.y * CGFloat(h)), 0), h - 1)
        let seed = sy * w + sx

        // Average a 5×5 patch around the tap as the reference wall color.
        var sL: Float = 0, sA: Float = 0, sB: Float = 0, n: Float = 0
        for dy in -2...2 {
            for dx in -2...2 {
                let x = sx + dx, y = sy + dy
                guard x >= 0, x < w, y >= 0, y < h else { continue }
                let i = y * w + x
                sL += s.labL[i]; sA += s.labA[i]; sB += s.labB[i]; n += 1
            }
        }
        sL /= n; sA /= n; sB /= n

        let t = Float(min(max(tolerance, 0), 1))
        let tolChroma: Float = 7 + 16 * t
        let tolLightness: Float = 25 + 35 * t
        let stepLightness: Float = 1.2 + 3.3 * t
        let stepChroma: Float = 1.2 + 2.8 * t

        // Ignore Vision's foreground unless the user tapped on it.
        let blocked: [Bool]? = {
            guard let fg = s.foreground, !fg[seed] else { return nil }
            return fg
        }()

        var region = [Bool](repeating: false, count: count)
        var queue = [Int32]()
        queue.reserveCapacity(count / 4)
        region[seed] = true
        queue.append(Int32(seed))
        var head = 0

        while head < queue.count {
            let c = Int(queue[head])
            head += 1
            let cx = c % w, cy = c / w
            let cL = s.labL[c], cA = s.labA[c], cB = s.labB[c]

            for (dx, dy) in [(1, 0), (-1, 0), (0, 1), (0, -1)] {
                let nx = cx + dx, ny = cy + dy
                guard nx >= 0, nx < w, ny >= 0, ny < h else { continue }
                let ni = ny * w + nx
                if region[ni] { continue }
                if let blocked, blocked[ni] { continue }

                let nL = s.labL[ni], nA = s.labA[ni], nB = s.labB[ni]
                let daSeed = nA - sA, dbSeed = nB - sB
                guard daSeed * daSeed + dbSeed * dbSeed <= tolChroma * tolChroma,
                      abs(nL - sL) <= tolLightness,
                      abs(nL - cL) <= stepLightness else { continue }
                let daStep = nA - cA, dbStep = nB - cB
                guard daStep * daStep + dbStep * dbStep <= stepChroma * stepChroma else { continue }

                region[ni] = true
                queue.append(Int32(ni))
            }
        }

        fillSmallHoles(&region, width: w, height: h, maxHoleFraction: 0.004)

        var newMask = s.mask
        var added = 0
        for i in 0..<count where region[i] {
            if newMask[i] == 0 { added += 1 }
            newMask[i] = 255
        }
        guard added > 0 else { return 0 }

        s.history.append(s.mask)
        if s.history.count > 20 { s.history.removeFirst() }
        s.mask = newMask
        updateWallStatistics(s)
        return Double(region.lazy.filter { $0 }.count) / Double(count)
    }

    /// Fills enclosed gaps (outlets, texture speckles) smaller than `maxHoleFraction` of the photo.
    private static func fillSmallHoles(_ region: inout [Bool], width w: Int, height h: Int, maxHoleFraction: Double) {
        let count = w * h
        let maxHole = Int(Double(count) * maxHoleFraction)
        var visited = region
        var stack = [Int]()
        var component = [Int]()

        for start in 0..<count where !visited[start] {
            visited[start] = true
            stack.append(start)
            component.removeAll(keepingCapacity: true)
            var touchesBorder = false

            while let c = stack.popLast() {
                component.append(c)
                let cx = c % w, cy = c / w
                if cx == 0 || cy == 0 || cx == w - 1 || cy == h - 1 { touchesBorder = true }
                for (dx, dy) in [(1, 0), (-1, 0), (0, 1), (0, -1)] {
                    let nx = cx + dx, ny = cy + dy
                    guard nx >= 0, nx < w, ny >= 0, ny < h else { continue }
                    let ni = ny * w + nx
                    if !visited[ni] {
                        visited[ni] = true
                        stack.append(ni)
                    }
                }
            }

            if !touchesBorder && component.count <= maxHole {
                for i in component { region[i] = true }
            }
        }
    }

    private static func updateWallStatistics(_ s: VisualizationSession) {
        var r = 0.0, g = 0.0, b = 0.0, n = 0.0
        for i in 0..<(s.width * s.height) where s.mask[i] > 0 {
            r += Double(s.linR[i]); g += Double(s.linG[i]); b += Double(s.linB[i]); n += 1
        }
        guard n > 0 else {
            s.sampledWallHex = nil
            return
        }
        let mean = (r: r / n, g: g / n, b: b / n)
        s.wallMeanLinear = mean
        func toSRGB(_ c: Double) -> Double { c <= 0.0031308 ? 12.92 * c : 1.055 * pow(c, 1 / 2.4) - 0.055 }
        s.sampledWallHex = ColorMath.hex(from: ColorMath.RGB(r: toSRGB(mean.r), g: toSRGB(mean.g), b: toSRGB(mean.b)))
    }

    func undo(in session: VisualizationSession) {
        guard let previous = session.history.popLast() else { return }
        session.mask = previous
        Self.updateWallStatistics(session)
    }

    func clearSelection(in session: VisualizationSession) {
        guard session.hasSelection else { return }
        session.history.append(session.mask)
        session.mask = [UInt8](repeating: 0, count: session.width * session.height)
        Self.updateWallStatistics(session)
    }

    /// Average color of the selected wall in the original photo, as hex.
    func sampledWallHex(in session: VisualizationSession) -> String? {
        session.sampledWallHex
    }

    // MARK: Render

    func render(session: VisualizationSession, hex: String, finish: FinishType) async -> UIImage? {
        let context = self.context
        return await Task.detached(priority: .userInitiated) {
            Self.renderSync(session: session, hex: hex, finish: finish, context: context)
        }.value
    }

    private static func renderSync(session s: VisualizationSession, hex: String, finish: FinishType, context: CIContext) -> UIImage? {
        guard s.hasSelection, let rgb = ColorMath.rgb(fromHex: hex) else { return s.image }
        let original = s.ciImage
        let extent = original.extent
        let target = ColorMath.linearComponents(rgb)
        let mean = s.wallMeanLinear

        // Shading map: brightness relative to the wall's average (1.0 = average wall pixel).
        // Mostly luminance-based; on neutral walls a little per-channel ratio keeps warm/cool light casts.
        let meanLuma = max(0.2126 * mean.r + 0.7152 * mean.g + 0.0722 * mean.b, 0.015)
        let channelMin = min(mean.r, mean.g, mean.b), channelMax = max(mean.r, mean.g, mean.b, 1e-6)
        let alpha = channelMin / channelMax > 0.35 ? 0.75 : 1.0
        func row(_ channelMean: Double, _ index: Int) -> CIVector {
            let lr = alpha * 0.2126 / meanLuma, lg = alpha * 0.7152 / meanLuma, lb = alpha * 0.0722 / meanLuma
            let own = (1 - alpha) / max(channelMean, 0.015)
            return CIVector(
                x: CGFloat(lr + (index == 0 ? own : 0)),
                y: CGFloat(lg + (index == 1 ? own : 0)),
                z: CGFloat(lb + (index == 2 ? own : 0)),
                w: 0
            )
        }
        let shading = original.applyingFilter("CIColorMatrix", parameters: [
            "inputRVector": row(mean.r, 0),
            "inputGVector": row(mean.g, 1),
            "inputBVector": row(mean.b, 2),
            "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 1),
            "inputBiasVector": CIVector(x: 0, y: 0, z: 0, w: 0),
        ])

        // Finish: matte flattens contrast, glossier finishes add contrast and a soft sheen.
        let (power, sheen): (Double, Double) = {
            switch finish {
            case .matte: return (0.82, 0)
            case .eggshell: return (0.9, 0.06)
            case .satin: return (1.0, 0.12)
            case .semiGloss: return (1.08, 0.2)
            }
        }()
        let shaped = shading.applyingFilter("CIGammaAdjust", parameters: ["inputPower": power])

        var painted = shaped.applyingFilter("CIColorMatrix", parameters: [
            "inputRVector": CIVector(x: CGFloat(target.r), y: 0, z: 0, w: 0),
            "inputGVector": CIVector(x: 0, y: CGFloat(target.g), z: 0, w: 0),
            "inputBVector": CIVector(x: 0, y: 0, z: CGFloat(target.b), w: 0),
            "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 1),
            "inputBiasVector": CIVector(x: 0, y: 0, z: 0, w: 0),
        ])

        if sheen > 0 {
            let s = CGFloat(sheen * 2)
            let highlight = shading
                .applyingFilter("CIColorMatrix", parameters: [
                    "inputRVector": CIVector(x: s, y: 0, z: 0, w: 0),
                    "inputGVector": CIVector(x: 0, y: s, z: 0, w: 0),
                    "inputBVector": CIVector(x: 0, y: 0, z: s, w: 0),
                    "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 1),
                    "inputBiasVector": CIVector(x: -s * 1.05, y: -s * 1.05, z: -s * 1.05, w: 0),
                ])
                .applyingFilter("CIColorClamp")
            painted = highlight.applyingFilter("CIScreenBlendMode", parameters: [kCIInputBackgroundImageKey: painted])
        }
        painted = painted.applyingFilter("CIColorClamp")

        guard let maskImage = makeMaskImage(s, extent: extent) else { return s.image }
        let composite = painted.applyingFilter("CIBlendWithMask", parameters: [
            kCIInputBackgroundImageKey: original,
            kCIInputMaskImageKey: maskImage,
        ]).cropped(to: extent)

        guard let cg = context.createCGImage(composite, from: extent) else { return nil }
        return UIImage(cgImage: cg)
    }

    /// Upscales the analysis mask to the photo and feathers its edge.
    private static func makeMaskImage(_ s: VisualizationSession, extent: CGRect) -> CIImage? {
        let data = Data(s.mask) as CFData
        guard let provider = CGDataProvider(data: data),
              let cg = CGImage(
                width: s.width, height: s.height, bitsPerComponent: 8, bitsPerPixel: 8,
                bytesPerRow: s.width, space: CGColorSpaceCreateDeviceGray(),
                bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.none.rawValue),
                provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent
              ) else { return nil }
        let sx = extent.width / CGFloat(s.width)
        let sy = extent.height / CGFloat(s.height)
        return CIImage(cgImage: cg)
            .samplingLinear()
            .transformed(by: CGAffineTransform(scaleX: sx, y: sy))
            .clampedToExtent()
            .applyingGaussianBlur(sigma: Double(max(sx, sy)) * 0.6)
            .cropped(to: extent)
    }
}
