#if canImport(UIKit) && canImport(SwiftUI)
import Foundation
import SwiftUI
import Testing
import UIKit
import HanlinChatUI

/// Requires a real foreground UIKit test host with at least 352pt of safe-area
/// width. Observers measure the public component before its parent-width wrapper;
/// they neither replace its renderer nor calculate a substitute component size.
@Suite(.serialized)
@MainActor
struct HanlinMessageDocumentAttachmentLayoutTests {
    @Test(arguments: [false, true], [1, 3])
    func cardsFollowParentWidthAndRetainOriginalCap(
        temporaryRecord: Bool,
        documentCount: Int
    ) async throws {
        for direction in [LayoutDirection.leftToRight, .rightToLeft] {
            let receipt = GeometryReceipt()
            let fixture = DocumentFixture(
                documents: makeDocuments(count: documentCount),
                temporaryRecord: temporaryRecord,
                direction: direction,
                usesIdealWidth: false,
                receipt: receipt
            )
            try await withHostedAttachment(fixture, initialWidth: 160) { host, widthConstraint in
                let mountedView = host.view
                var originalHeight: CGFloat?
                let poses: [(parent: CGFloat, attachment: CGFloat)] = [
                    (160, 160), (320, 192), (120, 120)
                ]
                // Resize the same UIKit host; never replace its SwiftUI root view.
                for pose in poses {
                    widthConstraint.constant = pose.parent
                    let snapshot = try await settledGeometry(
                        in: host,
                        receipt: receipt,
                        hostWidth: pose.parent
                    )
                    #expect(host.view === mountedView)
                    assertContainedGeometry(snapshot, direction: direction)
                    #expect(abs(snapshot.component.width - pose.attachment) <= 1)
                    if let originalHeight {
                        #expect(abs(snapshot.component.height - originalHeight) <= 1)
                    } else {
                        originalHeight = snapshot.component.height
                    }
                    try recordGeometry(
                        snapshot,
                        host: host,
                        scenario: "parent-resize",
                        temporaryRecord: temporaryRecord,
                        documentCount: documentCount,
                        direction: direction
                    )
                }
            }
        }
    }

    @Test(arguments: [false, true], [1, 3])
    func unspecifiedWidthRetainsOriginalIdealWidth(
        temporaryRecord: Bool,
        documentCount: Int
    ) async throws {
        for direction in [LayoutDirection.leftToRight, .rightToLeft] {
            let receipt = GeometryReceipt()
            let fixture = DocumentFixture(
                documents: makeDocuments(count: documentCount),
                temporaryRecord: temporaryRecord,
                direction: direction,
                usesIdealWidth: true,
                receipt: receipt
            )
            try await withHostedAttachment(fixture, initialWidth: 320) { host, _ in
                let snapshot = try await settledGeometry(in: host, receipt: receipt, hostWidth: 320)
                assertContainedGeometry(snapshot, direction: direction)
                // Original 180pt card plus its unchanged two 6pt outer insets.
                // The one-document case is deliberately the short basename "a".
                #expect(abs(snapshot.component.width - 192) <= 1)
                try recordGeometry(
                    snapshot,
                    host: host,
                    scenario: "unspecified-ideal",
                    temporaryRecord: temporaryRecord,
                    documentCount: documentCount,
                    direction: direction
                )
            }
        }
    }

    @MainActor
    private final class GeometryReceipt {
        var component: CGRect?
        var parent: CGRect?
    }

    private struct GeometrySnapshot: Equatable {
        let component: CGRect
        let parent: CGRect
    }

    private struct DocumentFixture: View {
        let documents: [URL]
        let temporaryRecord: Bool
        let direction: LayoutDirection
        let usesIdealWidth: Bool
        let receipt: GeometryReceipt

        var body: some View {
            attachment
                .frame(minWidth: 0, maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                .background {
                    Color.clear
                        .onGeometryChange(for: CGRect.self) { proxy in
                            proxy.frame(in: .global)
                        } action: { frame in
                            receipt.parent = frame
                        }
                }
                .environment(\.layoutDirection, direction)
                .environment(\.locale, Locale(identifier: direction == .rightToLeft ? "he" : "en"))
        }

        @ViewBuilder
        private var attachment: some View {
            if usesIdealWidth {
                measuredAttachment.fixedSize(horizontal: true, vertical: false)
            } else {
                measuredAttachment
            }
        }

        private var measuredAttachment: some View {
            HanlinMessageDocumentAttachments(
                documents: documents,
                temporaryRecord: temporaryRecord
            )
            .background {
                // This is the actual public view's boundary, before fixedSize or
                // the slot's expanding frame. Measuring only the slot would miss
                // the original fixed-width card overflowing its narrow parent.
                Color.clear
                    .onGeometryChange(for: CGRect.self) { proxy in
                        proxy.frame(in: .global)
                    } action: { frame in
                        receipt.component = frame
                    }
            }
        }
    }

    private func makeDocuments(count: Int) -> [URL] {
        let names = [
            "a.pdf",
            "מסמך ארוך מאוד עם English filename and many more words for truncation.docx",
            "Long report with עברית and English words for truncation.txt"
        ]
        // Only URL labels are consumed by this public view; no files are created,
        // accessed or opened by this geometry fixture.
        return names.prefix(count).map {
            URL(fileURLWithPath: "/hanlin-document-layout-fixture").appendingPathComponent($0)
        }
    }

    private func withHostedAttachment(
        _ fixture: DocumentFixture,
        initialWidth: CGFloat,
        operation: @MainActor (
            UIHostingController<DocumentFixture>, NSLayoutConstraint
        ) async throws -> Void
    ) async throws {
        let scene = try #require(
            UIApplication.shared.connectedScenes
                .compactMap { $0 as? UIWindowScene }
                .first { $0.activationState == .foregroundActive },
            "An actual foreground UIKit test-host scene is required."
        )
        let previousKeyWindow = scene.windows.first { $0.isKeyWindow }
        let window = UIWindow(windowScene: scene)
        window.frame = scene.coordinateSpace.bounds
        let root = UIViewController()
        let host = UIHostingController(rootView: fixture)
        window.rootViewController = root
        root.loadViewIfNeeded()
        root.addChild(host)
        host.loadViewIfNeeded()
        host.view.translatesAutoresizingMaskIntoConstraints = false
        root.view.addSubview(host.view)
        host.didMove(toParent: root)
        let widthConstraint = host.view.widthAnchor.constraint(equalToConstant: initialWidth)
        NSLayoutConstraint.activate([
            host.view.leftAnchor.constraint(equalTo: root.view.safeAreaLayoutGuide.leftAnchor, constant: 16),
            host.view.topAnchor.constraint(equalTo: root.view.safeAreaLayoutGuide.topAnchor, constant: 16),
            widthConstraint,
            host.view.heightAnchor.constraint(equalTo: root.view.safeAreaLayoutGuide.heightAnchor, constant: -32)
        ])
        defer {
            host.view.endEditing(true)
            host.willMove(toParent: nil)
            host.view.removeFromSuperview()
            host.removeFromParent()
            window.isHidden = true
            window.rootViewController = nil
            previousKeyWindow?.makeKey()
        }
        window.makeKeyAndVisible()
        window.layoutIfNeeded()
        root.view.layoutIfNeeded()
        host.view.layoutIfNeeded()
        try #require(
            root.view.safeAreaLayoutGuide.layoutFrame.width >= 352,
            "The real scene must fit a 320pt host with 16pt margins."
        )
        try #require(
            root.view.safeAreaLayoutGuide.layoutFrame.height >= 292,
            "The real scene must provide at least 260pt of visible host height."
        )
        try #require(host.view.window === window && !window.isHidden)
        try await operation(host, widthConstraint)
    }

    private func settledGeometry(
        in host: UIViewController,
        receipt: GeometryReceipt,
        hostWidth: CGFloat
    ) async throws -> GeometrySnapshot {
        let deadline = ContinuousClock.now.advanced(by: .seconds(2))
        var previous: GeometrySnapshot?
        var stableSamples = 0
        repeat {
            host.view.window?.layoutIfNeeded()
            host.parent?.view.layoutIfNeeded()
            host.view.setNeedsLayout()
            host.view.layoutIfNeeded()
            try await Task.sleep(for: .milliseconds(20))
            if abs(host.view.bounds.width - hostWidth) <= 1,
               let component = receipt.component,
               let parent = receipt.parent,
               abs(parent.width - host.view.bounds.width) <= 1,
               abs(parent.height - host.view.bounds.height) <= 1,
               component.width.isFinite, component.height.isFinite,
               component.width > 0, component.height > 0 {
                let current = GeometrySnapshot(component: component, parent: parent)
                stableSamples = current == previous ? stableSamples + 1 : 0
                previous = current
                if stableSamples >= 2 {
                    break
                }
            } else {
                previous = nil
                stableSamples = 0
            }
        } while ContinuousClock.now < deadline

        let window = try #require(host.view.window, "The component must remain in the actual window.")
        try #require(!window.isHidden)
        let hostFrameInWindow = host.view.convert(host.view.bounds, to: window)
        try #require(
            window.bounds.insetBy(dx: -1, dy: -1).contains(hostFrameInWindow),
            "The real host must be visible within its actual window."
        )
        try #require(abs(host.view.bounds.width - hostWidth) <= 1, "The real host must finish resizing.")
        try #require(stableSamples >= 2, "Both passive geometry observers must report stable real layout.")
        // Readiness does not depend on the expected component width or containment.
        // The old 192pt outer component must therefore reach the failing assertions.
        return try #require(previous, "Missing geometry is a failure, never a substituted requested size.")
    }

    private func assertContainedGeometry(
        _ snapshot: GeometrySnapshot,
        direction: LayoutDirection
    ) {
        #expect(snapshot.component.minX >= snapshot.parent.minX - 1)
        #expect(snapshot.component.maxX <= snapshot.parent.maxX + 1)
        #expect(abs(snapshot.component.minY - snapshot.parent.minY) <= 1)
        #expect(snapshot.component.maxY <= snapshot.parent.maxY + 1)
        if direction == .rightToLeft {
            #expect(abs(snapshot.component.minX - snapshot.parent.minX) <= 1)
        } else {
            #expect(abs(snapshot.component.maxX - snapshot.parent.maxX) <= 1)
        }
    }

    private func recordGeometry(
        _ snapshot: GeometrySnapshot,
        host: UIViewController,
        scenario: String,
        temporaryRecord: Bool,
        documentCount: Int,
        direction: LayoutDirection
    ) throws {
        let values: [String: Any] = [
            "scenario": scenario,
            "temporaryRecord": temporaryRecord,
            "documentCount": documentCount,
            "requestedDirection": direction == .rightToLeft ? "RTL/he" : "LTR/en",
            "measuredHostWidth": host.view.bounds.width,
            "measuredHostHeight": host.view.bounds.height,
            "componentFrame": [
                snapshot.component.minX, snapshot.component.minY,
                snapshot.component.width, snapshot.component.height
            ],
            "parentFrame": [
                snapshot.parent.minX, snapshot.parent.minY,
                snapshot.parent.width, snapshot.parent.height
            ],
            "windowContentSizeCategory": host.view.window?.traitCollection.preferredContentSizeCategory.rawValue ?? "missing"
        ]
        let data = try JSONSerialization.data(withJSONObject: values, options: [.sortedKeys])
        print("HANLIN_DOCUMENT_LAYOUT \(String(decoding: data, as: UTF8.self))")
    }
}
#endif
