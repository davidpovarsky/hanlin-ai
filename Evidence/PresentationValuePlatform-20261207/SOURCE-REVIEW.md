# Original Platform JSON to PresentationValue boundary

## Current status

Native baseline and candidate execution are now complete for product d427ff3fe8572df79c884618a88fc0c6cd0e5606: the original inline projection collapsed two distinct UTF-8 keys into one Swift Dictionary member at both root and nested positions; the corrected original PresentationValue boundary passed 11 Swift Testing methods / 20 expanded cases, with no failures or skips. Root independently verified 90 compact payload hashes and 64 actual Git source inputs. The separate adapter 27-case acceptance remains scoped to its own older source. This result does not qualify Share forms, mounted UI, the complete application or a release.

## Original source and change

The existing application callback in `AI_HLY/Downstream/SDK/HanlinApplicationAgentHome.swift` already parses ordinary tool output with `HanlinJSONValue.decodeCanonicalJSON`, projects it with `HanlinValue.jsonValue(destination: .javaScriptBinary64)`, and decodes the original `PresentationValue`. The new public `PresentationValue(platformJSONValue:limits:)` extracts that pure boundary into HanlinPresentationKit, which already depends on HanlinPlatformContracts. The application callback now calls the same shared helper after its original parse/fallback. Its actual Host tool invocation, receipt acceptance and non-JSON text fallback are unchanged.

The helper first validates original plain-JSON structural and payload limits, preserves the original binary64 safe-integer guard, rejects object keys that the destination Swift Dictionary would merge, then calls the original JSONDecoder. It adds no parser, serializer, runtime, Host operation, catalog, permission or store. Original Codable methods remain unchanged. Only the explicit Platform-to-presentation boundary gains the new collision check.

HanlinObject preserves key identity by exact UTF-8 bytes; PresentationValue.object uses Swift String keys with Unicode canonical equivalence. An object containing both composed and decomposed equivalent keys is valid in the former and cannot be represented faithfully in the latter. The helper rejects that projection with an escaped JSON-pointer path, including nested arrays, rather than silently dropping a member. The actual original-module native baseline confirmed that two-to-one loss at both positions; raw baseline and candidate outputs are retained.

This public boundary takes HanlinJSONValue, not arbitrary binary HanlinValue. Native binary/files retain their original typed contracts and cannot be passed as JSON without an explicit schema transform. The implementation does not round integers or normalize source text. It uses the ordinary plain-JSON budget and does not count a second tagged envelope.

## Review and authored coverage

Root authored the focused change on parent1bf4f04ade9d73ac7581c69ee08d9649063083c4. Internal presentation agent-ba2fd4f17e2148db9585aa5634288be4 independently reviewed the exact candidate and found no production blocker. Its review correctly required an exact depthLimitExceeded error in the limits-order test; that assertion was tightened before source freeze. The canonical number implementation explicitly preserves negative zero as -0.0, so the native suite checks that contract too.

The original HanlinPresentationKitTests target now contains eleven methods with twenty expanded parameter cases, plus seven budget assertions inside one method: nested JSON/Hebrew/UTF-8 preservation; safe and unsafe integer boundaries with exact error paths; non-finite rejection; top-level and nested Unicode key collisions; independent sibling keys; all existing structural/string/key/payload/node limits; a six-byte plain-JSON budget; validation ordering; negative zero and finite fractions. These exact tests executed on Mac1 with the complete original Contracts, PresentationKit and test-target sources compiled; only the new suite ran. The accepted candidate took 35.098 seconds, 19:55:54–19:56:29 UTC. This is an execution duration, not a performance benchmark.

The native reviewer reuses the original compiled Contracts and PresentationKit modules in an isolated bounded baseline. Its first link attempt stopped before runtime because the original objects carry LLVM coverage instrumentation and the small link command omitted the corresponding runtime. The failed command and logs are retained; no product case ran. The corrected baseline used the existing matching coverage link setting and executed successfully without a source change. No original source or accepted adapter bundle was replaced.

## Evidence correction and custody

The actual Swift Testing XML is test-results-swift-testing.xml (11 methods), SHA256 0a5400c7e075334d1a9b3066a02b3b347f928159cf0270b6cec65c0f76c0b2e7. The raw runtime log expands the parameterized methods to 20 cases, SHA256 f4ba14a605a74c607dd557f004357d3c24e98a18943bb8260dbe70368d086921. Initial metadata looked for an unsuffixed XML filename and incorrectly reported it missing; the corrected derivative and initial metadata are both retained, without rerunning the suite. SOURCE_MANIFEST SHA256 f0ef0b8117fd98f6d300caaf38c75d4d422a4126433817133d0b0f094807fb3d binds the actual source closure.

The 136-entry full archive was verified locally. One original encrypted archive upload returned HTTP403 at20:24:18 UTC; no retry/get or remote archival success is claimed. Source/proof a05 and archive-custody0ab are integrated into this branch.
