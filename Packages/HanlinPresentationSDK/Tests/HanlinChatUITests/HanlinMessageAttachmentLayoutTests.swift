#if canImport(UIKit) && canImport(SwiftUI)
import Foundation
import SwiftUI
import Testing
import UIKit
import HanlinChatUI

/// These tests need a genuine, foreground UIKit test host with at least 632 points
/// of safe-area width (for example, an iPad simulator). They measure the public
/// component's real UIScrollView rather than a duplicate layout calculation.
@Suite(.serialized)
@MainActor
struct HanlinMessageAttachmentLayoutTests {
    @Test(arguments: [false, true], [1, 2, 3])
    func viewportFollowsParentWidthAndReachesBothContentEdges(
        isAssistant: Bool,
        imageCount: Int
    ) async throws {
        let expected = ExpectedLayout(isAssistant: isAssistant, imageCount: imageCount)
        for direction in [LayoutDirection.leftToRight, .rightToLeft] {
            let fixture = AttachmentFixture(
                images: makeImages(count: imageCount),
                isAssistant: isAssistant,
                direction: direction,
                usesIdealWidth: false
            )
            try await withHostedAttachment(fixture, initialWidth: 240) { host, widthConstraint in
                var originalScrollView: UIScrollView?
                // Change the existing host's constraint; do not replace its root view.
                for hostWidth in [CGFloat(240), 600, 180] {
                    widthConstraint.constant = hostWidth
                    let scrollView = try await settledScrollView(in: host, hostWidth: hostWidth)
                    if let originalScrollView {
                        #expect(scrollView === originalScrollView, "Resizing must retain the mounted scroll view.")
                    } else {
                        originalScrollView = scrollView
                    }

                    let availableWidth = host.view.bounds.width - 12
                    let expectedViewport = min(expected.maximumWidth, availableWidth)
                    #expect(abs(scrollView.bounds.width - expectedViewport) <= 1)
                    #expect(scrollView.bounds.width <= availableWidth + 1)
                    #expect(scrollView.bounds.width <= expected.maximumWidth + 1)
                    assertContentGeometry(scrollView, expected: expected)

                    let viewportInHost = scrollView.convert(scrollView.bounds, to: host.view)
                    #expect(viewportInHost.minX >= -1)
                    #expect(viewportInHost.maxX <= host.view.bounds.width + 1)
                    assertBothContentEdgesAreReachable(scrollView)
                }
            }
        }
    }

    @Test(arguments: [false, true], [1, 2, 3])
    func unspecifiedWidthRetainsOriginalIdealWidth(
        isAssistant: Bool,
        imageCount: Int
    ) async throws {
        let expected = ExpectedLayout(isAssistant: isAssistant, imageCount: imageCount)
        for direction in [LayoutDirection.leftToRight, .rightToLeft] {
            let fixture = AttachmentFixture(
                images: makeImages(count: imageCount),
                isAssistant: isAssistant,
                direction: direction,
                usesIdealWidth: true
            )
            try await withHostedAttachment(fixture, initialWidth: 600) { host, _ in
                let scrollView = try await settledScrollView(in: host, hostWidth: 600)
                #expect(abs(scrollView.bounds.width - expected.maximumWidth) <= 1)
                assertContentGeometry(scrollView, expected: expected)
                assertBothContentEdgesAreReachable(scrollView)
            }
        }
    }

    private struct ExpectedLayout {
        let maximumWidth: CGFloat
        let contentWidth: CGFloat
        let tileHeight: CGFloat

        init(isAssistant: Bool, imageCount: Int) {
            // Independent expectations for the existing public component. In
            // particular, preserve its assistant cap and its distinct 8pt spacing.
            let maximumWidths: [CGFloat] = isAssistant ? [200, 406, 509] : [120, 246, 309]
            let contentWidths: [CGFloat] = isAssistant ? [200, 408, 616] : [120, 246, 372]
            maximumWidth = maximumWidths[imageCount - 1]
            contentWidth = contentWidths[imageCount - 1]
            tileHeight = isAssistant ? 200 : 120
        }
    }

    private struct AttachmentFixture: View {
        let images: [UIImage]
        let isAssistant: Bool
        let direction: LayoutDirection
        let usesIdealWidth: Bool

        var body: some View {
            attachment
                .environment(\.layoutDirection, direction)
                .environment(\.locale, Locale(identifier: direction == .rightToLeft ? "he" : "en"))
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }

        @ViewBuilder
        private var attachment: some View {
            if usesIdealWidth {
                HanlinMessageImageAttachments(images: images, isAssistant: isAssistant)
                    .fixedSize(horizontal: true, vertical: false)
            } else {
                HanlinMessageImageAttachments(images: images, isAssistant: isAssistant)
            }
        }
    }

    private func makeImages(count: Int) -> [UIImage] {
        (0..<count).map { index in
            UIGraphicsImageRenderer(size: CGSize(width: 8, height: 8)).image { context in
                UIColor(
                    hue: CGFloat(index) / CGFloat(count),
                    saturation: 0.7,
                    brightness: 0.9,
                    alpha: 1
                ).setFill()
                context.cgContext.fill(CGRect(x: 0, y: 0, width: 8, height: 8))
            }
        }
    }

    private func withHostedAttachment(
        _ fixture: AttachmentFixture,
        initialWidth: CGFloat,
        operation: @MainActor (
            UIHostingController<AttachmentFixture>, NSLayoutConstraint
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
            host.view.leadingAnchor.constraint(equalTo: root.view.safeAreaLayoutGuide.leadingAnchor, constant: 16),
            host.view.topAnchor.constraint(equalTo: root.view.safeAreaLayoutGuide.topAnchor, constant: 16),
            widthConstraint,
            host.view.heightAnchor.constraint(equalToConstant: 260)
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
            root.view.safeAreaLayoutGuide.layoutFrame.width >= 632,
            "Run this suite in a genuine iPad test host with at least 632pt of safe-area width."
        )
        try #require(host.view.window === window && !window.isHidden)
        try await operation(host, widthConstraint)
    }

    private func settledScrollView(
        in host: UIViewController,
        hostWidth: CGFloat
    ) async throws -> UIScrollView {
        let deadline = ContinuousClock.now.advanced(by: .seconds(2))
        var candidates: [UIScrollView] = []
        repeat {
            host.view.window?.layoutIfNeeded()
            host.parent?.view.layoutIfNeeded()
            host.view.setNeedsLayout()
            host.view.layoutIfNeeded()
            // Yield to actual SwiftUI/UIKit layout. The readiness condition never
            // includes the expected child width, so the old fixed width must fail.
            try await Task.sleep(for: .milliseconds(20))
            candidates = scrollViews(in: host.view)
            if abs(host.view.bounds.width - hostWidth) <= 1,
               candidates.count == 1,
               let scrollView = candidates.first,
               scrollView.bounds.width > 0,
               scrollView.contentSize.width > 0 {
                break
            }
        } while ContinuousClock.now < deadline
        try #require(abs(host.view.bounds.width - hostWidth) <= 1, "The real host must finish resizing.")
        let scrollView = try #require(
            candidates.count == 1 ? candidates.first : nil,
            "The public attachment component must mount exactly one UIScrollView."
        )
        try #require(scrollView.window === host.view.window && scrollView.window != nil)
        try #require(scrollView.bounds.width > 0 && scrollView.contentSize.width > 0)
        return scrollView
    }

    private func scrollViews(in view: UIView) -> [UIScrollView] {
        // Public UIKit superclass membership; no private class names or reflection.
        let current = (view as? UIScrollView).map { [$0] } ?? []
        return current + view.subviews.flatMap { scrollViews(in: $0) }
    }

    private func assertContentGeometry(_ scrollView: UIScrollView, expected: ExpectedLayout) {
        #expect(abs(scrollView.bounds.height - expected.tileHeight) <= 1)
        #expect(abs(scrollView.contentSize.width - expected.contentWidth) <= 1)
        #expect(abs(scrollView.contentSize.height - expected.tileHeight) <= 1)
    }

    private func assertBothContentEdgesAreReachable(_ scrollView: UIScrollView) {
        let originalOffset = scrollView.contentOffset
        defer { scrollView.setContentOffset(originalOffset, animated: false) }
        let inset = scrollView.adjustedContentInset
        let firstOffset = -inset.left
        let lastOffset = max(
            firstOffset,
            scrollView.contentSize.width - scrollView.bounds.width + inset.right
        )
        if lastOffset - firstOffset > 1 {
            #expect(scrollView.isScrollEnabled)
            #expect(scrollView.panGestureRecognizer.isEnabled)
        }

        // This verifies real content geometry and direct UIKit offset reachability.
        // Physical swipes, taps and context-menu actions remain app UI acceptance.
        scrollView.setContentOffset(CGPoint(x: lastOffset, y: originalOffset.y), animated: false)
        scrollView.layoutIfNeeded()
        #expect(abs(scrollView.contentOffset.x - lastOffset) <= 1)
        #expect(
            scrollView.contentOffset.x + scrollView.bounds.width - inset.right
                >= scrollView.contentSize.width - 1
        )

        scrollView.setContentOffset(CGPoint(x: firstOffset, y: originalOffset.y), animated: false)
        scrollView.layoutIfNeeded()
        #expect(abs(scrollView.contentOffset.x - firstOffset) <= 1)
        #expect(abs(scrollView.contentOffset.x + inset.left) <= 1)
    }
}
#endif
