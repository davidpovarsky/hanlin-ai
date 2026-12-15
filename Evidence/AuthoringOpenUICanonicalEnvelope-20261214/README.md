# Original MiniApp authoring: OpenUI source envelope

## Problem and change

The original Node authoring path treated every native presentation as a widget, so a valid `contentType: "openUI"` declaration could not use the original native OpenUI presentation route. This change adds a closed OpenUI branch to the existing `miniapp-authoring.mjs`; it keeps the original package compiler, source retention, diagnostics, resource copying and package receipts.

The branch validates the native metadata envelope and declared App Intent relationship, verifies project-relative source containment and lossless UTF-8, and retains the original bytes through the existing source list. It validates a separate view with exactly one leading BOM removed, matching the original native string preparation. The native resolver still owns registered profiles/capabilities, and the original OpenUI interpreter parses the program later.

Omitted `contentType` retains the original widget behavior. Explicit `widget` and `openUI` are the only accepted discriminators; null and unknown values are rejected.

## Source and review

Receiving commit: `075a8eea64fb25a00577c46eac56accbdd831eb7`.
Production: `b8532a494b2bcee1ebcc0d677875038cf58ff0e1` → `5370d2ed6845bc4d0cec6f4655e8423e241d51aa`.
Shared fixture: `d8e711a8d846e2e6978c4c3b273c3bbac8bbc0bf` → `dcd2318b8775df2855bb3e1eb58946f794019c23`.

Two source insertions add 194 lines and remove none. Complete forward/reverse comparisons preserve all 137,939 original bytes. All 28 original methods and 160 assertion sites are retained; the final fixture has 32 methods and 189 assertion sites. Seven complete canonical tree transitions and the current receiving leaves were independently checked.

SOURCE.json identifies the complete corrected packet; AUTHOR.json records its author; MECHANICS.json and STRICT_PATCHES.json retain the actual transformations; PEER_REVIEW.json records the independent source review; ROOT_REVIEW.json records receiving-head integration review.

The scope excludes the earlier OpenUI service source63, native API46, SDK53 and fourteen recursive source-fingerprint roots. No generated manifest, lock, PBX file or native scene API changes are needed for these two Host files.

## Acceptance state

- Source and independent integration review: CLEAR.
- Actual syntax/authoring functional 32-method run: NOT_RUN at source intake.
- Native OpenUI UI, Share, Snippet, device, full SDK and release acceptance: NOT_RUN for this change.
- No historical service-only, native or old authoring result is transferred to this candidate.

The separate execution packet SOURCE `0cb3cab2565040fcbfb09283063a6ea3f21d0442` binds the genuine original 14-source fixture route. It retains the original full `^.*$` selector and all caller controls. The SDK descriptor keeps its original compiler wrapper; only the original fixture environment points to the checked dependency-free TypeScript payload. Baseline and candidate share the final fixture. Prospective outcomes are not test results.

This draft child targets the existing PR90 branch. PR90 remains pinned for its separately authorized single replacement hosted OpenUI validation. Main B retains ownership of the private Share presentation extraction and new scene callable.
