import SwiftUI
import RoomPlan

/// LiDAR room scan (RoomPlan). Measures walls, doors and windows automatically.
struct RoomScanView: View {
    let onComplete: (CapturedRoom) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var model = RoomScanModel()

    var body: some View {
        ZStack(alignment: .bottom) {
            RoomCaptureContainer(model: model)
                .ignoresSafeArea()

            VStack(spacing: 12) {
                if let error = model.errorMessage {
                    Text(error)
                        .font(.footnote)
                        .padding(12)
                        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                } else if model.isScanning {
                    Label("Walk slowly around the room, pointing at each wall, door and window.", systemImage: "figure.walk")
                        .font(.footnote.weight(.medium))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(.ultraThinMaterial, in: Capsule())
                }
                HStack(spacing: 12) {
                    Button("Cancel") {
                        model.stop()
                        dismiss()
                    }
                    .buttonStyle(QuietButtonStyle())

                    if model.isScanning {
                        Button("Finish Scan") { model.stop() }
                            .buttonStyle(PrimaryButtonStyle(fullWidth: false))
                    } else if let room = model.capturedRoom {
                        Button("Use \(room.walls.count) Walls") {
                            onComplete(room)
                            dismiss()
                        }
                        .buttonStyle(PrimaryButtonStyle(fullWidth: false))
                    } else {
                        ProgressView("Processing…")
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 30)
        }
    }
}

@MainActor
@Observable
private final class RoomScanModel {
    weak var captureView: RoomCaptureView?
    var isScanning = true
    var capturedRoom: CapturedRoom?
    var errorMessage: String?

    func stop() {
        guard isScanning else { return }
        isScanning = false
        captureView?.captureSession.stop()
    }
}

private struct RoomCaptureContainer: UIViewRepresentable {
    let model: RoomScanModel

    func makeCoordinator() -> RoomScanCoordinator { RoomScanCoordinator(model: model) }

    func makeUIView(context: Context) -> RoomCaptureView {
        let view = RoomCaptureView(frame: .zero)
        view.delegate = context.coordinator
        model.captureView = view
        view.captureSession.run(configuration: RoomCaptureSession.Configuration())
        return view
    }

    func updateUIView(_ uiView: RoomCaptureView, context: Context) {}
}

/// RoomCaptureViewDelegate inherits NSCoding, so this needs a stable Objective-C name.
@objc(AVlTConnectRoomScanCoordinator)
private final class RoomScanCoordinator: NSObject, RoomCaptureViewDelegate {
    private let model: RoomScanModel?

    init(model: RoomScanModel) {
        self.model = model
        super.init()
    }

    required init?(coder: NSCoder) {
        model = nil
        super.init()
    }

    func encode(with coder: NSCoder) {}

    func captureView(shouldPresent roomDataForProcessing: CapturedRoomData, error: Error?) -> Bool {
        true
    }

    func captureView(didPresent processedResult: CapturedRoom, error: Error?) {
        let model = self.model
        Task { @MainActor in
            model?.capturedRoom = processedResult
            if let error {
                model?.errorMessage = "Scan finished with issues: \(error.localizedDescription)"
            }
        }
    }
}
