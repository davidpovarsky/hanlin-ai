# System surfaces and package actions

The installed SDK exports the declaration-only package `@hanlin/system-surfaces` alongside the original Expo, NativeScript and ScriptWidget declarations. Read `get_miniapp_sdk(engine)` and its `selectedEngine.systemSurfaces.typesPath` and `docsPath`. The staged file is copied from `Scripts/MiniApps/native-presentations.d.ts`; it contains Hanlin package metadata, not a replacement runtime implementation.

```ts
import type { WidgetAction, WidgetProgramDefinition } from '@hanlin/system-surfaces';

const run: WidgetAction = {
  id: 'run-all',
  kind: 'hostAction',
  hostAction: {
    entrypointID: 'surface-intent',
    actionName: 'surface.run',
    parameters: { surface: 'widget', challenge: 'authored-input' }
  }
};

const widget: WidgetProgramDefinition = {
  abiVersion: 1,
  sourceFormat: 'jsx',
  actions: [run],
  families: ['systemMedium']
};
```

These values belong in `script.json` as `hanlinWidget`. The rendered button names `run-all` using the original renderer's action-binding API. The same package must declare one `appIntent` entrypoint named `surface-intent` and one registered `actions[].id` named `surface.run`. The registered handler must resolve to that entrypoint's prepared source. An optional `exportedSymbol` must match the exact action name. Package registration, the authoring validator and the native compiler enforce this relationship; declaring a name alone does not install a JavaScript handler.

## Execution and results

A `hostAction` continues the declared action in the containing Expo or NativeScript foreground application. The button's App Intent requests foreground execution, validates the current installed widget/program and target action, durably enqueues one invocation, and wakes the application's existing invocation executor after enqueueing. The application checks the origin again before invoking the real registered JavaScript handler. This post-enqueue wake also covers application activation that occurred before the queue write.

The handler uses its original typed Host facade: `hostServices` from `@hanlin/expo-ui`, or `createHostServices()` from `@hanlin/host-services`. Its runtime API can invoke the available Node, TypeScript, Python, JavaScriptCore and Shell engines. Native package/session ownership and the runtime's actual availability still apply. The extension does not start a separate copy of those engines.

The queue retains the invocation ID, status, actual returned action value and error. Acceptance into the queue is not a successful runtime result. A handler that needs full runtime evidence should return or persist the actual `executeRuntime` result, including its output/error and execution identity. Per-surface native tests are required to establish that an OS tap reached that handler; source metadata and a direct unit invocation do not establish this.

## Original local actions remain available

| Declaration or surface | Execution |
| --- | --- |
| `function`, `setValue`, `reload` | Existing ScriptWidget/original renderer action path |
| `expoCallback` | Original Expo Widgets callback path |
| `hostAction` on a prepared widget | Declared same-package Expo/NativeScript action in the foreground Host |
| ScriptWidget-rendered Live Activity `hostAction` | Same validated foreground route, recorded as a Live Activity invocation |
| Native-node Live Activity action | Existing `hostServices.liveActivities.start({root, actionEntrypointID})` declaration, with a Live Activity intent and post-enqueue foreground continuation |
| Original Expo `createLiveActivity` callbacks | Original Expo Widgets ActivityKit implementation; these do not implicitly read `hanlinWidget.hostAction` metadata |
| Native snippet or translation presentation callbacks | Existing local presentation executor; `hostAction` is not a panel callback kind |

The package's foreground engine and widget renderer are separate choices. A NativeScript application can contain an original ScriptWidget widget and must retain its root `widget.jsx`, `widget.tsx`, `widget.ts`, `widget.js` or `widget.json` resource. The NativeScript authoring builder stages declared widget resources at the package root and in the module resource tree. An Expo application uses the Expo widget renderer; it does not select `widgetEngine: "scriptwidget"`. Standalone ScriptWidget packages retain their original local widget/runtime APIs and do not advertise an Expo/NativeScript foreground Host action.

## Parameters, identity and diagnostics

`hostAction.parameters` uses ordinary JSON: null, booleans, finite numbers, strings, arrays and objects. It is not the internal tagged `HanlinValue` encoding. Omission and explicit null remain distinct in the stored program. When the rendered command supplies event parameters, they override the authored defaults.

A widget action has one unique ID. A Host action must not also declare a local `handler` or `stateKey`. Runtime admission binds the origin to the actual installation, generation, widget variant, renderer, immutable program digest, family and action declaration. A supplied nonce identifies one event; exact retries return the retained durable result without replaying a completed handler, including after removal. Changed event parameters conflict with that event identity. New admissions and queued execution still validate the current installed origin; disabled, removed, replaced or mismatched origins produce a real error instead of silently running another action.

`validate_miniapp` and `build_miniapp` report invalid declarations as `MINIAPP_WIDGET_HOST_ACTION_INVALID`, with the file and offending metadata path. The original TypeScript compiler checks typed source imports against `@hanlin/system-surfaces`; for example, a function is not a JSON parameter and a Host action is not a native-panel action. Imported source-bearing packages run the same validation before installation. The application's diagnostic sheet and Send to agent action use the existing [repair workflow](IMPORT_REPAIR.md).

The SDK and native application must be built from matching source inputs. Updating a declaration file in the repository without staging a new SDK does not update the agent's environment. `stage-sdk.mjs` includes the exact contract, compiler, queue and intent source identities in the SDK input fingerprint, and the original Host preparation workflow runs the authoring tests and produces the archive. See [original upstream build](ORIGINAL_UPSTREAM_BUILD.md) for upstream version resolution and maintained source reconciliation.

## Confirmed native Snippet and interactive Share

A package can expose the same installed `appIntent` action and its
`nativePresentations[entrypointID]` program in a Snippet or the interactive
MiniApps Share extension. Both use the original installed action catalog,
installation/generation identity and native presentation executor. The surface is
chosen by the Shortcuts action; it does not require another MiniApp definition,
another action list, or a `share` entrypoint for this native presentation route.

| Route | Result contract | Foreground policy |
| --- | --- | --- |
| **Run MiniApp Snippet** | Returns the explicitly supplied result after the system confirms the current persisted revision. | Background App Intent with a native Snippet. |
| **Prepare MiniApp Share** → system **Share** → MiniApps → **Get MiniApp Result** | Prepare returns a request file. Keep its `command.id`, share that exact file, then retrieve the completed result using that exact invocation ID. | The interactive extension uses the local native renderer. It does not silently open the containing app. |
| Existing **Show MiniApp Snippet** | Retains its original immediate session UUID return. That UUID is not a completed result or a queue receipt. | Existing native Snippet behavior is preserved. |
| Full Expo/NativeScript action | Uses the existing registered foreground handler and durable invocation receipt. | Opening the full MiniApp is an explicit choice for capabilities requiring its app runtime. |

Prepare validates the current installed action and creates no queued execution.
The Share extension admits the marked request from the committed Share Inbox
batch, runs the native presentation and records confirmation or cancellation in
the original invocation queue. A request's session ID is its exact `command.id`;
a Snippet session has its own identity and does not create a Share queue receipt.
Keep the request file unchanged, including its marker and expiry. Ordinary shares
continue through the existing Share Inbox route.

### Parameters JSON admission

The public **Parameters JSON** fields on Show MiniApp Snippet, Run MiniApp
Snippet and Prepare MiniApp Share use the original codec with
`HanlinValueLimits.canonical`. They reject input larger than 1 MiB
(1,048,576 UTF-8 bytes) before allocating the JSON data or parser buffer.
The original parser then enforces its canonical structure limits, including a
maximum nesting depth of 64. Oversized input reports the existing
`HanlinContractError.sizeLimitExceeded`; syntax, duplicate-key and value
validation retain their original errors.

These entrypoints call `decode(_:as:limits:)` explicitly. The existing
two-argument `HanlinShortcutValueCodec.decode(_:as:)` API retains its
original unbounded resource policy for existing engine-owned callers.

Do not depend on the system Share action returning the extension's output items
directly into the next Shortcuts action. The explicit Get action is the supported
receipt read path in this implementation; it neither runs the action again nor
chooses the most recent request. Pending, cancelled, failed, expired or unknown
invocations are real outcomes, not successful empty results. Direct system Share
return behavior and the complete Shortcuts-to-extension-to-next-action flow still
require OS acceptance evidence.

### Request cancellation by invocation ID

**Request MiniApp Cancellation** accepts the exact UUID of an invocation already
recorded in the current host's durable queue. It requests cancellation through
the existing store and returns that receipt's recorded status as a String. It
runs as a background App Intent and does not open the containing app.

| State before the request | Returned status | Meaning |
| --- | --- | --- |
| Queued | `cancelled` | The original store cancels the queued invocation before execution. |
| Running | `running` | Cancellation has been requested. The existing execution owner still has to stop or finish its work and publish its actual outcome. |
| Terminal | The unchanged terminal status, such as `succeeded` or `cancelled` | The retained result is preserved, including a success committed after an earlier cancellation request. |
| Missing or invalid ID | The existing missing-invocation or invalid-ID error | Another invocation is never selected. |

The returned status is a snapshot; it is not a promise that running work has
stopped. Use **Get MiniApp Result** with the same invocation ID after completion
to read a successful result. Get continues to report pending, cancelled and
failed outcomes through its existing errors.

For the Share route, keep the prepared request's exact `command.id`. Prepare
alone does not enqueue the invocation, so a cancellation request before Share
admits it reports a missing invocation. The request does not replace the
extension's own Cancel control or directly dismiss its interface. A Snippet
session UUID is a separate presentation identity and is not a queue receipt for
this action. Do not substitute the latest request or another host's ID.

The action source and its isolated fixtures accompany this contract. Actual
AppIntents discovery, background cancellation and following-Shortcut consumption
remain native acceptance gates; publish a matching host before advertising the
action as installed.

### Declare one native program for both surfaces

Merge this fragment into an existing Expo package whose prepared foreground
bundle is `bundle.js` and whose registered `selection.choose` handler targets
that bundle. This is metadata plus native source, not a complete installable
application. A NativeScript package keeps its actual prepared
`nativescript/app/bundle.mjs` path and may use the same ScriptWidget presentation.

<!-- miniapp-snippet: native.selection.manifest -->
```json
{
  "entrypoints": [
    {
      "id": "selection",
      "kind": "appIntent",
      "sourcePath": "bundle.js",
      "exportedSymbol": "selection.choose"
    }
  ],
  "actions": [{"id": "selection.choose", "handler": "bundle.js"}],
  "nativePresentations": {
    "selection": {
      "engine": "scriptwidget",
      "sourcePath": "native/selection.tsx",
      "sourceFormat": "tsx",
      "actions": [{"id": "choose", "kind": "function", "handler": "choose"}]
    }
  }
}
```

The entrypoint ID `selection`, registered package action ID `selection.choose`
and local control ID `choose` have different jobs. Preserve all three exactly.
Local controls name a declared action in their native program; they do not
register a second foreground handler.

### ScriptWidget: explicit output from a local action

Save this original ScriptWidget source as `native/selection.tsx`. Its state
belongs to the current invocation, including when two shortcuts use the same
installed package concurrently. A new callback VM reads the retained state; it
does not rely on a JavaScript global surviving between taps.

<!-- miniapp-snippet: native.selection.scriptwidget -->
```tsx
export function choose(event: ScriptWidgetActionEvent<{id: string}>) {
  const context = $getenv("presentation");
  if (!context) throw new Error("A native presentation context is required");
  $storage.set("selected", event.parameters.id);
  $presentation.setResult({
    selected: event.parameters.id,
    text: context.inputText,
    surface: context.kind
  });
}

export default function render() {
  const selected = $storage.get("selected");
  $render(
    <vstack>
      <text>{selected === null ? "Choose / בחירה" : String(selected)}</text>
      <button onClick="choose" actionParameters={{id: "berakhot"}}>
        <text>Berakhot / ברכות</text>
      </button>
    </vstack>
  );
}
```

`$getenv("presentation")` and `$widget.presentation` expose the same typed native
context. The current `kind` includes `snippet` and `share`; `sessionID`
identifies that invocation. Input text and parameters come from the request,
not from a global latest-request slot.

### Expo Widgets: return the original callback effect

An Expo native presentation uses the original **Expo Widgets** compiler and
component subset. It is separate from the package's full Expo application.
For this alternative, set the same native declaration's `engine` to `expo`,
its `sourcePath` to `native/selection-expo.tsx`, and its local actions to
`[{"id":"choose","kind":"expoCallback"}]`.

<!-- miniapp-snippet: native.selection.expo -->
```tsx
import React from "react";
import {Button, Text, VStack} from "@expo/ui/swift-ui";
import type {NativePresentationPropsEffect} from "@hanlin/system-surfaces";

type Props = {selected?: string};

export default function render(props: Props) {
  return (
    <VStack>
      <Text>{props.selected ?? "Choose / בחירה"}</Text>
      <Button target="choose" onPress={(): Props & NativePresentationPropsEffect => ({
        ...props,
        selected: "berakhot",
        __hanlinPresentationEffect: {
          output: {selected: "berakhot", confirmedChoice: true}
        }
      })}>
        <Text>Berakhot / ברכות</Text>
      </Button>
    </VStack>
  );
}
```

The callback returns ordinary props plus `__hanlinPresentationEffect.output`.
The existing executor merges props into invocation-owned state and removes the
effect from the next render's props. A different or obsolete revision cannot
commit a result for the current display.

### Output, confirmation and supported controls

`$presentation.setResult(value)` and the Expo `output` effect accept ordinary
JSON: strings, booleans, finite numbers, null, arrays and objects. Explicit
`null` is a valid result; omitting output keeps the previously supplied result.
Internal `$storage` values and rendered props are not implicitly returned.
Functions, `undefined`, `bigint`, non-finite numbers and cyclic objects cannot
be native JSON results. A byte array in this JSON contract remains an array;
it does not become a file. The existing Get action can return a genuine data
result recorded by another supported action without converting its bytes.

A supplied output enables confirmation only after the original executor
acknowledges its durable current revision. Setting output does not approve or
close the surface. Cancellation seals that invocation and old callbacks cannot
revive it. The existing `$presentation.finish(text)` translation behavior is
preserved; it is not a substitute for Snippet or Share confirmation.

Declare any optional result schema in the matching registered
`actions[].outputSchema` in `script.json`. The original native descriptor binds
that action's schema for both widget and OpenUI presentations. Confirmation
validates the exact selected output before writing a terminal success. Saving
state or setting output is not proof that the schema has passed.

A schema rejection leaves the shared executor's draft nonterminal; surface
error handling still applies. **Run MiniApp Snippet** attempts to cancel its
session and propagates the error, so this core behavior does not promise an
editable retry in the same system Snippet. Omitting the schema preserves the
existing JSON-output and confirmation checks.

The confirmed action uses the shared original Shortcuts result conversion:
a string becomes a UTF-8 text file, while JSON null, numbers, booleans, arrays
and objects become a JSON file. The next Shortcuts action can read that file or
parse its JSON. No internal tagged `HanlinValue` representation is required
from an author.

| Capability | Native presentation boundary |
| --- | --- |
| Information, labels, supported layout and display components | Use the original renderer's actual supported component catalog. Inclusion in the full SwiftUI/TSX catalog does not establish Snippet support. |
| Declared buttons and supported toggle callbacks | Use the original local action path, persisted state and exact revision. |
| Free-form text fields, arbitrary forms, editable rich documents, web views, full-app graphs or full JavaScript frameworks | Do not assume these run in a Snippet or this native Share projection. Select an explicitly supported surface or open the full MiniApp explicitly. |
| `nativePresentations.*.input` metadata | Host input metadata does not make arbitrary text entry available inside a Snippet. |
| Full Expo/NativeScript, Node, TypeScript, Python or shell Host execution | Uses the existing app runtime route; the native presentation does not instantiate another copy of these engines. |

The source, generator/type tests and focused native lifecycle tests establish
specific parts of this contract. They do not establish an OS-launched Snippet,
system Share return propagation, a foreground-free end-to-end shortcut, or a
physical iPhone/iPad pass. Those remain separate acceptance gates. Ship matching
native host and staged SDK source before advertising the new actions as installed.

## Keyboard, notification content, Spotlight and capture

The three new shipping extensions and installed Spotlight/camera publication belong to the standalone MiniApps app. Hanlin retains its existing extensions and the shared SDK contracts and catalog; it does not register or publish these new system surfaces.

The foreground package keeps its original Expo or NativeScript entrypoint and runtime. Its declared system entrypoints refer to that prepared foreground bundle: normally `bundle.js` for Expo or `nativescript/app/bundle.mjs` for NativeScript. A native presentation has its own original-renderer source in `nativePresentations`; that source is separate from the foreground bundle.

| `entrypoints[].kind` | Installed system integration | Additional package declaration |
| --- | --- | --- |
| `keyboard` | MiniApps' real iOS custom keyboard extension, with installed package selection | A matching `nativePresentations[entrypointID]` |
| `notificationUI` | MiniApps' notification-content extension and existing notification category | A matching native presentation and typed notification `userInfo` |
| `spotlight` | Searchable entity for each installed declared package entrypoint | Optional `exportedSymbol`; when present it identifies exactly one registered prepared action |
| `capture` | Camera Control / locked camera extension, with foreground camera continuation and file handoff | Required `exportedSymbol` identifying exactly one registered prepared action |

These are additional exposure declarations for an installed package. They do not introduce a custom home entrypoint. The legacy Scripting/ScriptUI feature expansion remains frozen.

For example, merge the following metadata into a NativeScript package's existing `script.json`; keep the rest of its original package manifest and source files:

```json
{
  "entrypoints": [
    {"id": "keys", "kind": "keyboard", "sourcePath": "nativescript/app/bundle.mjs"},
    {"id": "notice", "kind": "notificationUI", "sourcePath": "nativescript/app/bundle.mjs"},
    {"id": "search", "kind": "spotlight", "sourcePath": "nativescript/app/bundle.mjs"},
    {"id": "photo", "kind": "capture", "sourcePath": "nativescript/app/bundle.mjs", "exportedSymbol": "capture.receive"}
  ],
  "actions": [
    {"id": "capture.receive", "handler": "nativescript/app/bundle.mjs"}
  ],
  "nativePresentations": {
    "keys": {"engine": "scriptwidget", "sourcePath": "keyboard.tsx", "sourceFormat": "tsx"},
    "notice": {"engine": "scriptwidget", "sourcePath": "notification.tsx", "sourceFormat": "tsx"}
  }
}
```

The two presentation files must exist and use their declared original renderer. Add their declared local callbacks to each presentation's `actions` array. Choose `sourceFormat` for that renderer:

| Presentation `engine` | Supported `sourceFormat` values |
| --- | --- |
| `expo` | `jsx`, `tsx`, `javascript`, `expo-layout` |
| `scriptwidget` | `jsx`, `tsx`, `javascript` |

The existing `NativePresentationDefinition` interface keeps `engine` and `sourceFormat` as separate unions for compatibility. A value satisfying that interface does not prove that the renderer/format pair is supported. In particular, `expo-layout` must use `engine: "expo"`. Run the original `validate_miniapp` and `build_miniapp` paths; an unsupported pair produces `MINIAPP_NATIVE_PRESENTATION_INVALID` before packaging. Metadata does not supply a missing renderer or JavaScript handler.

### Keyboard context and editing

An original ScriptWidget presentation reads the current document context through `$getenv("presentation")`. `keyboard.documentContextBeforeInput`, `documentContextAfterInput` and `selectedText` are optional because iOS may not supply them. `keyboard.hasFullAccess` is the current system setting. The typed bridge exposes:

```ts
$presentation.keyboard.insertText("שלום");
$presentation.keyboard.deleteBackward();
$presentation.keyboard.adjustTextPosition(-1);
$presentation.keyboard.nextInputMode();
```

Call these inside a declared local presentation action. Edits execute in order against the current `UITextDocumentProxy`. An Expo presentation callback can return `NativePresentationPropsEffect`, with `__hanlinPresentationEffect.keyboardEdits` containing the same typed operations. The surface supplies ordinary Space, Return, Delete and next-keyboard controls as well as the package's original-renderer interface.

The keyboard reads the containing app's published installed catalog; renderer state, copied resources and mutable ScriptWidget service files live in the keyboard's own container. The read-only catalog path does not create a shared lock or write shared diagnostics. Apple's current [open-access documentation](https://developer.apple.com/documentation/uikit/configuring-open-access-for-a-custom-keyboard) permits reading the containing app's shared containers without Full Access; network access and shared-container writes depend on the actual iOS setting. The Host does not add an extra opt-in for ordinary local keyboard editing.

### Notification selection and foreground continuation

Use `NotificationPresentationUserInfoV1` from `@hanlin/system-surfaces` for the notification's ordinary JSON `userInfo`:

```ts
import type { NotificationPresentationUserInfoV1 } from "@hanlin/system-surfaces";

const userInfo: NotificationPresentationUserInfoV1 = {
  "hanlin-miniapp-presentation": {
    schemaVersion: 1,
    identity: {
      installedPackageID: "the-actual-installation-id",
      packageID: "the-actual-package-id",
      generation: 1,
      entrypointID: "notice"
    },
    parameters: {message: "Ready"}
  }
};
```

Replace the example identity with the current installed identity and use the owning app's existing notification category (`CHAVRUSA_REMINDER` in its current configuration). The presentation key selects the rich interface. A notification without this key retains the ordinary notification content.

The original ScriptWidget callbacks are `$presentation.notification.openApp()` and `.dismiss()`. Expo callbacks use the equivalent `notificationAction` effect. To continue a real package action, also include the existing `hanlin-miniapp-event` envelope from the notification API. Its action entrypoint may differ from the presentation entrypoint, but its installation, package and generation must match. The extension persists the exact event through the existing durable queue before requesting the system's default notification action. The resulting queue receipt means queued; the foreground executor records actual completion or failure.

### Spotlight lifecycle

The searchable catalog follows installed packages and their explicit `spotlight` declarations. It is independent of widget configuration and does not require a widget instance. Index reconciliation includes installation, replacement, disablement and removal. Opening a result resolves the current installed identity.

A Spotlight entrypoint without `exportedSymbol` opens its package's foreground application. With an exported symbol, it continues that registered action through the existing foreground invocation path with the typed input `{source: "spotlight"}`. The action must be unique in `actions[]`, and its prepared handler must match the entrypoint's source.

### Camera and saved-file input

A `capture` entrypoint always declares an action to receive its photos. Choose the capture package in its package details, then use its foreground camera or the owning app's camera control. Locked capture uses Apple's `LockedCameraCapture` session content and the capture App Intent context; it does not access the app's package store or App Group from the locked process.

On handoff, the containing app verifies and copies the captured bytes into the selected package's Documents area before admitting the existing foreground action. The action receives `NativeCaptureInput` from `@hanlin/system-surfaces`:

```ts
import type { NativeCaptureInput, NativeCaptureFile } from "@hanlin/system-surfaces";
```

The input carries `source` (`lockedCamera` or `applicationCamera`), `sessionID`, `installedPackageID`, `packageID`, `generation`, `entrypointID`, and `files`. Each `NativeCaptureFile` has its identifier, `area: "documents"`, a relative `captures/<session>/<photo>.jpg` path, JPEG content and MIME types, byte count, SHA-256, width and height. Read the relative path through the package's existing typed Host file service. It is already in that package's Documents area.

The handoff retains its invocation identity for retries, and its durable receipt records the actual Host result. A stored capture or accepted queue message alone does not establish that its handler completed. Disabled, removed or replaced package generations cannot silently receive a capture intended for an older installation.

### Validation, types and native build

`PreparedMiniAppEntrypoint` makes `exportedSymbol` mandatory for `kind: "capture"`. The authoring validator and native analyzer also validate the actual manifest relationship. Missing or conflicting capture/Spotlight actions produce `MINIAPP_SYSTEM_ACTION_INVALID`; missing keyboard/notification native presentations produce `MINIAPP_SYSTEM_PRESENTATION_REQUIRED`. Both identify `script.json` and actionable remediation before packaging. The same diagnostics use the existing import Sheet and agent repair workflow.

The original compiler checks source against the staged declarations. Validation and build require the prepared SDK and Host from the same source inputs; the three new MiniApps extension targets also require a fresh native build. A portable TypeScript or manifest check does not establish that iOS launched a keyboard, displayed rich notification content, opened a Spotlight result or captured a photo. Those are separate native and device acceptance results.

## Original OpenUI forms in interactive Share

The installed `@hanlin/system-surfaces` declarations preserve the existing
`NativePresentationDefinition` widget interface. `NativePresentationDeclaration`
adds the explicit `OpenUIPresentationDefinition` alternative to the same
`nativePresentations` entrypoint map. Existing declarations can omit
`contentType`; an explicit widget uses `"widget"`. An OpenUI declaration must
use `"openUI"` and the fields below. Null and unknown discriminators are rejected.

This is the new original OpenUI Share source contract. Its native metadata tests
have separate evidence; editable UI, actual Shortcuts/Share round trips and
physical-device acceptance remain separate gates. It does not add OpenUI
support to Snippet or run a full Expo/NativeScript app inside an extension.

<!-- miniapp-snippet: native.openui.declaration -->
```json
{
  "contentType": "openUI",
  "sourcePath": "native/contact.openui",
  "profileID": "hanlin.standard",
  "profileVersion": 1,
  "resultStateKey": "$result"
}
```

Place this declaration under the existing `appIntent` entrypoint ID. Keep that
entrypoint's existing registered action ID and normal foreground bundle;
`sourcePath` above selects a separate original OpenUI program within the same
package. Package preparation validates its envelope and preserves the UTF-8
source verbatim. It does not feed this program into the widget TSX compiler.
The original OpenUI interpreter parses and evaluates it when the surface mounts.

The host resolves the exact profile through its original `OpenUICatalogs.host`
and `ProfileResolver` with native SwiftUI availability. The example names the
existing standard profile; publication alone cannot install a profile or grant
a capability. Use the original catalog's native coverage and component metadata.
A React catalog component, generated SwiftUI component, or native-rich opt-in is
not automatically supported by this Share profile. This adapter rejects
assistant/tool, URL, Query and Mutation callbacks; original local Set/Reset
expressions retain their existing behavior.

For a new invocation only, `$input` contains the action's JSON parameters and
`$inputText` contains its text. Reopening the same invocation preserves the
accepted draft. OpenUI variables use their exact raw top-level state keys,
including a dollar sign when present. `resultStateKey` is not a path: a literal
form key such as `contact` is also valid. A missing key prevents Done; an
explicit null, false or empty string is a result. Assign an explicit JSON object
when several fields should be returned. No entire state object is exported
implicitly. Dates retain the original JSON wire form; no native AppEntity,
binary, file or Date conversion is promised by this JSON surface.

The native boundary requires a nonempty profile ID and result key of at most
256 UTF-8 bytes without control characters, and a positive integer profile
version. TypeScript validates their types, while the original native validators
enforce these value constraints, canonical JSON limits and lossless number/key
projection.

Accepted edits pass through the existing durable revision/CAS store before the
original renderer acknowledges them. Done ends input in the extension's own
view and waits for its actual commit acknowledgment, then opts into the original
native Form validator before the original confirmation writes the terminal
result. Every named Form uses the existing required, min/max, minLength/maxLength,
email, url, numeric and pattern rules with their original typed-value and
selection-default semantics. Invalid fields stay editable and can be repaired
without reloading; the acknowledged draft may already be durable, but it cannot
be confirmed until these rules pass. Validation invokes no submit action, tool
or mutation. Standalone fields and ordinary ACK-only commit callers retain
their existing behavior. An opted-in unsupported renderer cannot authorize Done.

The same renderer generation, edit sequence and state must survive the ACK.
Cancellation retains the original terminal-winner rules and retires stale
callbacks. The declared output schema is still a separate original validation
step before the terminal write. These source capabilities do not establish
native Share, Shortcuts return or physical acceptance.

The Shortcuts sequence remains Prepare MiniApp Share → system Share → Get
MiniApp Result using the exact invocation ID returned by Prepare →
the next action. Do not select the latest request or treat a displayed UUID as
the result. A full MiniApp launch remains an explicit foreground action.
