import Foundation

extension RuntimeL10n {
    /// Apple capability UI uses the existing SDK bundle and the original
    /// RuntimeLocalizable fallback; no independent locale or resource store.
    public static func appleNative(_ key: String) -> String {
        NSLocalizedString(key, tableName: "AppleNativeLocalizable",
            bundle: HanlinLocalization.bundle, value: string(key), comment: "")
    }
}
