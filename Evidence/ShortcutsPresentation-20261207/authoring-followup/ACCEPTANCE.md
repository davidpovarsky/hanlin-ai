# Native surface authoring follow-up

Parent source commit: `90aafc8482cb5f5f55cf0f901afd6f49257c505b`.
This change extends the original authoring declarations, generator and documentation.
It does not change a native renderer, runtime, queue or foreground route.

## Problem and source decision

The original Swift executor already emitted `kind: "share"`, and the public
`NativePresentationContext` declared it. The ScriptWidget host context used by
`$getenv("presentation")` and `$widget.presentation` still had the earlier four-kind
union. This could reject valid Share code and make authoring context checks disagree.

The existing service generator now projects `ScriptWidgetPresentationKind` from
`HanlinNativePresentationKind`, includes that actual source in its provenance, and
rejects disagreement with the exported native-surface declaration. The original
semantic context references that generated type. No second surface registry was added.

All eight changed original source/test/document paths were compared with
`7de4b7fd → 15b2857a` (Studio) and `7de4b7fd → 51db01e0` (Share): no later deltas
exist in those paths. The later Studio notification-owner changes in the reachability
generator and its generated matrix were observed and left for the combined source audit.

## Executed checks

| Check | Actual result |
| --- | --- |
| Original strict TypeScript 6.0.3 service/type suite | 11 passed, 0 failed, 0 skipped |
| Original native-program compiler/runtime Node suite | 9 passed, 0 failed, 0 skipped |
| Existing service generator freshness | PASS: 41 globals, 24 objects, 118 native methods |
| Git whitespace validation | PASS |

The previously published eight type cases remain in the same suite. Three new
cases cover original/public context agreement and Share narrowing, rejection of
future native-kind drift, and semantic checking of the published ScriptWidget
selection example. The native-program suite retains its seven prior cases and
adds two examples read directly from the published guide: original ScriptWidget
selection/output on both surfaces, and the original Expo Widgets callback effect.
These use the original compiler and ExpoWidgets bundle, not a substitute renderer.

Attempt 01 of the native-program suite passed 8/9. The existing modular text-search
fixture was absent from this sparse checkout, so that case failed with ENOENT
before executing. The exact tracked fixture was materialized without modifying its
test or source; attempt 02 passed all nine. Both logs are retained.

## Author-facing behavior

The existing system-surface guide now describes one appIntent descriptor and action
catalog for Snippet/Share, local control IDs, explicit JSON output, current-revision
acknowledgement before confirmation, true cancellation, and the separate legacy Show
session UUID. The Share recipe retains the Prepare file's exact `command.id` and
retrieves that receipt through the background Get action. It does not assume the
system Share action propagates returned items directly.

The guide identifies the actual Expo Widgets/ScriptWidget projection boundary.
It does not claim arbitrary forms, text fields, graphs, web views or a full
Expo/NativeScript runtime are supported inside a Snippet. Full-app continuation
remains explicit. The native `input` metadata alone grants no Snippet input capability.

## Acceptance boundary and remaining integration

This is authoring-source acceptance. A new SDK archive was not staged and no native
application, Apple OS Snippet, system Share end-to-end shortcut, device, archive,
signature or TestFlight gate was run by this follow-up. The preceding native
91-case result remains separately recorded as 90 passed/1 failed in
`../NATIVE-RUNTIME-ACCEPTANCE.md`; it is not relabeled by portable tests.
The original Get receipt test owner is handling that separate precision diagnosis.

The combined integration must regenerate/stage the original SDK after all native
source changes, preserve the Studio reachability delta, and consume the root's
interactive Share adapter/Prepare intent together with the request/ingress source.
The existing SDK input receipt already hashes all ScriptExtensions and
AppExtensionsSDK sources recursively; no additional fingerprint infrastructure was needed.

Exact current source/toolchain/log hashes are in `ACCEPTANCE.json`.
