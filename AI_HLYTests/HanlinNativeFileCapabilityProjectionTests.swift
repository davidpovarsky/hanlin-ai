#if canImport(AI_Hanlin) && os(iOS) && !targetEnvironment(macCatalyst)
import HanlinPlatformContracts
import Testing
@testable import AI_Hanlin

@MainActor
@Suite("Native file capability presentation")
struct HanlinNativeFileCapabilityProjectionTests {
    /// Opening the original capture app must describe its output writes without
    /// granting a persistent capture permission or losing a canonical capability.
    @Test func screenCaptureOutputWritesProjectWithoutGrantingCapture() throws {
        let module = HanlinAppleScreenCaptureNativeAppModule()
        let declaration = try #require(
            HanlinAppleScreenCaptureRegistration().descriptor.capabilities.first {
                $0.id.rawValue == "files"
            })
        #expect(declaration.risk == .write)
        let projection = module.capabilityProjection(context: NativeAppContext())
        #expect(projection.diagnostics.isEmpty)
        #expect(Set(projection.supportedRequests.map(\.capability)) == [.screenCapture, .filesWrite])
        let fileRequest = try #require(projection.supportedRequests.first { $0.capability == .filesWrite })
        #expect(fileRequest.reason == declaration.reason.preferredValue(forLocale: "en"))
        #expect(fileRequest.optional == declaration.optional)
        let captureRequest = try #require(
            projection.supportedRequests.first { $0.capability == .screenCapture })
        #expect(NativeCapabilityRegistry.shared.status(for: captureRequest) == .notRequested)
    }
}
#endif
