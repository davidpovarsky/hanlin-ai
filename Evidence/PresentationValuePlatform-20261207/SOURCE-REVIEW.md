# Original Platform JSON to PresentationValue boundary

## Current status

Source candidate and independent source review only. Native baseline and candidate execution are pending. The original adapter 27-case acceptance concerns its recorded older source; this change does not inherit a new runtime PASS. No Share form, mounted UI, complete application or release is qualified here.

## Original source and change

The existing application callback in `AI_HLY/Downstream/SDK/HanlinApplicationAgentHome.swift` already parses ordinary tool output with `HanlinJSONValue.decodeCanonicalJSON`, projects it with `HanlinValue.jsonValue(destination: .javaScriptBinary64)`, and decodes the original `PresentationValue`. The new public `PresentationValue(platformJSONValue:limits:)` extracts that pure boundary into HanlinPresentationKit, which already depends on HanlinPlatformContracts. The application callback now calls the same shared helper after its original parse/fallback. Its actual Host tool invocation, receipt acceptance and non-JSON text fallback are unchanged.

The helper first validates original plain-JSON structural and payload limits, preserves the original binary64 safe-integer guard, rejects object keys that the destination Swift Dictionary would merge, then calls the original JSONDecoder. It adds no parser, serializer, runtime, Host operation, catalog, permission or store. Original Codable methods remain unchanged. Only the explicit Platform-to-presentation boundary gains the new collision check.

HanlinObject preserves key identity by exact UTF-8 bytes; PresentationValue.object uses Swift String keys with Unicode canonical equivalence. An object containing both composed and decomposed equivalent keys is valid in the former and cannot be represented faithfully in the latter. The helper rejects that projection with an escaped JSON-pointer path, including nested arrays, rather than silently dropping a member. A native baseline of the original inline calls is required to confirm actual OS/runtime behavior; source reasoning alone is not a native result.

This public boundary takes HanlinJSONValue, not arbitrary binary HanlinValue. Native binary/files retain their original typed contracts and cannot be passed as JSON without an explicit schema transform. The implementation does not round integers or normalize source text. It uses the ordinary plain-JSON budget and does not count a second tagged envelope.

## Review and authored coverage

Root authored the focused change on parent1bf4f04ade9d73ac7581c69ee08d9649063083c4. Internal presentation agent-ba2fd4f17e2148db9585aa5634288be4 independently reviewed the exact candidate and found no production blocker. Its review correctly required an exact depthLimitExceeded error in the limits-order test; that assertion was tightened before source freeze. The canonical number implementation explicitly preserves negative zero as -0.0, so the native suite checks that contract too.

The original HanlinPresentationKitTests target now contains eleven methods with twenty expanded parameter cases, plus seven budget assertions inside one method: nested JSON/Hebrew/UTF-8 preservation; safe and unsafe integer boundaries with exact error paths; non-finite rejection; top-level and nested Unicode key collisions; independent sibling keys; all existing structural/string/key/payload/node limits; a six-byte plain-JSON budget; validation ordering; negative zero and finite fractions. These tests are authored and NOT_RUN at this source checkpoint.

The native reviewer reuses the original compiled Contracts and PresentationKit modules in an isolated bounded baseline. Its first link attempt stopped before runtime because the original objects carry LLVM coverage instrumentation and the small link command omitted the corresponding runtime. The failed command and logs are retained; no product case ran. The existing matching coverage link setting is being inspected before a corrected attempt. No original source or accepted adapter bundle is replaced.
