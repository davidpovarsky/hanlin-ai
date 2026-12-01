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
        return modules
    }
}
