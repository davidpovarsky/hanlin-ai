import CryptoKit
import Foundation

/// Original passive requirement identities and engine mappings.
/// Computing these values never installs or executes a dependency.
enum SkillRuntimeRequirements {
    typealias C = SkillRuntimeContract

    static func digest(_ bytes: Data) -> String {
        SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
    }

    static func kind(_ engine: C.EngineID) -> RuntimeKind? {
        switch engine {
        case .node: .node
        case .typeScript: .typeScript
        case .python: .localPython
        case .javaScriptCore: .javaScriptCore
        case .shell: .shell
        default: nil
        }
    }

    static func engine(_ kind: RuntimeKind) -> C.EngineID {
        switch kind {
        case .node: .node
        case .typeScript: .typeScript
        case .localPython: .python
        case .javaScriptCore: .javaScriptCore
        case .shell: .shell
        }
    }

    /// A routing suggestion only; the observed engine and requirements must still pass.
    static func suggestedEngine(path: String) -> C.EngineID? {
        switch (path as NSString).pathExtension.lowercased() {
        case "js", "mjs", "cjs": .node
        case "ts": .typeScript
        case "py": .python
        case "sh", "bash": .shell
        default: nil
        }
    }
}
