import Foundation

/// Package-relative path rules shared by archive import and native presentation compilation.
public enum HanlinPackagePath {
    public static func normalizedRelativePath(_ value: String) -> String? {
        // Filesystem separators are ASCII bytes, not extended grapheme clusters.
        let normalizedSeparators = value.utf8.map { $0 == 0x5C ? UInt8(0x2F) : $0 }
        var path = normalizedSeparators[...]
        while path.starts(with: [0x2E, 0x2F]) {
            path.removeFirst(2)
        }
        if path.last == 0x2F {
            path.removeLast()
        }
        guard !path.isEmpty,
              path.first != 0x2F,
              !path.contains(0),
              !hasDrivePrefix(String(decoding: path, as: UTF8.self))
        else {
            return nil
        }
        let rawComponents = path.split(separator: 0x2F, omittingEmptySubsequences: false)
        var stack: [String] = []
        for component in rawComponents {
            if component.isEmpty {
                return nil
            }
            if component.elementsEqual([0x2E]) {
                continue
            }
            if component.elementsEqual([0x2E, 0x2E]) {
                guard !stack.isEmpty else {
                    return nil
                }
                stack.removeLast()
            } else {
                stack.append(String(decoding: component, as: UTF8.self))
            }
        }
        guard !stack.isEmpty else { return nil }
        return stack.joined(separator: "/").precomposedStringWithCanonicalMapping
    }

    public static func hasDrivePrefix(_ path: String) -> Bool {
        let scalars = Array(path.unicodeScalars.prefix(3))
        guard scalars.count >= 2 else { return false }
        return CharacterSet.letters.contains(scalars[0]) && scalars[1].value == 58
    }
}
