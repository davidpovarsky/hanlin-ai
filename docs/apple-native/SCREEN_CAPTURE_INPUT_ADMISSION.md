# Original ScreenCapture request admission

Date: 2026-12-04. Scope: APPLE-NATIVE-TOOLS-05, Asana 1221037588001125 under master 1221037595047730. Execution: [SUBAGENT] /root/apple_vision, conversation conv-a88b616fc8b44157b09563ec9f370992.

## Implemented boundary

The original HanlinScreenCaptureRequest now admits incoming UTF-8 wire bytes before Data or Foundation JSON parsing. Direct typed validation admits caller-controlled free-form string and collection work before the existing JSONEncoder, Set construction and trimming. The original HanlinAppleScreenCaptureService uses that same policy at its existing validation point.

The existing decode, validate and execute signatures remain available and forward to the standard policy. New overloads accept HanlinAppleScreenCaptureInputBudget explicitly. Its public validateWireByteCount method is available for the coordinating original Host implementation to guard a known Screen request before its earlier parameter parsing. This leaf does not modify Host, Tool, registry or UI code.

The policy is immutable, Sendable and not Codable. Caller JSON cannot grant permissions, replace the policy, set an owner identity or provide a raw output URL. A trusted Swift caller can inject a different policy for its measured workload.

## Processing conventions

The defaults follow the existing Music processing policy: 64 MiB raw request JSON, 1 MiB per free-form string, 8 MiB cumulative free-form string UTF-8 and 65,536 collection entries. The Alarm family already uses the same wire/string/aggregate conventions. These are processing admission defaults, not limits on supported OCR languages, capture duration, native sampling, pixels, frames or output memory.

Free-form fields are previousFrameSHA256, typeIdentifier, videoCodec and every occurrence in recognitionLanguages. The language collection is counted before element iteration, typed bridging, Set construction or trimming. Repeated values count repeatedly. Remaining-byte subtraction avoids overflowing an accumulated count, including with trusted Int.max policies.

Raw admission conditionally inspects recognitionLanguages only when it is an actual Foundation NSArray. Malformed scalar values and within-budget malformed array elements retain the original JSONDecoder failure. An oversized actual array intentionally fails the work-count check first; focused tests cover that distinction.

The original JSONSerialization parser still constructs its result within the admitted wire size. Typed values have already been constructed by their caller before validation. The existing typed encoder and semantic validator still run after admission, and raw decode still invokes typed validation after JSONDecoder. No single-decode, total-memory or pre-caller-allocation bound is claimed. Typed admission does not invent a serialized wire-size estimate.

## Preserved behavior

All twelve original operations, exact operation-scoped request keys, successful defaults, null/unknown/inapplicable-field handling, native recording receipts and resource authority remain in the original implementation. No capture engine, parser, session owner, file store or frame pipeline is added.

The original execute cancellation check remains before validation and still exempts stop and cancel. Cancelled owners can therefore reach the original cleanup/session validation. The existing shared.cancel(ownerID:) implementation is byte-identical. Original native service code outside the forwarding overload and validation call is preserved by a whole-file inverse proof.

Picker presentation, explicit ReplayKit fallback, foreground rules, audio lease ownership, native state transitions, backpressure, OCR, recording and exclusive output publication are unchanged.

## Source and validation

Base: d03457bc94249a4e3d57fed511f6d44e7317beed. Branch: hanlin/completion-screen-input-a88b616f. Exactly five files are allocated: existing Contracts and Service, new InputBudget, new InputAdmissionTests and this document.

The new suite authors 17 methods / 54 parameterized executions for invalid policies; raw and typed UTF-8 boundaries; aggregate repeated values; collection ordering; original malformed-shape errors; JSON policy rejection; configurable work bounds; Int.max accounting; original public symbols; all-operation rejection before native capture; and original cancellation versus cleanup ordering. These counts remain AUTHORED_NOT_RUN until the exact native receipt exists.

Portable Swift 6 grammar is a source check, not Apple framework compilation. The native plan uses only this new suite and a plain-import client on the complete original four-module source closure, an isolated owned profile/cache and fresh measured resource/ownership admission after independent source review. It does not start a capture, native picker, permission prompt, recording, simulator or physical-device session.

Original evidence is retained: screen/HANDOFF-7e14e321.json records the native 13-method/49-execution and iOS device-SDK gate; screen-host/HANDOFF-4e0259f6.json records the later delivered Host/recording successor and focused two-case native gate. Those are historical source-qualified receipts and are not described as executed by this new suite. This change does not claim a newly passing full App, broad Screen suite, real-system picker, device capture or TestFlight release.

Discovery, affirmative original-delivery provenance, protected UNKNOWN roots, allocation, exact source fingerprints and eventual native receipts are under /mnt/development/projects/evidence/hanlin-completion-a88b616f/screen-input-discovery and screen-input-admission.

## Closed native acceptance for a8a26eb4

The exact production/test source a8a26eb481c433144fe823772dd81ef6d9cb7fbe passed its focused gate on 2026-12-04. This section is a documentation-only successor; the four Swift files remain byte-identical to the tested source.

| Gate | Actual result |
| --- | --- |
| Independent Media full-five source peer | SOURCE_REVIEW_CLEAR; complete Contracts and Service inverse proofs |
| Original four-module native suite | PASS, 17 methods / 54 executions; only the new InputAdmission suite selected |
| Plain public-import client | PASS, exit 0; original and explicit-budget signatures typechecked without executing the client |
| Native source identity | All 241 staged files unchanged, including 240 original Git files and the unchanged 747-byte component Package.swift |
| Closed product custody | 53 original product files, 95,376,151 bytes, hash verified |
| GCP archive custody | 318 payload files, all hashes verified; 22,860,304-byte archive |
| Physical capture, picker, permission, simulator and App gates | Not executed by this change |
| Encrypted remote archive | Not verified: the original helper returned Drive HTTP 403 RATE_LIMIT_EXCEEDED; local Mac and GCP custody remain verified |

The native run used Mac1, Xcode 27.0 build 27A266a and Apple Swift 6.4
(swiftlang-6.4.0.34.1, clang-2100.3.34.1), target arm64-apple-macosx27.0.0.
The native phase started at 19:18:43.694 UTC and closed at 19:20:05.575 UTC.
Its supervisor and native process were subsequently observed absent, and both
owned workspace/phase locks were acquired and released in the closed-custody
check. No foreign process, simulator, cache or operating-system limit changed.

The owned profile was completion-screen-input-native-a8a26eb4-a88b616f,
workspace /Users/m1/builds/hanlin-completion-screen-input-a8a26eb4-a88b616f.
The original mac-storage plan selected derived key
4cd4673385002af938b43efd and the compatible shared package depot fd3514d722678cb2d00d4674.
The command used the original four-module package and Swift test --jobs 1
--filter HanlinAppleScreenCaptureInputAdmissionTests, with its owned scratch,
configuration and security paths. The public client used plain import
HanlinScriptDeviceServices with the emitted original module. It used no
@testable import, replacement DTO or service shim.

Actual case counts were independently read from the original log and matched
the complete 17-method authored ledger. The retained compiler warning in
HanlinAppleSoundAnalysisService.swift:319 concerns an existing foreign-owned
capture and was not modified or relabeled as a Screen failure.

### Immutable acceptance records

The source manifest is native-a8a26eb4/SOURCE_MANIFEST.json, SHA256
19d488153fa47ed9d3971f34079bc8e489626a37fb0fc38f9de68fd32864f636.
The independent peer is media/peers/SCREEN-A8A26-PEER-01.json, SHA256
351696e2d295dc275c44e0b517dca8f963810fc8d3e47e0a4ce822a1458449ce.

The exact native result is
native-closure-01/evidence/native-screen-input-a8a26eb4-01-result.json,
SHA256 acffead88dd6101e5ebdbbc067147022ecb34fc48ec4eee6db26198fa0fa40cd.
The adjacent raw log has SHA256
acaf455077771c078d6850c4a4d7c26d1b5655ccd2b2f988bb946f3eb14f9b22.
The product manifest has SHA256
c9ad6a5a86fae59108c43cf299c6d91b211dfbb658d3bc5c18f32aeebb17078f.
GCP-CUSTODY-17.json, SHA256
22d02fae8459809e0d43aaf4064541efea96cb3679fe48ae8dda1ad564899bd5,
records every payload and independent method count.

The archive screen-input-a8a26eb4-native01.tar.gz has SHA256
a326484d9a8f3fdf8d01319303be3fb70d444c4db0983fa2b3d8af4c5763aa30.
REMOTE-ARCHIVE-18.json, SHA256
de48a642036c6697e41c8cbd0e813572ef451b5d14757aa04a6098549563fd4b,
retains the single unsuccessful original-helper offload attempt. No authentication,
quota, archive configuration or foreign resource was changed to work around it.

### Retained preparation diagnostics

The initial test declaration spacing error and corrected portable grammar log
remain in TEST-CANDIDATE-03.json and TEST-GRAMMAR-03/04.log. Before any native
spawn, transfer attempt 06 failed in generated Python syntax and attempt 07
encountered an unavailable tarfile filter keyword in the installed Mac Python.
Attempt 08 used the already verified regular-file archive and explicit safe
member checks, then verified all 241 original files.

After the native pass, the first independent log postprocessor had an
overescaped regular expression; the next incorrectly included the suite
summary as a method. Both failures remain in GCP-POSTPROCESS-15/16-FAILURE.json.
The final parser recognizes only method lines, matches every authored method
and count, and preserves the unchanged raw log. No production code, test
assertion, native execution, product, archive transfer or source tuple was
replayed to repair these evidence-processing errors.
