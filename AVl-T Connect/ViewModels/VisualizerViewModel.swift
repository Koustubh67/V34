import UIKit
import Observation

/// Drives the photo visualizer: photo loading, tap-to-paint, color/finish selection,
/// before/after comparison and the hand-off to the calculator.
@MainActor
@Observable
final class VisualizerViewModel {
    enum Mode: String, CaseIterable, Identifiable {
        case paint = "Paint"
        case compare = "Compare"
        var id: String { rawValue }
    }

    let roomID: String
    private let visualizer: any WallVisualizingProtocol
    private let imageStore: LocalImageStore
    private let engine: PaintCalculatorEngine
    private let existing: WallVisualization?

    private(set) var originalImage: UIImage?
    private(set) var renderedImage: UIImage?
    private(set) var isPreparing = false
    private(set) var isWorking = false
    private(set) var hint: String?
    private(set) var errorMessage: String?
    private(set) var hasWallSelection = false
    private(set) var canUndo = false
    private(set) var originalWallHex: String?
    private(set) var selectedHex: String
    private(set) var shadeName: String

    var mode: Mode = .paint
    var splitPosition: Double = 0.5
    /// 0 = strict edges, 1 = loose (spreads across more texture and shadow).
    var tolerance: Double = 0.5
    var finish: FinishType {
        didSet { if oldValue != finish { enqueueRender() } }
    }
    var paletteIndex = 0
    var customHex = ""
    var customName = ""

    let palettes = ColorPaletteCatalog.palettes

    @ObservationIgnored private var session: VisualizationSession?
    @ObservationIgnored private var pipeline: Task<Void, Never>?
    @ObservationIgnored private var didAppear = false

    init(
        roomID: String,
        existing: WallVisualization?,
        visualizer: any WallVisualizingProtocol,
        imageStore: LocalImageStore,
        engine: PaintCalculatorEngine
    ) {
        self.roomID = roomID
        self.visualizer = visualizer
        self.imageStore = imageStore
        self.engine = engine
        self.existing = existing
        if let existing, let hex = ColorMath.normalizedHex(existing.selectedHex) {
            selectedHex = hex
            shadeName = existing.shadeName
            finish = existing.finishType
        } else {
            selectedHex = "#A3B18A"
            shadeName = "Sage Green"
            finish = existing?.finishType ?? .eggshell
        }
        if let index = palettes.firstIndex(where: { $0.colors.contains { $0.hex == selectedHex } }) {
            paletteIndex = index
        }
        hint = "Add a photo of your room to preview colors on your own walls."
    }

    // MARK: Derived state

    var displayImage: UIImage? { renderedImage ?? originalImage }
    var isBusy: Bool { isPreparing || isWorking }
    var canCompare: Bool { renderedImage != nil && originalImage != nil }

    var suggestedCondition: SurfaceCondition? {
        engine.suggestedCondition(originalHex: originalWallHex, targetHex: selectedHex)
    }

    var advice: CoatAdvice? {
        guard let condition = suggestedCondition else { return nil }
        return engine.coatAdvice(condition: condition, originalHex: originalWallHex, targetHex: selectedHex)
    }

    var currentPalette: ColorPalette { palettes[min(max(paletteIndex, 0), palettes.count - 1)] }

    // MARK: Lifecycle

    /// Reopens the room's previous photo so the user can repaint it.
    func onAppear() async {
        guard !didAppear else { return }
        didAppear = true
        if let before = imageStore.image(named: existing?.localBeforeImagePath) {
            await load(before)
        }
    }

    // MARK: Photo

    func loadPhoto(data: Data) async {
        guard let image = UIImage(data: data) else {
            errorMessage = "This photo couldn't be opened."
            return
        }
        await load(image)
    }

    func load(_ image: UIImage) async {
        await pipeline?.value
        isPreparing = true
        errorMessage = nil
        hint = "Analyzing your photo…"
        renderedImage = nil
        originalWallHex = nil
        hasWallSelection = false
        canUndo = false
        mode = .paint
        do {
            let prepared = try await visualizer.prepare(image: image)
            session = prepared
            originalImage = prepared.image
            hint = "Tap a wall to paint it. Tap more walls to add them."
        } catch {
            errorMessage = error.localizedDescription
            hint = nil
        }
        isPreparing = false
    }

    // MARK: Painting

    func handleTap(at location: CGPoint, in size: CGSize) {
        guard mode == .paint, session != nil, !isBusy, size.width > 0, size.height > 0 else { return }
        let point = CGPoint(x: location.x / size.width, y: location.y / size.height)
        guard (0...1).contains(point.x), (0...1).contains(point.y) else { return }
        let tolerance = self.tolerance
        enqueue { [weak self] in
            guard let self, let session = self.session else { return }
            let fraction = await self.visualizer.selectWall(at: point, tolerance: tolerance, in: session)
            self.syncSessionState()
            if fraction <= 0 {
                self.hint = "That area is already painted. Tap another wall."
            } else if fraction < 0.01 {
                self.hint = "Only a small patch was found. Increase Spread or tap the middle of the wall."
            } else {
                self.hint = "Looking good! Tap more walls, or tap Compare."
            }
            await self.renderNow()
        }
    }

    func undo() {
        enqueue { [weak self] in
            guard let self, let session = self.session else { return }
            self.visualizer.undo(in: session)
            self.syncSessionState()
            await self.renderNow()
        }
    }

    func clearSelection() {
        enqueue { [weak self] in
            guard let self, let session = self.session else { return }
            self.visualizer.clearSelection(in: session)
            self.syncSessionState()
            self.hint = "Tap a wall to paint it."
            await self.renderNow()
        }
    }

    func select(_ color: PaletteColor) {
        selectedHex = color.hex
        shadeName = color.name
        enqueueRender()
    }

    /// Applies the custom hex / brand shade. Returns false if the hex is invalid.
    @discardableResult
    func applyCustomColor() -> Bool {
        guard let hex = ColorMath.normalizedHex(customHex) else {
            errorMessage = "Enter a 6-digit hex code, like #A3B18A."
            return false
        }
        errorMessage = nil
        selectedHex = hex
        let name = customName.trimmingCharacters(in: .whitespaces)
        shadeName = name.isEmpty ? hex : name
        enqueueRender()
        return true
    }

    func dismissError() {
        errorMessage = nil
    }

    // MARK: Hand-off

    func makeTransfer() async -> VisualizationTransfer {
        await pipeline?.value
        var visualization = WallVisualization(
            selectedHex: selectedHex,
            shadeName: shadeName,
            finishType: finish,
            originalWallHex: originalWallHex
        )
        let store = imageStore
        let roomID = self.roomID
        if let original = originalImage {
            let after = hasWallSelection ? renderedImage : nil
            let names = await Task.detached(priority: .userInitiated) { () -> (String?, String?) in
                let before = try? store.save(original, roomID: roomID, kind: .before)
                let afterName = after.flatMap { try? store.save($0, roomID: roomID, kind: .after) }
                return (before, afterName)
            }.value
            visualization.localBeforeImagePath = names.0
            visualization.localAfterImagePath = names.1
        }
        return VisualizationTransfer(visualization: visualization, suggestedCondition: suggestedCondition)
    }

    // MARK: Private

    /// Serializes all session work so taps, undo and renders never overlap.
    private func enqueue(_ operation: @escaping @MainActor () async -> Void) {
        let previous = pipeline
        pipeline = Task { @MainActor [weak self] in
            await previous?.value
            self?.isWorking = true
            await operation()
            self?.isWorking = false
        }
    }

    private func enqueueRender() {
        guard session != nil else { return }
        enqueue { [weak self] in await self?.renderNow() }
    }

    private func renderNow() async {
        guard let session else { return }
        if !session.hasSelection {
            renderedImage = nil
            if mode == .compare { mode = .paint }
            return
        }
        renderedImage = await visualizer.render(session: session, hex: selectedHex, finish: finish)
    }

    private func syncSessionState() {
        guard let session else { return }
        hasWallSelection = session.hasSelection
        canUndo = session.canUndo
        originalWallHex = session.sampledWallHex
    }
}
