import Foundation
import CryptoKit

/// A source navigation snapshot. Property editing and installation remain in
/// the original inspector, project save path, and package pipeline.
struct MiniAppsComponentOutline: Decodable, Sendable {
    struct Entry: Decodable, Hashable, Identifiable, Sendable {
        let id: String
        let kind: String
        let name: String
        let start: Int
        let length: Int
        let selectionStart: Int
        let parentID: String?
        let packageName: String
        let packageVersion: String
        let editablePropertyCount: Int
        let unsupportedPropertyCount: Int
    }

    struct Node: Identifiable, Sendable {
        let entry: Entry
        var children: [Node]?
        var id: String { entry.id }
    }

    enum Failure: Error, Equatable {
        case unavailable
        case staleSource
        case invalidOutline
        case unknownComponent
    }

    let schemaVersion: Int
    let file: String
    let version: Int
    let engine: String
    let sourceSHA256: String
    let status: String
    let reasonCode: String?
    let nodes: [Entry]
    let unsupportedNodeCount: Int

    func tree(source: String, file currentFile: String, version currentVersion: Int,
              engine currentEngine: String) throws -> [Node] {
        try validate(source: source, file: currentFile, version: currentVersion, engine: currentEngine)
        var children: [String: [Node]] = [:]
        var roots: [Node] = []
        for entry in nodes.reversed() {
            let nested = children[entry.id]
            let node = Node(entry: entry, children: nested?.isEmpty == false ? nested : nil)
            if let parent = entry.parentID { children[parent, default: []].insert(node, at: 0) }
            else { roots.insert(node, at: 0) }
        }
        return roots
    }

    func selection(for id: String, source: String, file currentFile: String,
                   version currentVersion: Int, engine currentEngine: String) throws -> NSRange {
        try validate(source: source, file: currentFile, version: currentVersion, engine: currentEngine)
        guard let entry = nodes.first(where: { $0.id == id }) else { throw Failure.unknownComponent }
        // Selecting a component only moves the original editor's caret.
        return NSRange(location: entry.selectionStart, length: 0)
    }

    private func validate(source: String, file currentFile: String, version currentVersion: Int,
                          engine currentEngine: String) throws {
        guard schemaVersion == 1, status == "supported", ["expo", "nativescript"].contains(engine) else {
            throw Failure.unavailable
        }
        guard version == currentVersion, version >= 0,
              file.utf8.elementsEqual(currentFile.utf8), engine == currentEngine,
              sourceSHA256 == Self.digest(source) else { throw Failure.staleSource }
        guard unsupportedNodeCount >= 0 else { throw Failure.invalidOutline }
        var accepted: [String: Entry] = [:]
        var previousStart = -1
        var ancestry: [Entry] = []
        let sourceCount = source.utf16.count
        for entry in nodes {
            guard Self.isDigest(entry.id), accepted[entry.id] == nil, !entry.name.isEmpty,
                  !entry.packageName.isEmpty, !entry.packageVersion.isEmpty,
                  entry.editablePropertyCount >= 0, entry.unsupportedPropertyCount >= 0,
                  entry.start > previousStart, entry.start >= 0, entry.start < sourceCount,
                  entry.length > 0, entry.length <= sourceCount - entry.start,
                  entry.selectionStart >= entry.start,
                  entry.selectionStart < entry.start + entry.length,
                  Range(NSRange(location: entry.start, length: entry.length), in: source) != nil,
                  Range(NSRange(location: entry.selectionStart, length: 0), in: source) != nil,
                  (engine == "expo" && entry.kind == "expo-jsx")
                    || (engine == "nativescript" && entry.kind == "nativescript-property") else {
                throw Failure.invalidOutline
            }
            if engine == "expo" {
                while let last = ancestry.last, entry.start >= last.start + last.length { ancestry.removeLast() }
                if let parent = ancestry.last {
                    guard entry.parentID == parent.id,
                          entry.start + entry.length < parent.start + parent.length else {
                        throw Failure.invalidOutline
                    }
                } else if entry.parentID != nil { throw Failure.invalidOutline }
                ancestry.append(entry)
            } else if entry.parentID != nil { throw Failure.invalidOutline }
            accepted[entry.id] = entry
            previousStart = entry.start
        }
    }

    private static func digest(_ value: String) -> String {
        SHA256.hash(data: Data(value.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    private static func isDigest(_ value: String) -> Bool {
        value.utf8.count == 64 && value.utf8.allSatisfy {
            (48...57).contains($0) || (97...102).contains($0)
        }
    }
}

extension MiniAppsComponentOutline.Node {
    func matching(_ query: String) -> Self? {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty || entry.name.localizedStandardContains(trimmed)
            || entry.packageName.localizedStandardContains(trimmed) { return self }
        let matches = children?.compactMap { $0.matching(trimmed) } ?? []
        return matches.isEmpty ? nil : Self(entry: entry, children: matches)
    }
}
