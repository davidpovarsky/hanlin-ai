from pathlib import Path
import difflib
import gzip
import hashlib
import json
import os
import re
import subprocess

BASE = "b75b8d68a7d218c1ebb1117f64a0c474abc1d161"
GIT = "/mnt/development/projects/git-mirrors/hanlin-ai.git"
WORKTREE = Path("/mnt/development/projects/worktrees/hanlin-family-preview-vision-b75b8d68-20261128")
HANDOFF = Path("/mnt/development/projects/evidence/hanlin-two-wave-native-20261126/handoff")
DIAGNOSIS = HANDOFF / "families-xl-gallery-observability-3e987a59-b75b8d68-r1"
OUTPUT = HANDOFF / "family-preview-vision-b75b8d68-r2"
SOURCE_PATH = "AI_HLYUITests/HanlinEntrypointSystemSurfaceUITests.swift"
EXPECTED = "451bd15eaf3b40ee8e55a3fd59855c8eaff9a1ecde40bcf4a37ddfce822c91fc"

HELPERS = r'''    private static func widgetFamilyImageTextObservation(
        _ png: Data, sizeLabel: String, familyNames: [String]
    ) throws -> (matches: Bool, evidence: [String: Any]) {
        guard !png.isEmpty && png.count <= 16 * 1024 * 1024 else {
            return (false, ["outcome": "image-byte-bound"])
        }
        let request = VNRecognizeTextRequest()
        request.revision = VNRecognizeTextRequestRevision3
        request.recognitionLevel = .accurate
        request.recognitionLanguages = ["en-US"]
        request.automaticallyDetectsLanguage = false
        request.usesLanguageCorrection = false
        request.customWords = []
        try VNImageRequestHandler(data: png, options: [:]).perform([request])
        let observations = request.results ?? []
        var evidence: [String: Any] = [
            "revision": request.revision, "recognitionLevel": "accurate",
            "recognitionLanguages": request.recognitionLanguages,
            "automaticallyDetectsLanguage": request.automaticallyDetectsLanguage,
            "usesLanguageCorrection": request.usesLanguageCorrection,
            "customWords": request.customWords, "minimumConfidence": 0.90,
            "observationCount": observations.count
        ]
        guard observations.count <= 128 else {
            evidence["outcome"] = "observation-count-bound"
            return (false, evidence)
        }
        var rows: [[String: Any]] = []
        var recognizedFamilies = Set<String>()
        var requestedMatch = false
        for observation in observations {
            guard let text = observation.topCandidates(1).first else { continue }
            guard text.string.count <= 1024 else {
                evidence["outcome"] = "recognized-text-bound"
                evidence["rows"] = rows
                return (false, evidence)
            }
            let frame = observation.boundingBox
            rows.append(["text": text.string, "confidence": Double(text.confidence),
                         "boundingBox": [Double(frame.minX), Double(frame.minY),
                                         Double(frame.width), Double(frame.height)]])
            let normalized = text.string.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            for family in familyNames where normalized == family.lowercased() ||
                normalized == family.lowercased() + " widget" {
                recognizedFamilies.insert(family)
                if family == sizeLabel && text.confidence >= 0.90 { requestedMatch = true }
            }
        }
        let matches = requestedMatch && recognizedFamilies == Set([sizeLabel])
        evidence["rows"] = rows
        evidence["recognizedFamilies"] = recognizedFamilies.sorted()
        evidence["matchesRequestedFamily"] = matches
        evidence["outcome"] = matches ? "exact-family-text" : "no-unambiguous-family-text"
        return (matches, evidence)
    }

    private func widgetFamilyPreviewTextObservation(
        _ preview: XCUIElement, frame: CGRect, sizeLabel: String, familyNames: [String],
        galleryEnd: Date, pageIndex: Int
    ) -> (selected: Bool, evidence: [String: Any]) {
        let label = "widget-family-gallery-" + String(pageIndex) + "-preview-text"
        var evidence: [String: Any] = [
            "source": "actual-generic-preview-image", "attachmentLabel": label,
            "frame": widgetStateFrame(frame), "startedAt": widgetStateTimestamp(),
            "startedUptime": ProcessInfo.processInfo.systemUptime, "selected": false
        ]
        func currentPreviewAttributes() -> (label: String, value: String, identifier: String, screen: CGRect)? {
            guard preview.exists && preview.isHittable && preview.elementType == .button,
                  preview.frame == frame else { return nil }
            let screen = springboard.frame
            let actualLabel = preview.label
            let actualValue = preview.value as? String ?? ""
            let identifier = preview.identifier
            guard screen.contains(frame), identifier.count <= 1024,
                  actualLabel.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == "hanlin miniapps, hanlin script",
                  actualValue.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == "widget" else { return nil }
            let named = springboard.buttons.matching(NSPredicate(
                format: "label MATCHES[c] %@", "\\s*Hanlin MiniApps, Hanlin Script\\s*")).allElementsBoundByIndex
            guard named.count <= 128 else { return nil }
            let visibleCount = named.filter { element in
                element.exists && element.isHittable && screen.contains(element.frame)
            }.count
            guard visibleCount == 1, preview.descendants(matching: .any).count == 0 else { return nil }
            return (actualLabel, actualValue, identifier, screen)
        }
        guard Date() < galleryEnd && Date() < deadline, let before = currentPreviewAttributes(),
              Date() < galleryEnd && Date() < deadline, let directory = runDirectory else {
            evidence["outcome"] = "preview-or-deadline-not-admitted"
            return (false, evidence)
        }
        evidence["previewLabel"] = before.label
        evidence["previewValue"] = before.value
        evidence["previewIdentifier"] = before.identifier
        evidence["screenFrame"] = widgetStateFrame(before.screen)
        let png = preview.screenshot().pngRepresentation
        evidence["capturedAt"] = widgetStateTimestamp()
        evidence["capturedUptime"] = ProcessInfo.processInfo.systemUptime
        evidence["pngBytes"] = png.count
        evidence["pngSHA256"] = SHA256.hash(data: png).map { String(format: "%02x", $0) }.joined()
        guard !png.isEmpty && png.count <= 16 * 1024 * 1024 else {
            evidence["outcome"] = "image-byte-bound"
            return (false, evidence)
        }
        let attachment = XCTAttachment(data: png, uniformTypeIdentifier: "public.png")
        attachment.name = label; attachment.lifetime = .keepAlways; add(attachment)
        do {
            try png.write(to: directory.appendingPathComponent(label + ".png"), options: .atomic)
            guard Date() < galleryEnd && Date() < deadline else {
                evidence["outcome"] = "deadline-before-recognition"
                return (false, evidence)
            }
            let text = try Self.widgetFamilyImageTextObservation(png, sizeLabel: sizeLabel, familyNames: familyNames)
            evidence["textObservation"] = text.evidence
            evidence["recognizedAt"] = widgetStateTimestamp()
            evidence["recognizedUptime"] = ProcessInfo.processInfo.systemUptime
            guard Date() < galleryEnd && Date() < deadline, let after = currentPreviewAttributes(),
                  after.label == before.label, after.value == before.value,
                  after.identifier == before.identifier, after.screen == before.screen,
                  Date() < galleryEnd && Date() < deadline else {
                evidence["outcome"] = "stale-preview-or-late-recognition"
                return (false, evidence)
            }
            evidence["postPreviewBindingMatched"] = true
            evidence["outcome"] = text.matches ? "exact-family-image-observed" : "family-image-not-matched"
            evidence["selected"] = text.matches
            return (text.matches, evidence)
        } catch {
            evidence["outcome"] = "image-observation-error"
            evidence["error"] = String(String(describing: error).prefix(1024))
            return (false, evidence)
        }
    }'''

CALLER_INSERTION = '''            capture(springboard, "widget-family-gallery-" + String(index))
            var imageSelected = false
            let exposedFamily = normalized.contains { value in
                familyNames.contains { value == $0.lowercased() || value == $0.lowercased() + " widget" ||
                    value == "widget, " + $0.lowercased() }
            }
            if !selected && normalized.contains("hanlin script") && !exposedFamily {
                let namedPreviews = rows.indices.filter {
                    (rows[$0]["label"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ==
                        "hanlin miniapps, hanlin script" && observedElements[$0].element.elementType == .button
                }
                if namedPreviews.count == 1, let previewIndex = namedPreviews.first,
                   (rows[previewIndex]["value"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == "widget" {
                    let preview = observedElements[previewIndex]
                    let observation = widgetFamilyPreviewTextObservation(
                        preview.element, frame: preview.frame, sizeLabel: sizeLabel, familyNames: familyNames,
                        galleryEnd: end, pageIndex: index)
                    imageSelected = observation.selected
                    pages[pages.count - 1]["previewTextObservation"] = observation.evidence
                    pages[pages.count - 1]["accessibilitySelected"] = selected
                    pages[pages.count - 1]["selected"] = selected || imageSelected
                    record["galleryPages"] = pages
                    try require(Date() < end && Date() < deadline, "The bounded actual gallery traversal did not offer this named family.")
                }
            }
            if selected || imageSelected {
'''


def digest(data):
    return hashlib.sha256(data).hexdigest()


def one(text, old, new):
    assert text.count(old) == 1
    return text.replace(old, new, 1)


def functions(text):
    pattern = re.compile(r"(?m)^    (?:(?:private|public|internal|fileprivate|override|static|class|nonisolated|final)\s+)*func\s+([A-Za-z_]\w*)")
    result = []
    for match in pattern.finditer(text):
        end = re.search(r"(?m)^    }$", text[match.end():])
        assert end
        body = text[match.start():match.end() + end.end()]
        result.append({"name": match.group(1), "source": body, "sha256": digest(body.encode())})
    return result


def main():
    assert not OUTPUT.exists()
    source = subprocess.check_output(["git", "--git-dir", GIT, "show", BASE + ":" + SOURCE_PATH])
    assert digest(source) == EXPECTED
    working = (WORKTREE / SOURCE_PATH).read_bytes()
    assert digest(working) == "d24cb0dc8a4c062e6c32770fae8194b012aa2a50667dd47cd5aac6b7dc7a08a3"
    diag_manifest = (DIAGNOSIS / "MANIFEST.json").read_bytes()
    assert digest(diag_manifest) == "eeb92d620630c0d4c4c566de320662326f57b22f4e1a41f4d63832faf334039f"
    binding = json.loads((DIAGNOSIS / "source-binding.json").read_bytes())
    original = next(x["source"] for x in binding["functions"] if x["name"] == "openWidgetFamilyGallery")
    assert source.decode().count(original) == 1
    replacements = [
        ("            var rows: [[String: Any]] = []\n",
         "            var rows: [[String: Any]] = []\n            var observedElements: [(element: XCUIElement, frame: CGRect)] = []\n"),
        ('                             "frame": widgetStateFrame(frame)])\n',
         '                             "frame": widgetStateFrame(frame)])\n                observedElements.append((element, frame))\n'),
        ('            capture(springboard, "widget-family-gallery-" + String(index))\n            if selected {\n', CALLER_INSERTION),
        ('                                            "The observed named family page has no unique Add Widget control.")\n                return\n',
         '                                            "The observed named family page has no unique Add Widget control.")\n                if imageSelected {\n                    try require(Date() < end && Date() < deadline, "The bounded actual gallery traversal did not offer this named family.")\n                }\n                return\n'),
    ]
    updated = original
    for old, new in replacements:
        updated = one(updated, old, new)
    inverse_gallery = updated
    for old, new in reversed(replacements):
        inverse_gallery = one(inverse_gallery, new, old)
    assert inverse_gallery == original
    combined = updated + "\n\n" + HELPERS
    candidate = one(source.decode(), original, combined)
    imports = [("import CoreFoundation\n", "import CoreFoundation\nimport CryptoKit\n"),
               ("import UIKit\n", "import UIKit\nimport Vision\n")]
    for old, new in imports:
        candidate = one(candidate, old, new)
    inverse = one(candidate, combined, original)
    for old, new in reversed(imports):
        inverse = one(inverse, new, old)
    assert inverse.encode() == source
    old_functions, new_functions = functions(source.decode()), functions(candidate)
    old_tests = [x for x in old_functions if x["name"].startswith("test")]
    new_tests = [x for x in new_functions if x["name"].startswith("test")]
    assert len(old_tests) == len(new_tests) == 52 and old_tests == new_tests
    excluded = {"openWidgetFamilyGallery", "widgetFamilyImageTextObservation", "widgetFamilyPreviewTextObservation"}
    assert [x for x in old_functions if x["name"] not in excluded] == [x for x in new_functions if x["name"] not in excluded]
    assertion_pattern = r"(?m)^.*(?:try require\(|XCTAssert|XCTUnwrap|bounded\(|for index in 0\.\.<12|setUpWithError|timeout:).*$"
    original_lines = re.findall(assertion_pattern, original)
    candidate_lines = re.findall(assertion_pattern, updated)
    remaining = candidate_lines.copy()
    for line in original_lines:
        remaining.remove(line)
    assert len(remaining) == 2 and all("Date() < end && Date() < deadline" in line for line in remaining)
    OUTPUT.mkdir(); os.chown(OUTPUT, 1002, 1002)
    def write(name, data):
        if isinstance(data, str): data = data.encode()
        p = OUTPUT / name
        with p.open("xb") as out: out.write(data)
        os.chown(p, 1002, 1002); os.chmod(p, 0o644)
    patch = "".join(difflib.unified_diff(source.decode().splitlines(True), candidate.splitlines(True),
                                       fromfile="a/" + SOURCE_PATH, tofile="b/" + SOURCE_PATH))
    write("original-ui.swift.gz", gzip.compress(source, mtime=0))
    write("candidate-ui.swift.gz", gzip.compress(candidate.encode(), mtime=0))
    write("source.patch", patch)
    write("source.patch.gz", gzip.compress(patch.encode(), mtime=0))
    incremental = "".join(difflib.unified_diff(working.decode().splitlines(True), candidate.splitlines(True),
                                             fromfile="a/" + SOURCE_PATH, tofile="b/" + SOURCE_PATH))
    write("r1-to-r2.patch", incremental)
    write("original-gallery.swift", original + "\n")
    write("candidate-gallery.swift", updated + "\n")
    write("new-helpers.swift", HELPERS + "\n")
    write("inverse.json", json.dumps({"imports": imports, "galleryReplacements": replacements,
                                      "helperInsertion": HELPERS, "wholeFileInverse": True}, indent=2) + "\n")
    receipt = {"schema": 1, "status": "SOURCE_CANDIDATE_NOT_COMPILED_OR_EXECUTED", "base": BASE,
               "path": SOURCE_PATH, "originalBytes": len(source), "originalSHA256": digest(source),
               "candidateBytes": len(candidate.encode()), "candidateSHA256": digest(candidate.encode()),
               "patchSHA256": digest(patch.encode()), "wholeFileInverse": True,
               "originalFunctionCount": len(old_functions), "candidateFunctionCount": len(new_functions),
               "preservedOriginalTestMethods": 52,
               "preservedOtherOriginalFunctions": len(old_functions) - 53,
               "preservedOriginalAssertionAndBoundLinesInGallery": len(original_lines),
               "additionalCallerAndFinalDeadlineGuards": remaining, "newHelperCount": 2,
               "previousCandidateSHA256": digest(working), "incrementalPatchSHA256": digest(incremental.encode()),
               "diagnosisManifestSHA256": digest(diag_manifest),
               "preparationNote": "R1 is retained separately. R2 binds actual attributes and exact named-preview uniqueness before/after recognition and rejects any returned observation after the original deadline before another swipe.",
               "pending": ["Independent source review", "Root-admitted offline own-image recognition", "Final Apple whole-file compilation", "Original native Families acceptance"]}
    write("validation.json", json.dumps(receipt, indent=2) + "\n")
    write("preserved-function-identities.json", json.dumps([{k: x[k] for k in ["name", "sha256"]} for x in old_functions], indent=2) + "\n")
    # This is the one authorized working-source mutation, after exact forward/inverse checks.
    (WORKTREE / SOURCE_PATH).write_bytes(candidate.encode())
    os.chown(WORKTREE / SOURCE_PATH, 1002, 1002)
    print(json.dumps(receipt))


if __name__ == "__main__":
    main()
