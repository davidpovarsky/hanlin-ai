import Foundation
@testable import HanlinMiniApps
import Testing

@MainActor
@Suite("MiniApps Studio document lifecycle", .serialized)
struct MiniAppsStudioProjectTests {
    @Test func renamingTheOpenFileRebindsLaterEditsAndSaves() throws {
        let workspace = try temporary()
        defer { try? FileManager.default.removeItem(at: workspace.root) }
        try workspace.createFile("hanlin.authoring.json",
            text: #"{"schemaVersion":1,"engine":"nativescript","entry":"index.ts"}"#)
        try workspace.createFile("index.ts", text: "export const value = 1;")
        let project = try MiniAppsStudioProject(project: workspace.root)
        try project.moveSelectedFile(to: "nested/renamed.ts")
        #expect(project.selectedPath == "nested/renamed.ts")
        project.text = "export const value = 2;"
        project.edited()
        try project.save()
        #expect(try workspace.read("nested/renamed.ts").text == "export const value = 2;")
        #expect(!FileManager.default.fileExists(atPath: workspace.root.appending(path: "index.ts").path))
        #expect(!project.isDirty)
    }

    @Test(arguments: [false, true])
    func outerDescriptorRemainsAvailableWhenSourceRootHasNoCompleteDescriptor(hasPartialInnerDescriptor: Bool) throws {
        let workspace = try temporary()
        defer { try? FileManager.default.removeItem(at: workspace.root) }
        try workspace.createFile("hanlin.authoring.json",
            text: #"{"schemaVersion":1,"engine":"nativescript","entry":"main.ts","sourceRoot":"source"}"#)
        try workspace.createFile("source/main.ts", text: "export const value = 1;")
        if hasPartialInnerDescriptor {
            try workspace.createFile("source/hanlin.authoring.json", text: #"{"schemaVersion":1,"engine":"nativescript"}"#)
        }
        let project = try MiniAppsStudioProject(project: workspace.root)
        #expect(project.engine == "nativescript")
        #expect(project.selectedPath == "main.ts")
        #expect(project.authoringRoot.path == workspace.root.path)
        #expect(project.workspace.root.path == workspace.root.appending(path: "source").path)
    }

    @Test func malformedRecoveryDoesNotHideOrAlterAnotherWindowsDraft() throws {
        let workspace = try temporary()
        defer { try? FileManager.default.removeItem(at: workspace.root) }
        let draft = MiniAppsStudioDraft(id: UUID(), projectPath: workspace.root.path, path: "index.ts",
            text: "unsaved text", original: Data("original".utf8), savedAt: .now)
        let validFile = workspace.root.appending(path: draft.id.uuidString + ".json")
        try JSONEncoder().encode(draft).write(to: validFile)
        let damagedFile = workspace.root.appending(path: UUID().uuidString + ".json")
        let damaged = Data("{ incomplete".utf8)
        try damaged.write(to: damagedFile)
        let listing = try MiniAppsStudioDraft.readAll(from: workspace.root)
        #expect(listing.drafts.map(\.id) == [draft.id])
        #expect(listing.issues.count == 1)
        #expect(listing.issues.first?.file == damagedFile)
        #expect(try Data(contentsOf: damagedFile) == damaged)
        #expect(try JSONDecoder().decode(MiniAppsStudioDraft.self, from: Data(contentsOf: validFile)).text == "unsaved text")
    }

    @Test(arguments: ["validate", "build"])
    func changedRevisionCannotPublishAnOriginalAuthoringResult(operation: String) async throws {
        let workspace = try temporary()
        defer { try? FileManager.default.removeItem(at: workspace.root) }
        try workspace.createFile("hanlin.authoring.json",
            text: #"{"schemaVersion":1,"engine":"nativescript","entry":"index.ts","tsconfig":"tsconfig.json"}"#)
        try workspace.createFile("tsconfig.json", text: #"{"include":["index.ts"]}"#)
        try workspace.createFile("package.json",
            text: #"{"name":"studio-revision-test","version":"1.0.0","private":true,"type":"module","dependencies":{"@nativescript/core":"9.1.4"}}"#)
        try workspace.createFile("script.json",
            text: #"{"name":"Studio revision test","version":"1.0.0","entry":"nativescript/app/bundle.mjs","runInApp":true,"hanlinRuntime":"hanlin-nativescript"}"#)
        try workspace.createFile("index.ts", text: """
        import { Application, Label, Page } from '@nativescript/core';
        Application.run({create: () => {
          const page = new Page();
          const label = new Label();
          label.text = 'Original saved source';
          page.content = label;
          return page;
        }});
        """)
        let project = try MiniAppsStudioProject(project: workspace.root)
        var finished = false
        let request = Task<URL?, Never> {
            defer { finished = true }
            if operation == "build" { return await project.build() }
            await project.validate()
            return nil
        }
        // Wait for the real model to cross into the original Node authoring
        // service. No fake compiler or predetermined reply participates.
        while !project.isBusy && !finished && !Task.isCancelled { await Task.yield() }
        try #require(project.isBusy, "The original authoring service must be exercised asynchronously.")
        project.text += "\n// Edited while the original authoring request was running."
        project.edited()
        let archive = await request.value
        #expect(archive == nil, "A stale compiled archive must never reach the install handoff.")
        #expect(project.report == nil, "An old result must not restore Validation succeeded for a new revision.")
        #expect(project.error?.localizedCaseInsensitiveContains("source changed") == true,
            "The original authoring request must complete; infrastructure errors do not pass this regression.")
        try project.save()
    }

    private enum ConflictCleanupFailure: Error { case failed }

    @Test(arguments: [false, true])
    func conflictReloadAdvancesTheSourceVersionEvenIfDraftCleanupFails(cleanupFails: Bool) throws {
        let workspace = try temporary()
        defer { try? FileManager.default.removeItem(at: workspace.root) }
        try workspace.createFile("hanlin.authoring.json",
            text: #"{"schemaVersion":1,"engine":"nativescript","entry":"index.ts"}"#)
        try workspace.createFile("index.ts", text: "export const value = 1;")
        let project = try MiniAppsStudioProject(project: workspace.root)
        let initialVersion = project.version
        let replacement = "export const value = 2;"
        let file = try workspace.url(for: "index.ts")

        try Data(replacement.utf8).write(to: file, options: .atomic)
        #expect(throws: MiniAppsDeveloperWorkspace.Failure.changedOnDisk) { try project.save() }
        #expect(project.conflict)

        var cleanupAttempts = 0
        do {
            try project.reloadAfterConflict { _ in
                cleanupAttempts += 1
                if cleanupFails { throw ConflictCleanupFailure.failed }
            }
            #expect(!cleanupFails)
        } catch ConflictCleanupFailure.failed {
            #expect(cleanupFails)
        }

        #expect(cleanupAttempts == 1)
        #expect(project.text == replacement && project.document?.original == Data(replacement.utf8))
        #expect(project.version == initialVersion + 1)
        #expect(project.conflict == cleanupFails)
    }

    private func temporary() throws -> MiniAppsDeveloperWorkspace {
        try .init(root: FileManager.default.temporaryDirectory.appending(path: "MiniApps-Studio-Lifecycle-" + UUID().uuidString))
    }
}

@MainActor
@Suite("MiniApps Studio completion prefix")
struct MiniAppsStudioCompletionTests {
    @Test(arguments: [
        ("", "", ""),
        ("greeting.", "", ""),
        ("greeting.toU", "pperCase()", "toU"),
        ("const emoji = \"😀\";\ngreeting.toU", "", "toU"),
        ("אבג.תו", "ספת", "תו"),
        ("value.e\u{301}", "cho", "e\u{301}"),
        ("value.$_", "name", "$_"),
        ("value.toU ", "pper", "")
    ])
    func completionPrefixUsesTheActualUTF16Caret(beforeCaret: String, afterCaret: String, expected: String) {
        let source = (beforeCaret + afterCaret) as NSString
        let range = MiniAppsEditorInspection.completionPrefixRange(in: source, at: beforeCaret.utf16.count)
        #expect(source.substring(with: range) == expected)
        #expect(range.location == beforeCaret.utf16.count - expected.utf16.count)
        #expect(range.length == expected.utf16.count)
    }

    @Test func completionDisplayPreservesOriginalEntriesAndReplacementMetadata() {
        let entries: [MiniAppsEditorInspection.Completion] = [
            .init(name: "charAt", kind: "method", insertText: "charAt", replacementStart: nil, replacementLength: nil),
            .init(name: "toULocal", kind: "method", insertText: "toULocal()", replacementStart: nil, replacementLength: nil),
            .init(name: "toUpperCase", kind: "method", insertText: "toUpperCase()", replacementStart: 13, replacementLength: 3),
            .init(name: "at", kind: "method", insertText: "at", replacementStart: nil, replacementLength: nil),
            .init(name: "TOUPPERCASE", kind: "method", insertText: "TOUPPERCASE", replacementStart: nil, replacementLength: nil)
        ]
        let inspection = MiniAppsEditorInspection(version: 1, file: "index.ts", compilerVersion: "fixture",
            completions: entries, display: "", documentation: "", signature: "", argumentIndex: nil,
            diagnostics: [], documentationURL: URL(string: "https://www.typescriptlang.org/docs/")!)
        let beforeCaret = "😀 greeting.toU"
        let visible = inspection.matchingCompletions(in: beforeCaret + "pperCase()", atUTF16Position: beforeCaret.utf16.count)
        #expect(visible.map(\.name) == ["toULocal", "toUpperCase"])
        #expect(visible.map(\.insertText) == ["toULocal()", "toUpperCase()"])
        #expect(visible.last?.replacementStart == 13)
        #expect(visible.last?.replacementLength == 3)
        #expect(inspection.completions.map(\.name) == entries.map(\.name))
        let emptyPrefix = "😀 greeting."
        #expect(inspection.matchingCompletions(in: emptyPrefix, atUTF16Position: emptyPrefix.utf16.count).map(\.name)
            == entries.map(\.name))
        let noMatch = "greeting.missing"
        #expect(inspection.matchingCompletions(in: noMatch, atUTF16Position: noMatch.utf16.count).isEmpty)
    }
}


@MainActor
@Suite("MiniApps visual source boundary")
struct MiniAppsStudioVisualEditTests {
    // Controlled protocol inputs exercise the real consumer boundary. They are
    // not an installed SDK, TypeScript producer, preview or app acceptance.
    private struct Fixture {
        let source: String
        var document: [String: Any]
    }

    private func fixture(
        source: String = "// 😀 e\u{301}\nconst view = <Label title=\"before\" />;\n",
        literal: String = "\"before\"", value: Any = "before", kind: String = "string",
        choices: [Any]? = nil, start: Int? = nil, propertyName: String = "title"
    ) -> Fixture {
        let text = source as NSString
        let range = NSRange(location: start ?? text.range(of: literal).location, length: literal.utf16.count)
        let opening = text.range(of: "<Label")
        let closing = text.range(of: "/>")
        let provenance: [String: Any] = [
            "packageName": "fixture-sdk", "packageVersion": "0.0.0-fixture",
            "declarationFile": "fixtures/label.d.ts", "sha256": String(repeating: "a", count: 64)
        ]
        var property: [String: Any] = [
            "id": "property-1", "name": propertyName, "type": kind, "documentation": "",
            "literalKind": kind, "value": value, "start": range.location, "length": range.length,
            "expectedText": literal, "provenance": provenance
        ]
        if let choices { property["choices"] = choices }
        return Fixture(source: source, document: [
            "version": 7, "file": "App.tsx", "compilerVersion": "protocol-fixture",
            "completions": [], "display": "", "documentation": "", "signature": "",
            "diagnostics": [], "documentationURL": "https://www.typescriptlang.org/docs/",
            "manifestSHA256": String(repeating: "b", count: 64),
            "appleTypesSHA256": String(repeating: "c", count: 64),
            "visual": [
                "schemaVersion": 1, "engine": "expo",
                "sourceSHA256": MiniAppsEditorInspection.sourceDigest(source), "status": "supported",
                "selection": ["kind": "expo-jsx", "name": "Label", "start": opening.location,
                              "length": NSMaxRange(closing) - opening.location, "provenance": provenance],
                "properties": [property], "unsupportedProperties": []
            ]
        ])
    }

    private func decode(_ value: [String: Any]) throws -> MiniAppsEditorInspection {
        try JSONDecoder().decode(MiniAppsEditorInspection.self, from: JSONSerialization.data(withJSONObject: value))
    }

    private func response(_ fixture: Fixture, replacement: String) -> [String: Any] {
        let visual = fixture.document["visual"] as! [String: Any]
        let property = (visual["properties"] as! [[String: Any]])[0]
        let start = property["start"] as! Int
        let length = property["length"] as! Int
        let source = (fixture.source as NSString).replacingCharacters(
            in: NSRange(location: start, length: length), with: replacement)
        var result = fixture.document
        result["visualEdit"] = [
            "schemaVersion": 1, "status": "proposed", "source": source,
            "sourceSHA256": MiniAppsEditorInspection.sourceDigest(source),
            "start": start, "length": length, "expectedText": property["expectedText"]!,
            "replacement": replacement
        ]
        return result
    }

    @Test func oldInspectionWithoutVisualFieldsRetainsOriginalCompletionContract() throws {
        var old = fixture().document
        old.removeValue(forKey: "visual")
        old.removeValue(forKey: "manifestSHA256")
        old.removeValue(forKey: "appleTypesSHA256")
        let value = try decode(old)
        #expect(value.version == 7)
        #expect(value.file == "App.tsx")
        #expect(value.visual == nil)
        #expect(value.visualEdit == nil)
        #expect(value.manifestSHA256 == nil)
        #expect(value.completions.isEmpty)
    }

    @Test func exactUTF16LiteralProposalPreservesUnicodeAndAllOtherSource() throws {
        let input = fixture()
        let inspection = try decode(input.document)
        let property = try #require(inspection.visual?.properties.first)
        let replacement = "\"שלום 😀\""
        let proposal = try decode(response(input, replacement: replacement))
        let accepted = try inspection.validatedVisualProposal(proposal, property: property,
                                                              source: input.source, engine: "expo")
        let expected = "// 😀 e\u{301}\nconst view = <Label title=\"שלום 😀\" />;\n"
        #expect(accepted.source.utf8.elementsEqual(expected.utf8))
        #expect(accepted.caret == property.start + replacement.utf16.count)
        let request = try inspection.visualEditRequest(property: property, value: .string("שלום 😀"),
                                                       source: input.source, engine: "expo")
        guard case .object(let arguments) = request else { Issue.record("Expected the original editor request object"); return }
        #expect(arguments["schemaVersion"] == .number(1))
        #expect(arguments["propertyID"] == .string(property.id))
        #expect(arguments["value"] == .string("שלום 😀"))
        #expect(arguments["sourceSHA256"] == .string(MiniAppsEditorInspection.sourceDigest(input.source)))
    }

    @Test func implicitBooleanInsertionStillBindsTheExactOriginalSourceAndUTF16Position() throws {
        let source = "// 😀\nconst view = <Label enabled />;"
        let name = (source as NSString).range(of: "enabled")
        let input = fixture(source: source, literal: "", value: true, kind: "boolean",
                            start: NSMaxRange(name), propertyName: "enabled")
        let inspection = try decode(input.document)
        let property = try #require(inspection.visual?.properties.first)
        #expect(property.length == 0)
        #expect(property.expectedText.isEmpty)
        let proposal = try decode(response(input, replacement: "={false}"))
        let accepted = try inspection.validatedVisualProposal(proposal, property: property,
                                                              source: source, engine: "expo")
        #expect(accepted.source == "// 😀\nconst view = <Label enabled={false} />;")
        _ = try inspection.visualEditRequest(property: property, value: .boolean(false),
                                              source: source, engine: "expo")
    }

    @Test func enumChoicesAndPrimitiveKindsRejectInvalidValuesBeforeDispatch() throws {
        let input = fixture(source: "const view = <Label title=\"left\" />;", literal: "\"left\"",
                            value: "left", choices: ["left", "right"])
        let inspection = try decode(input.document)
        let property = try #require(inspection.visual?.properties.first)
        let invalidValues: [RuntimeJSONValue] = [.string("center"), .number(1), .boolean(true), .null, .object([:]), .array([])]
        for value in invalidValues {
            #expect(throws: MiniAppsEditorInspection.VisualEditFailure.invalidValue) {
                try inspection.visualEditRequest(property: property, value: value, source: input.source, engine: "expo")
            }
        }
        _ = try inspection.visualEditRequest(property: property, value: .string("right"),
                                              source: input.source, engine: "expo")
        let numericInput = fixture(source: "const view = <Label size={1} />;", literal: "1",
                                   value: 1, kind: "number", propertyName: "size")
        let numeric = try decode(numericInput.document)
        let number = try #require(numeric.visual?.properties.first)
        for value in [Double.infinity, -Double.infinity, Double.nan] {
            #expect(!number.accepts(.number(value)))
        }
    }

    @Test(arguments: ["version", "file", "compiler", "manifest", "apple", "source", "declaration"])
    func mismatchedReplyIdentityCannotApplyToTheCapturedDocument(change: String) throws {
        let input = fixture()
        let inspection = try decode(input.document)
        let property = try #require(inspection.visual?.properties.first)
        var changed = response(input, replacement: "\"after\"")
        switch change {
        case "version": changed["version"] = 8
        case "file": changed["file"] = "Other.tsx"
        case "compiler": changed["compilerVersion"] = "another-compiler"
        case "manifest": changed["manifestSHA256"] = String(repeating: "d", count: 64)
        case "apple": changed["appleTypesSHA256"] = String(repeating: "d", count: 64)
        case "source":
            var visual = changed["visual"] as! [String: Any]
            visual["sourceSHA256"] = String(repeating: "d", count: 64)
            changed["visual"] = visual
        default:
            var visual = changed["visual"] as! [String: Any]
            var properties = visual["properties"] as! [[String: Any]]
            var provenance = properties[0]["provenance"] as! [String: Any]
            provenance["sha256"] = String(repeating: "d", count: 64)
            properties[0]["provenance"] = provenance
            visual["properties"] = properties
            changed["visual"] = visual
        }
        let reply = try decode(changed)
        #expect(throws: MiniAppsEditorInspection.VisualEditFailure.staleSource) {
            try inspection.validatedVisualProposal(reply, property: property, source: input.source, engine: "expo")
        }
    }

    @Test func canonicallyEquivalentButByteDifferentCurrentSourceIsStale() throws {
        let input = fixture()
        let changed = input.source.replacingOccurrences(of: "e\u{301}", with: "é")
        #expect(input.source == changed, "This is the Swift canonical-equivalence edge case.")
        #expect(!input.source.utf8.elementsEqual(changed.utf8))
        #expect(input.source.utf16.count != changed.utf16.count)
        let inspection = try decode(input.document)
        let property = try #require(inspection.visual?.properties.first)
        let reply = try decode(response(input, replacement: "\"after\""))
        #expect(throws: MiniAppsEditorInspection.VisualEditFailure.staleSource) {
            try inspection.validatedVisualProposal(reply, property: property, source: changed, engine: "expo")
        }
    }

    @Test(arguments: ["outside-span", "canonical-equivalent-outside-span", "hash", "range", "expected-text", "missing-source"])
    func aProposedBufferCannotChangeAnythingOutsideTheAuthorizedLiteral(change: String) throws {
        let input = fixture()
        let inspection = try decode(input.document)
        let property = try #require(inspection.visual?.properties.first)
        var changed = response(input, replacement: "\"after\"")
        var edit = changed["visualEdit"] as! [String: Any]
        switch change {
        case "outside-span":
            let other = (edit["source"] as! String) + "\nrunAnotherAction();"
            edit["source"] = other
            edit["sourceSHA256"] = MiniAppsEditorInspection.sourceDigest(other)
        case "canonical-equivalent-outside-span":
            let original = edit["source"] as! String
            let other = original.replacingOccurrences(of: "e\u{301}", with: "é")
            #expect(original == other)
            #expect(!original.utf8.elementsEqual(other.utf8))
            edit["source"] = other
            edit["sourceSHA256"] = MiniAppsEditorInspection.sourceDigest(other)
        case "hash": edit["sourceSHA256"] = String(repeating: "0", count: 64)
        case "range": edit["start"] = property.start + 1
        case "expected-text": edit["expectedText"] = "other"
        default: edit.removeValue(forKey: "source")
        }
        changed["visualEdit"] = edit
        let reply = try decode(changed)
        #expect(throws: MiniAppsEditorInspection.VisualEditFailure.invalidProposal) {
            try inspection.validatedVisualProposal(reply, property: property, source: input.source, engine: "expo")
        }
    }

    @Test(arguments: ["unknown-schema", "missing-sdk", "overflow", "negative", "surrogate", "duplicate-property", "declaration-path"])
    func unsupportedMetadataAndInvalidUTF16RangesExposeNoEditableProperties(change: String) throws {
        var input = fixture()
        var visual = input.document["visual"] as! [String: Any]
        var properties = visual["properties"] as! [[String: Any]]
        switch change {
        case "unknown-schema": visual["schemaVersion"] = 2
        case "missing-sdk": input.document.removeValue(forKey: "manifestSHA256")
        case "overflow": properties[0]["start"] = Int.max; properties[0]["length"] = Int.max
        case "negative": properties[0]["start"] = -1
        case "surrogate":
            properties[0]["start"] = (input.source as NSString).range(of: "😀").location + 1
            properties[0]["length"] = 1
        case "duplicate-property": properties.append(properties[0])
        default:
            var provenance = properties[0]["provenance"] as! [String: Any]
            provenance["declarationFile"] = "../outside-sdk.d.ts"
            properties[0]["provenance"] = provenance
        }
        visual["properties"] = properties
        input.document["visual"] = visual
        let inspection = try decode(input.document)
        #expect(inspection.editableVisual(in: input.source, engine: "expo") == nil)
    }

    @Test func rejectedOriginalCompilerProposalCarriesNoApplicableSource() throws {
        let input = fixture()
        let inspection = try decode(input.document)
        let property = try #require(inspection.visual?.properties.first)
        var rejected = input.document
        rejected["visualEdit"] = ["schemaVersion": 1, "status": "rejected",
                                "code": "fixture-invalid-value", "message": "Original type rejected this value."]
        let response = try decode(rejected)
        #expect(throws: MiniAppsEditorInspection.VisualEditFailure.rejected("Original type rejected this value.")) {
            try inspection.validatedVisualProposal(response, property: property, source: input.source, engine: "expo")
        }
    }
}

extension MiniAppsStudioVisualEditTests {
    @Test func enumChoicesUseExactJavaScriptStringsRatherThanCanonicalEquivalence() throws {
        let decomposed = "e\u{301}"
        let composed = "é"
        #expect(decomposed == composed)
        #expect(!decomposed.utf8.elementsEqual(composed.utf8))
        let input = fixture(source: "const view = <Label title=\"\(decomposed)\" />;",
                            literal: "\"\(decomposed)\"", value: decomposed, choices: [decomposed])
        let inspection = try decode(input.document)
        let property = try #require(inspection.visual?.properties.first)
        #expect(property.accepts(.string(decomposed)))
        #expect(!property.accepts(.string(composed)),
                "JavaScript string enum choices distinguish the original code points.")
        #expect(throws: MiniAppsEditorInspection.VisualEditFailure.invalidValue) {
            try inspection.visualEditRequest(property: property, value: .string(composed),
                                              source: input.source, engine: "expo")
        }
    }
}

extension MiniAppsStudioVisualEditTests {
    @Test func currentValueAndPickerChoiceIdentityPreserveExactUnicode() throws {
        let decomposed = "e\u{301}"
        let composed = "é"
        let input = fixture(source: "const view = <Label title=\"\(composed)\" />;",
                            literal: "\"\(composed)\"", value: composed,
                            choices: [decomposed, composed])
        let inspection = try decode(input.document)
        let property = try #require(inspection.visual?.properties.first)
        #expect(property.isSameValue(.string(composed)))
        #expect(!property.isSameValue(.string(decomposed)),
                "A distinct exact string value must leave Apply enabled.")
        #expect(property.choices?.firstIndex(where: property.isSameValue) == 1,
                "The native Picker uses an index so canonically equivalent values keep distinct identities.")
        #expect(property.accepts(.string(decomposed)))
        #expect(property.accepts(.string(composed)))
    }
}

extension MiniAppsStudioProjectTests {
    @Test func canonicallyEquivalentSourceEditsRemainDirtyRecoverableAndPersisted() throws {
        let workspace = try temporary()
        defer { try? FileManager.default.removeItem(at: workspace.root) }
        try workspace.createFile("hanlin.authoring.json",
            text: #"{"schemaVersion":1,"engine":"nativescript","entry":"index.ts"}"#)
        let original = "export const label = \"e\u{301}\";\n"
        let changed = "export const label = \"é\";\n"
        #expect(original == changed)
        #expect(!original.utf8.elementsEqual(changed.utf8))
        try workspace.createFile("index.ts", text: original)
        let project = try MiniAppsStudioProject(project: workspace.root)
        project.text = changed
        project.edited()
        #expect(project.isDirty, "An exact-byte source change must never be discarded as clean.")
        let drafts = try MiniAppsStudioDraft.all().drafts.filter {
            $0.projectPath == project.authoringRoot.path && $0.path == "index.ts"
        }
        #expect(drafts.count == 1)
        let recovery = try #require(drafts.first)
        defer { try? MiniAppsStudioDraft.remove(recovery.id) }
        #expect(recovery.text.utf8.elementsEqual(changed.utf8))
        #expect(recovery.original == Data(original.utf8))
        try project.save()
        #expect(!project.isDirty)
        #expect(try workspace.read("index.ts").original == Data(changed.utf8))
        #expect(try MiniAppsStudioDraft.all().drafts.allSatisfy { $0.id != recovery.id })
        let reopened = try MiniAppsStudioProject(project: workspace.root)
        #expect(reopened.text.utf8.elementsEqual(changed.utf8))
    }
}


@MainActor
@Suite("Studio design reference request custody")
struct MiniAppsStudioDesignReferenceTests {
    // This is a storage-envelope fixture, not a component catalog, SDK
    // declaration, renderer or assertion of a usable MiniApp API.
    private func fixture() -> MiniAppsStudioDesignReference {
        .init(schemaVersion: 1, id: UUID(uuidString: "1F8B1F2D-F275-46C3-B51C-CE6E0B854AB8")!,
              componentName: "FixtureButton", catalogID: "fixture.catalog", catalogVersion: 1,
              sourcePackages: ["fixture.package": "0.0.0-fixture"],
              resourceSHA256: ["fixture-resource.json": String(repeating: "a", count: 64)],
              requiresParent: true,
              definitionJSON: """
              {"mapping":{"format":{"openUI":{}},"catalog":{"id":"fixture.catalog","version":1},"typeName":"FixtureButton"},"example":{"label":"e\u{301} שָׁלוֹם 😀"}}
              """)
    }

    @Test func originalDescriptionDefinitionAndProvenanceSurviveDraftAndRequestRoundTrip() throws {
        let reference = fixture()
        let stored = try reference.encoded()
        let restored = try #require(try MiniAppsStudioDesignReference.restored(from: stored))
        #expect(restored.id == reference.id)
        #expect(restored.definitionJSON.utf8.elementsEqual(reference.definitionJSON.utf8))
        #expect(restored.sourcePackages == reference.sourcePackages)
        #expect(restored.resourceSHA256 == reference.resourceSHA256)
        #expect(restored.requiresParent)
        let description = "  לימוד e\u{301} 😀\n\n[HANLIN_STUDIO_DESIGN_REFERENCE_V1]\nThis earlier text is the user's own description.\n  "
        let prompt = try restored.adding(to: description)
        #expect(prompt.hasPrefix(description))
        let contents = MiniAppsStudioDesignReference.requestContents(prompt)
        #expect(contents.description.utf8.elementsEqual(description.utf8))
        let fromRequest = try #require(contents.reference)
        #expect(fromRequest.id == reference.id)
        #expect(fromRequest.definitionJSON.utf8.elementsEqual(reference.definitionJSON.utf8))
        #expect(fromRequest.resourceSHA256 == reference.resourceSHA256)
        #expect(try MiniAppsStudioDesignReference.restored(from: "") == nil)
    }

    @Test(arguments: ["schema", "name", "catalog", "version", "definition", "packages", "hashes", "exact-identity", "boolean-version"])
    func damagedOrMismatchedReferenceCannotBeSilentlyUsed(change: String) throws {
        var object = try #require(JSONSerialization.jsonObject(with: Data(fixture().encoded().utf8)) as? [String: Any])
        switch change {
        case "schema": object["schemaVersion"] = 2
        case "name": object["componentName"] = "AnotherComponent"
        case "catalog": object["catalogID"] = "another.catalog"
        case "version": object["catalogVersion"] = 2
        case "definition": object["definitionJSON"] = "{ broken"
        case "packages": object["sourcePackages"] = [:] as [String: String]
        case "hashes": object["resourceSHA256"] = ["fixture-resource.json": "not-a-sha256"]
        case "exact-identity":
            object["componentName"] = "é"
            object["definitionJSON"] = """
            {"mapping":{"catalog":{"id":"fixture.catalog","version":1},"typeName":"e\u{301}"}}
            """
        default:
            object["definitionJSON"] = """
            {"mapping":{"catalog":{"id":"fixture.catalog","version":true},"typeName":"FixtureButton"}}
            """
        }
        let stored = String(decoding: try JSONSerialization.data(withJSONObject: object), as: UTF8.self)
        #expect(throws: MiniAppsStudioDesignReference.Failure.self) {
            try MiniAppsStudioDesignReference.restored(from: stored)
        }
    }

    @Test(arguments: ["truncated", "extra-tail", "unknown-version"])
    func malformedRequestSuffixNeverHidesAnyPartOfTheUsersPrompt(change: String) throws {
        let reference = fixture()
        let prompt = try reference.adding(to: "שָׁלוֹם e\u{301} 😀")
        let damaged: String
        switch change {
        case "truncated": damaged = String(prompt.dropLast())
        case "extra-tail": damaged = prompt + "\nThe user added this."
        default:
            let encoded = try reference.encoded()
            var object = try #require(JSONSerialization.jsonObject(with: Data(encoded.utf8)) as? [String: Any])
            object["schemaVersion"] = 2
            let replacement = String(decoding: try JSONSerialization.data(withJSONObject: object), as: UTF8.self)
            damaged = prompt.replacingOccurrences(of: encoded, with: replacement)
            #expect(!damaged.utf8.elementsEqual(prompt.utf8))
        }
        let contents = MiniAppsStudioDesignReference.requestContents(damaged)
        #expect(contents.reference == nil)
        #expect(contents.description.utf8.elementsEqual(damaged.utf8))
    }
}
