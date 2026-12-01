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
        return modules
    }
}
