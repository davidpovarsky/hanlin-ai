# Native Shortcuts workflow fixtures

## Scope

These two public synthetic fixtures are authored through the existing Cherri compiler and custom App Intent DSL. They prepare actual-system acceptance of the original Hanlin MiniApps Share and confirmed Snippet routes. They are not a new runtime, catalog, generator or AppEntity serializer.

The original reusable Linux CLI was independently hashed at
`bdfd0287df9041b6e06aa5bf77c551550743b4b7305e06c4557a59df7abd655a`.
Its original build receipt identifies clean Cherri source
`d19b84f7b7f26f3f35cdf3680168c58813e6d4d3`.
No compiler rebuild or source edit was performed.

Both authored sources compiled successfully on 7 December 2026 at 17:43 UTC.
The Share graph has 14 actions and the Snippet graph has 8. The generated plists,
processed source, exact commands and raw compiler logs are retained in
[attempt01](attempt01). This is compilation and static graph verification only.

## App metadata and original catalog

Custom action identifiers, required parameter names and output shapes were read
from the actual ActionsLab app's `Metadata.appintents/extract.actionsdata`,
145,098 bytes, SHA256
`a0d997ac50b70c1235b3d62a87f673a9ea5b0cfe56460dd56b68b1640fd2a8ec`.
The host bundle is `com.itorah.shortcuts.kit.actionslab`.

- Prepare: `HanlinPrepareMiniAppShareIntent`, `miniApp`, `text`, `parametersJSON`.
- Exact result: `HanlinGetInvocationResultIntent`, `invocationID`.
- Confirmed snippet: `HanlinRunMiniAppSnippetIntent`, `miniApp`, `text`, `parametersJSON`.

All three are discoverable and have `openAppWhenRun=false` in those actual
metadata. The required `HanlinNativeSnippetEntity` uses its original entity
query. Cherri emits its supported Ask Each Time reference; the real Apple
picker must resolve **System Share Counter** from the original installed
fixture catalog. No serialized entity dictionary or Apple team identifier
was invented. The metadata provenance is from the prior actual host build;
the native executor must verify unchanged descriptors against its current
95dfb600 host before interpreting an import result.

## Expected Share chain

1. Run Prepare MiniApp Share, select System Share Counter in Apple's picker,
   and pass text `שלום from system Share` with JSON `{"seed":41}`.
2. Keep the returned IntentFile. Read its original JSON `command.id` before
   invoking Share, preserving that exact invocation ID as an action output.
3. Share the same original file. Select the existing ActionsLab Hanlin Share
   extension, interact twice with Choose value, and confirm after commit ACK.
4. Run Get MiniApp Result with the retained exact ID.
5. Parse the resulting JSON file, read `count`, convert to Number, multiply by
   10 using Apple's Calculate action and show the result. A count of 2 must
   produce 20 in this actual following action.

The Share action's return value is not used. The existing normal system Share
proof found zero returned items despite successful extension completion.
No last-request lookup or hidden foreground fallback is introduced.

For Snippet, the second source runs the existing confirmed Run MiniApp Snippet,
then parses `count` and applies the same Number/Calculate/Show Result chain.
Its actual interactive behavior and the catalog fixture's available surface
remain native acceptance gates.

## Signing and import

The local Apple `/usr/bin/shortcuts sign --mode anyone` attempt failed for both
files because the Mac was not signed into iCloud. Exact native errors are
retained in [apple-sign-attempt01/RESULT.json](apple-sign-attempt01/RESULT.json).
No account, credential or signing entitlement was changed.

The already implemented Cherri exact-file HubSign path then returned two AEA1
containers. Its original provenance generator binds the exact authored source,
unsigned bytes, action count and returned artifact. See
[hubsign-attempt01](hubsign-attempt01). Only the original
`AEA1_HEADER_PASS` structural tier is established here. Apple cryptographic
acceptance, import and execution are **NOT_RUN** at this checkpoint.

| File | Signed bytes | SHA256 |
| --- | ---: | --- |
| share.shortcut | 23,434 | 6c1dd9d311155fc9efa26d86d237000f1f0fef0992b856555e67efc65a074ae9 |
| snippet.shortcut | 22,977 | d21a4be1fed392b5623c5e1b8ff6e2b5184a01fb1b17459fe0fff90a84748b70 |

Use the normal signed-file import surface through Files or a browser download,
review the actions and accept Add Shortcut in the actual system UI.
Apple documents distributing shortcuts as signed files from an app or website:
[Meet Shortcuts for macOS](https://developer.apple.com/videos/play/wwdc2021/10232/).
The exact simulator file-opening UI still needs observation by its sole native
executor. No undocumented import URL or direct Shortcuts database edit is
required or qualified.

After import, Apple's documented
`shortcuts://run-shortcut?name=[name]` can run the shortcut by its actual imported
name. The signing service uses file names share/snippet; the native executor
must observe the imported name rather than assume the Cherri display name.
Official reference:
[Run a shortcut using a URL scheme](https://support.apple.com/en-euro/guide/shortcuts/apd624386f42/10.0/ios/27).

## Required native observations

Preserve a screenshot/hierarchy of the real importer and editor, original
entity selection, interactive extension or snippet, terminal action output,
exact durable UUID receipt and the following Calculate/Show action.
The app must remain out of the foreground on the tested background routes.
Cancellation must not produce a successful next-action result. Reuse current
source-qualified native artifacts without reopening an unrelated producer.

This fixture preparation does not close physical-device, current whole-app,
Hebrew/RTL, accessibility, background lifecycle, full SDK or release gates.
