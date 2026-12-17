import ComposableArchitecture
import CoreGraphics

/// A picture of part of the screen, taken for text recognition.
struct OCRImage: @unchecked Sendable {
    let image: CGImage
}

/// Reads text from a rectangle the user drags on the screen.
struct ScreenOCRClient {
    var hasPermission: @Sendable () -> Bool
    var requestPermission: @Sendable () -> Void
    var openPermissionSettings: @Sendable () -> Void
    /// Lets the user drag a rectangle. nil when they press Esc.
    var selectImage: @Sendable () async throws -> OCRImage?
    var recognize: @Sendable (OCRImage) async throws -> String
    /// Loads the text recognizer ahead of time so the first screenshot is fast.
    var warmUp: @Sendable () -> Void
}

extension ScreenOCRClient: DependencyKey {
    static let liveValue = ScreenOCRClient(
        hasPermission: { MainActor.assumeIsolated { ScreenOCR.hasPermission() } },
        requestPermission: { MainActor.assumeIsolated { ScreenOCR.requestPermission() } },
        openPermissionSettings: { MainActor.assumeIsolated { ScreenOCR.openPermissionSettings() } },
        selectImage: { try await ScreenOCR.selectImage().map(OCRImage.init) },
        recognize: { try await ScreenOCR.recognize($0.image) },
        warmUp: { MainActor.assumeIsolated { ScreenOCR.warmUp() } }
    )
    static let testValue = ScreenOCRClient(
        hasPermission: unimplemented("ScreenOCRClient.hasPermission", placeholder: true),
        requestPermission: unimplemented("ScreenOCRClient.requestPermission"),
        openPermissionSettings: unimplemented("ScreenOCRClient.openPermissionSettings"),
        selectImage: unimplemented("ScreenOCRClient.selectImage", placeholder: nil),
        recognize: unimplemented("ScreenOCRClient.recognize", placeholder: ""),
        warmUp: unimplemented("ScreenOCRClient.warmUp")
    )
}

extension DependencyValues {
    var screenOCR: ScreenOCRClient {
        get { self[ScreenOCRClient.self] }
        set { self[ScreenOCRClient.self] = newValue }
    }
}
