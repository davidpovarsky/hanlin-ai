import Foundation

@MainActor
enum BuiltinAppsIndex {
    static func modules() -> [NativeAppModule] {
        var modules: [NativeAppModule] = [
            NativeAppSefariaIndex.module(),
            NativeAppWikipediaIndex.module(),
            NativeAppTextStudioIndex.module()
        ]
        #if os(iOS) && !targetEnvironment(macCatalyst) && canImport(AlarmKit)
        modules.append(HanlinAppleAlarmsNativeAppModule())
        #endif
        #if os(iOS) && !targetEnvironment(macCatalyst) && canImport(PhotosUI)
        modules.append(HanlinApplePhotosNativeAppModule())
        #endif
        #if os(iOS) && !targetEnvironment(macCatalyst) && canImport(Translation)
        modules.append(HanlinAppleTranslationNativeAppModule())
        #endif
        #if os(iOS) && !targetEnvironment(macCatalyst)
        modules.append(HanlinAppleContactsNativeAppModule())
        #if canImport(MessageUI)
        modules.append(HanlinAppleMessageComposeNativeAppModule())
        #endif
        modules.append(HanlinAppleMusicNativeAppModule())
        modules.append(HanlinAppleScreenCaptureNativeAppModule())
        #if canImport(VisionKit) && canImport(UIKit)
        modules.append(HanlinAppleVisionKitNativeAppModule())
        #endif
        #endif
        return modules
    }
}
