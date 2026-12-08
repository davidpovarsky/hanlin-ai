import Darwin
import Foundation
import MachO
import HanlinScriptExtensions
import HanlinScriptContracts
import HanlinPlatformContracts

/// Harness diagnostics only. No presentation, transaction, state, or acknowledgement substitute.
@MainActor
enum NativeLinkIdentity {
    static func record() {
        let images = (0..<_dyld_image_count()).compactMap { index -> String? in
            guard let name = _dyld_get_image_name(index) else { return nil }
            return String(cString: name)
        }
        let hostImages = images.filter {
            $0.hasSuffix("/HanlinRequestFileNativeHost.framework/HanlinRequestFileNativeHost")
                || $0.hasSuffix("/libHanlinRequestFileNativeHost.dylib")
        }
        let types: [(String, Any.Type)] = [
            ("HanlinSharedMiniAppRequestFile", HanlinSharedMiniAppRequestFile.self),
            ("HanlinValue", HanlinValue.self),
            ("HanlinNativePresentationMetadata", HanlinNativePresentationMetadata.self)
        ]
        let identities: [[String: Any]] = types.map { name, type in
            let address = unsafeBitCast(type, to: UnsafeRawPointer.self)
            var info = Dl_info()
            let found = dladdr(address, &info) != 0
            let image = found ? info.dli_fname.map { String(cString: $0) } : nil
            return ["type": name, "resolved": found, "image": image as Any? ?? NSNull()]
        }
        let output: [String: Any] = [
            "run": ProcessInfo.processInfo.environment["HANLIN_REQUEST_FILE_ADMISSION_RUN"] ?? "",
            "pid": ProcessInfo.processInfo.processIdentifier,
            "atUTC": ISO8601DateFormatter().string(from: Date()),
            "bundle": Bundle.main.bundleIdentifier ?? "",
            "hostImages": hostImages,
            "typeImages": identities,
            "loadedImages": images
        ]
        do {
            let bytes = try JSONSerialization.data(withJSONObject: output, options: [.prettyPrinted, .sortedKeys])
            let directory = try FileManager.default.url(
                for: .documentDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            try bytes.write(to: directory.appendingPathComponent("native-link-identity.json"), options: .atomic)
            print("HANLIN_REQUEST_FILE_NATIVE_LINK_IDENTITY " + String(decoding: bytes, as: UTF8.self))
        } catch {
            print("HANLIN_REQUEST_FILE_NATIVE_LINK_IDENTITY_ERROR " + String(describing: error))
        }
    }
}
