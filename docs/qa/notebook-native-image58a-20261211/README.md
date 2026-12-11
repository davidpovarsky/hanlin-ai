# Original58a native image accessibility identity

## Source proposal

Base: `58a1999f3ab44b7d6f5ec99dd0afa0d02dd8c5fa`.

The outer native OpenUI group applies a generic identifier around the trusted image's existing `hanlin-editorial-photo` identity. The original native acceptance test requires that inner photo identity. This proposal preserves the image content's own identity through the outer group. The proposal applies the existing `NodeAccessibilityIdentity` modifier from `7eb2628d4b8849bc05da6fab7877ee946c95896b` to the selected58a source.

For `Image` and `ImageBlock`, the rendered content keeps its own accessibility identity. The original trusted bundled-image branch remains responsible for the photo identifier, image trait and alt label. Denied and local-preview fallback text is not tagged as a photo. All other types, including `ImageGallery`, keep their original generic node identifier and containment.

Live and custom `Image`/`ImageBlock` content also stops exposing the generic outer group identifier; its own labels, traits and identifiers remain. The focused selected58a source/test search found no direct consumer of that generic image identifier. This is not an exhaustive proof about every external consumer.

## Exact scope

One production file changes:

`Packages/HanlinPresentationSDK/Sources/HanlinRichUI/NativeOpenUINode.swift`

The source change is one modifier call and the existing fifteen-line private modifier. The original image function, trusted bundled-image map, URL acquisition, media policy, gallery state, generation checks, test assertions, fixture, package pins and installed SDK are unchanged. Other APIs present in the earlier6b source are not part of this proposal.

## Validation and acceptance boundary

- `git diff --check`: passed.
- Independent source review: accepted, conditional on actual original native execution; exact receipt is included.
- Original test file SHA256 remains `c21c4fac5a834c9f5c87ada3f9ab51813f6a0f6876a9536700baa0b688262d84`.
- Original `OpenUILocalPreviewTests.bundledNativeImageUsesOnlyExplicitTrustedValue` remains unchanged. Its mounted trusted-image/image-trait assertion and unlisted-file negative assertion remain required.
- No compiler, native test, simulator, device, SDK installation, dependency pin or product integration action was performed for this proposal. Native status: **NOT_RUN**.
- No gallery layout, runtime, full original59 acceptance or independent ImageBlock native acceptance is claimed.

Source owner: `agent-b9056924491c4923bd4bce8bb5423d1d`, Notebook PRO01 conversation `conv-5d1c1ec613fe40c59493eafc1452cfdb`. Canonical integration and subsequent native qualification remain coordinated with the original producer and parent product owner.
