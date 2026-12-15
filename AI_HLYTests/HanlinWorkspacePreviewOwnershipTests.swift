import Foundation
import Testing
import UIKit
@testable import AI_Hanlin

/// Real original preview-file ownership. No workspace authority, registry or
/// payload implementation is substituted by these filesystem cases.
@MainActor
struct HanlinWorkspacePreviewOwnershipTests {
    @Test func originalPreviewCleanupRemovesItsOwnDirectoryAndKeepsASibling() async throws {
        let manager = FileManager.default, bytes = Data("Original preview bytes".utf8)
        var copy: HanlinWorkspacePreviewCopy? = try await makeCopy(bytes)
        let url = try #require(copy?.url), directory = url.deletingLastPathComponent()
        let sibling = manager.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".txt")
        let independent = Data("Independent sibling".utf8)
        try independent.write(to: sibling, options: .withoutOverwriting)
        defer {
            try? manager.removeItem(at: directory)
            try? manager.removeItem(at: sibling)
        }
        #expect(try Data(contentsOf: url) == bytes)
        copy = nil
        #expect(!manager.fileExists(atPath: directory.path))
        #expect(try Data(contentsOf: sibling) == independent)
    }

    @Test func replacedPreviewDirectoryCannotBecomeCleanupAuthority() async throws {
        let manager = FileManager.default, bytes = Data("Original retained preview".utf8)
        var copy: HanlinWorkspacePreviewCopy? = try await makeCopy(bytes)
        let url = try #require(copy?.url), directory = url.deletingLastPathComponent()
        let moved = manager.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try manager.moveItem(at: directory, to: moved)
        defer {
            try? manager.removeItem(at: directory)
            try? manager.removeItem(at: moved)
        }
        try manager.createDirectory(at: directory, withIntermediateDirectories: false)
        let replacement = directory.appendingPathComponent("Replacement owner.txt")
        let independent = Data("Another owner now occupies the former pathname".utf8)
        try independent.write(to: replacement, options: .withoutOverwriting)
        copy = nil
        #expect(try Data(contentsOf: replacement) == independent)
        #expect(try Data(contentsOf: moved.appendingPathComponent(url.lastPathComponent)) == bytes)
    }

    @Test func replacementPreviewSymlinkCannotBeRetiredByTheOldCopy() async throws {
        let manager = FileManager.default, bytes = Data("Original moved preview".utf8)
        var copy: HanlinWorkspacePreviewCopy? = try await makeCopy(bytes)
        let url = try #require(copy?.url), directory = url.deletingLastPathComponent()
        let moved = manager.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let other = manager.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try manager.moveItem(at: directory, to: moved)
        defer {
            try? manager.removeItem(at: directory)
            try? manager.removeItem(at: moved)
            try? manager.removeItem(at: other)
        }
        try manager.createDirectory(at: other, withIntermediateDirectories: false)
        let independent = Data("The replacement link and its owner must survive".utf8)
        let otherFile = other.appendingPathComponent("Independent.txt")
        try independent.write(to: otherFile, options: .withoutOverwriting)
        try manager.createSymbolicLink(at: directory, withDestinationURL: other)
        copy = nil
        #expect(try manager.destinationOfSymbolicLink(atPath: directory.path) == other.path)
        #expect(try Data(contentsOf: otherFile) == independent)
        #expect(try Data(contentsOf: moved.appendingPathComponent(url.lastPathComponent)) == bytes)
    }

    @Test func nativeShareHandoffsRetainOnlyTheirOwnCleanupOwnersUntilCompletion() {
        final class SyntheticOwner {}
        var first: SyntheticOwner? = SyntheticOwner()
        var second: SyntheticOwner? = SyntheticOwner()
        weak let firstOwner = first
        weak let secondOwner = second
        // Synthetic text keeps this check independent of a file or recipient.
        let firstController = ActivityViewController(activityItems: ["First fixture"], retainedOwner: first)
            .makeActivityController()
        let secondController = ActivityViewController(activityItems: ["Second fixture"], retainedOwner: second)
            .makeActivityController()
        first = nil
        second = nil

        #expect(firstOwner != nil && secondOwner != nil)
        firstController.completionWithItemsHandler?(nil, false, nil, nil)
        #expect(firstOwner == nil && secondOwner != nil)
        secondController.completionWithItemsHandler?(nil, true, nil, nil)
        #expect(secondOwner == nil)
    }

    private func makeCopy(_ bytes: Data) async throws -> HanlinWorkspacePreviewCopy {
        let stream = AsyncThrowingStream<Data, any Error> { continuation in
            continuation.yield(bytes)
            continuation.finish()
        }
        return try await HanlinWorkspacePreviewCopy.write(stream, name: "Original preview.txt")
    }
}
