#if canImport(SwiftUI) && (canImport(UIKit) || canImport(AppKit))
import SwiftUI
import XCTest
import HanlinPresentationKit
@testable import HanlinRichUI
@testable import HanlinComponentKit

@MainActor final class HanlinOpenUIComponentOverrideTests: XCTestCase {
    func testOriginalHostOverrideKeepsPriorityAndActionAuthority() {
        var visited: [String] = []
        var writes: [PresentationValue] = []
        var performed = 0
        let actions = OpenUINativeActions(write: { writes.append($0) }, trigger: { performed += 1 })
        let original = OpenUIRendererConfiguration(nativeComponent: { element, _ in
            visited.append(element.id)
            return AnyView(Text("Host-owned rendering"))
        })
        let configured = HanlinOpenUIComponentOverride.applying(.suiss, to: original)
        let element = OpenUINativeElement(id: "host-input", typeName: "Input",
            properties: ["name": .string("answer")], isEnabled: true)

        XCTAssertNotNil(configured.nativeComponent?(element, actions))
        XCTAssertEqual(visited, ["host-input"])
        XCTAssertTrue(writes.isEmpty)
        XCTAssertEqual(performed, 0, "Constructing the view must not dispatch an action")
        XCTAssertEqual(configured.resourceDirectory, original.resourceDirectory)
        XCTAssertEqual(configured.policy, .live)
    }

    func testLocalPreviewAndNativeStyleKeepOriginalConfiguration() {
        var hostInvocations = 0
        let directory = URL(fileURLWithPath: "/private/hanlin-preview-fixture")
        let original = OpenUIRendererConfiguration(resourceDirectory: directory,
            policy: .localPreview, nativeComponent: { _, _ in
                hostInvocations += 1
                return nil
            })
        let configured = HanlinOpenUIComponentOverride.applying(.suiss, to: original)
        XCTAssertEqual(configured.resourceDirectory, directory)
        XCTAssertEqual(configured.policy, .localPreview)
        let actions = OpenUINativeActions(write: { _ in XCTFail("Unexpected write") },
                                         trigger: { XCTFail("Unexpected action") })
        let element = OpenUINativeElement(id: "preview", typeName: "Input",
            properties: ["name": .string("answer")], isEnabled: true)
        XCTAssertNil(configured.nativeComponent?(element, actions))
        XCTAssertEqual(hostInvocations, 1, "Preview must not acquire the live ComponentKit override")

        let native = HanlinOpenUIComponentOverride.applying(.native)
        XCTAssertNil(native.nativeComponent, "Native selection preserves the existing renderer")
    }

    func testOriginalPendingTextWinsIncludingEmptyAndUnicodeWritesStayExact() {
        var writes: [PresentationValue] = []
        var performed = 0
        let actions = OpenUINativeActions(write: { writes.append($0) }, trigger: { performed += 1 })
        let element = OpenUINativeElement(id: "input", typeName: "Input",
            properties: ["currentValue": .string(""), "defaultValue": .string("stale")],
            isEnabled: true)
        let binding = HanlinOpenUIComponentOverride.textBinding(for: element, actions: actions)
        XCTAssertEqual(binding.wrappedValue, "", "Clearing a field must not restore its default")
        let composed = "עברית e\u{301} 👩🏽‍💻"
        binding.wrappedValue = composed
        XCTAssertEqual(writes, [.string(composed)])
        XCTAssertEqual(performed, 0, "Editing remains a value write, not a submit")

        let defaultOnly = OpenUINativeElement(id: "input", typeName: "Input",
            properties: ["defaultValue": .string("original default")], isEnabled: true)
        XCTAssertEqual(HanlinOpenUIComponentOverride.textBinding(
            for: defaultOnly, actions: actions).wrappedValue, "original default")
    }

    func testSequentialTextEditsReadTheOriginalOwnersPendingValueBeforeRerender() {
        var pending: PresentationValue?
        var reads = 0
        var writes: [PresentationValue] = []
        let actions = OpenUINativeActions(read: { fallback in
            reads += 1
            return pending ?? fallback
        }, write: { value in
            pending = value
            writes.append(value)
        }, trigger: { XCTFail("Editing must not submit") })
        // This element remains the same snapshot throughout both edits.
        let element = OpenUINativeElement(id: "input", typeName: "Input",
            properties: ["currentValue": .string("start"), "defaultValue": .string("default")],
            isEnabled: true)
        let binding = HanlinOpenUIComponentOverride.textBinding(for: element, actions: actions)
        XCTAssertEqual(binding.wrappedValue, "start")
        binding.wrappedValue = "ש"
        XCTAssertEqual(binding.wrappedValue, "ש")
        binding.wrappedValue += "לום"
        XCTAssertEqual(binding.wrappedValue, "שלום")
        XCTAssertEqual(writes, [.string("ש"), .string("שלום")])
        XCTAssertGreaterThanOrEqual(reads, 4)
        pending = .string("")
        XCTAssertEqual(binding.wrappedValue, "", "The live empty value must not restore the default")
        pending = .null
        XCTAssertEqual(binding.wrappedValue, "default", "Preserve the original non-string fallback")
    }

    func testDisabledFieldCannotWriteThroughRetainedBinding() {
        var writes: [PresentationValue] = []
        var pending: PresentationValue? = .string("read only")
        let actions = OpenUINativeActions(read: { pending ?? $0 }, write: { writes.append($0) },
                                         trigger: { XCTFail("Unexpected action") })
        let element = OpenUINativeElement(id: "disabled", typeName: "Input",
            properties: ["currentValue": .string("read only")], isEnabled: false)
        let binding = HanlinOpenUIComponentOverride.textBinding(for: element, actions: actions)
        binding.wrappedValue = "replacement"
        XCTAssertEqual(binding.wrappedValue, "read only")
        pending = .string("owner updated")
        XCTAssertEqual(binding.wrappedValue, "owner updated")
        XCTAssertTrue(writes.isEmpty)
    }

    func testUnsupportedMappingsFallBackWithoutDispatch() {
        let actions = OpenUINativeActions(write: { _ in XCTFail("Unexpected write") },
                                         trigger: { XCTFail("Unexpected action") })
        let unsupported: [(String, [String: PresentationValue])] = [
            ("Select", ["name": .string("choice")]),
            ("Input", ["type": .string("unknown")]),
            ("TextArea", ["rows": .number(12)]),
            ("Button", ["label": .string("Save"), "variant": .string("unknown")]),
            ("Button", ["label": .string("Save"), "type": .string("unknown")])
        ]
        for (type, properties) in unsupported {
            let element = OpenUINativeElement(id: type, typeName: type,
                properties: properties, isEnabled: true)
            XCTAssertNil(HanlinOpenUIComponentOverride.component(
                for: element, actions: actions, style: .suiss), type)
        }
    }

    func testSupportedLeavesUseTheExistingValueAndActionBoundary() {
        let actions = OpenUINativeActions(write: { _ in XCTFail("Unexpected write") },
                                         trigger: { XCTFail("Unexpected action") })
        let supported: [(String, [String: PresentationValue])] = [
            ("Input", ["name": .string("password"), "type": .string("password")]),
            ("Input", ["name": .string("address"), "type": .string("url")]),
            ("TextArea", ["name": .string("notes"), "currentValue": .string("שורה\nline")]),
            ("Button", ["label": .string("Delete"), "type": .string("destructive")])
        ]
        for (type, properties) in supported {
            let element = OpenUINativeElement(id: type, typeName: type,
                properties: properties, isEnabled: true)
            XCTAssertNotNil(HanlinOpenUIComponentOverride.component(
                for: element, actions: actions, style: .suiss), type)
        }
    }
}
#endif
