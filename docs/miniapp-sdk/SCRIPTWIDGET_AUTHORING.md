# ScriptWidget authoring in Hanlin

ScriptWidget is an active widget engine. Legacy Scripting/ScriptUI remains frozen.

## The installed API is the authority

The author SDK retains the original ScriptWidget editor catalogs, Apache-2.0 license, notice, source revision and file digests. The component generator produces 29 native JSX tag declarations from that catalog. The service generator reads the **actual Swift JSExport protocols and installBaseAPIs bindings** included in the host, checks the original catalog's argument count and synchronous/asynchronous contract, and emits the matching callable declarations and supported native value bindings.

The current source baseline has 25 installed native objects and 125 exported methods, including the two console aliases. Evaluated support utilities, the read-only `$settings` value and Hanlin additions complete 43 declared globals, including the current native presentation bindings. The generated `scriptwidget/native-api.json` contains the exact names, method signatures, source paths and SHA-256 values for the host that was built. Counts are inventory facts, not feature limits.

| SDK resource | Purpose |
| --- | --- |
| `scriptwidget/components.d.ts` | Original catalog JSX tags and properties |
| `scriptwidget/original-api.d.ts` | Generated original native callable methods and read-only value bindings |
| `scriptwidget/service-types.d.ts` | Structured options, native result nullability and exact native awaitable |
| `scriptwidget/service-shapes.mjs` | Reviewed refinements of dictionary payloads whose native Swift boundary is `[String: Any]` |
| `scriptwidget/host-globals.d.ts` | Original evaluated utilities and Hanlin storage/environment/render additions |
| `scriptwidget/native-api.json` | Machine-readable callable/value inventory, original availability metadata and source identities |
| `scriptwidget/upstream/` | Original catalogs, revision, license and notices |

The original service objects include alarms, Bluetooth, calendar, contacts, device, documents, health, home, HTTP, iCloud JSON, location, maps, music, notifications, photos, reminders, connected services, storage, system, weather and the original declarative data-source plugin API. Native source remains authoritative for supported platform operations and responses. Type validation does not claim that an OS operation executed successfully.

`$settings` is a read-only value, available to packages declaring settings with `minimumRuntimeVersion` 1.7 or later. The native getter resolves the declared settings once on first access, using stored values or native defaults, then freezes the result and its object values. Values can be booleans, numbers, strings, null, or read-only places with `name`, `latitude` and `longitude`; an undeclared key is undefined. Settings declarations and validation remain part of the original `widget.json` contract.

Availability metadata is retained from the original catalogs. `$bluetooth.devices()` requires the `bluetooth` permission and runtime 1.9; its current native provider, `$system.cpuUsage()` and `$system.networkThroughput()` are macOS-only and report unsupported operation on iPhone/iPad. `$system.audioOutput()` is read-only: a normal no-output result is null, and its `volume` and `muted` fields are nullable. Unsupported-platform and read-error paths still raise a native JavaScript error; the nullable type does not promise a fallback for those failures. The iOS provider reads the existing audio route without activating an audio session.

### Use the actual original awaitable

The original `ScriptWidgetRuntimePromise` exposes `then(resolve, reject) -> Void`. It is awaitable. It does not implement native `catch`, `finally`, or promise chaining. The declaration preserves that behavior instead of pretending that the native result is a full JavaScript Promise.

<!-- miniapp-snippet: widget.services -->
```tsx
async function renderWidget() {
  const events = await $calendar.events({limit: 5});
  const weather = await $weather.forecast({latitude: 31.8, longitude: 35.2});
  const currentTitle: string | null = (await $music.current()).title;

  $render(
    <vstack>
      <text>{events.items.length} events</text>
      <text>{weather.hours[0].temperatureC}°</text>
      <text>{currentTitle ?? "No current item"}</text>
    </vstack>
  );
}
void renderWidget();
```

HTTP returns response text or base64, not a browser Response object:

<!-- miniapp-snippet: widget.http -->
```ts
async function readResponse() {
  const text: string = await $fetch("https://example.com/data");
  const response = await $http.getResponse("https://example.com/data");
  const status: number = response.status;
  const header: string | undefined = response.headers["content-type"];
  return {text, status, header};
}
void readResponse();
```

Storage `get/set` are Hanlin additions around original installed storage. All original `getString/setString/getJSON/setJSON/compareAndSet*/remove/keys/clear` methods still call their native implementation. Missing Hanlin `get` values are null; native JSON reads return JSON objects.

### Native option and result errors appear during authoring

Use the SDK's `scriptwidget/tsconfig.json`. It includes original component types and the service declarations without browser DOM globals. Whole-project validation is strict and checks declaration bodies.

Examples rejected by the real compiler include:

- `$weather.forecast({latitude: "north", longitude: 35})`: latitude must be numeric.
- `$notifications.schedule({key: "daily", title: "Title", body: "Body"})`: either a date or a daily schedule is required.
- `$home.setPower({id: "lamp", on: "yes"})`: on must be Boolean.
- `$health.dailyStatistics({metric: "cpu"})`: the original Health metrics are a finite native set.
- `$http.get(url).catch(...)`: catch is not a native exported method.
- Assigning a nullable music title, native Health reading, or weather precipitation/condition field directly to a non-null value is an error.

Original catalogs contain example payloads. The generator widens sample primitive values and uses verified native refinements for dynamic JSON, missing values, nullable fields, empty collections and strict option schemas. It never infers that a sample username, coordinate or document key is the only permitted value. A newly added native promise method without a reviewed result shape stops declaration generation with an actionable method name.

## Native presentations and region programs

The installed Hanlin runtime supplies `$presentation.expandSheet()` and `$presentation.finish(replacementText?)` for its native translation presentation. The native controller determines whether replacement is available. `$getenv("presentation")` returns the exact presentation context when one exists and the original empty-string fallback otherwise; `$widget.presentation` is optional. The context includes `kind`, `sessionID`, `inputText`, JSON `parameters`, and `allowsReplacement`.

<!-- miniapp-snippet: widget.presentation -->
```tsx
const context = $getenv("presentation");
if (context) {
  $render(<button onClick="select" actionParameters={{text: context.inputText}}>
    <text>{context.inputText}</text>
  </button>);
}
export function select(event: ScriptWidgetActionEvent<{text: string}>) {
  $presentation.finish(event.parameters.text);
}
```

`actionParameters` is JSON and the native handler receives `parameters` plus an optional Boolean `value`. The original native element tree is used for seven `$dynamic_island` regions: expanded leading/trailing/center/bottom, compact leading/trailing, and minimal. The function captures the original program's region trees; it does not independently start an ActivityKit activity. The Expo/NativeScript `hostServices.liveActivities` API selects the installed ScriptWidget entrypoint for that purpose. Live Activity programs receive `$getenv("liveActivity") === true` and `$widget.liveActivity === true`, including when their native actions run; the snippet/translation `presentation` context is absent on this surface.

`$component(name, builder)` is the installed diagnostic registration hook. Function components are already resolved by the JSX compiler; this hook does not create another component registry. These declarations are emitted only when the generator finds the corresponding actual host bindings. There is no `$miniapp` global.

## Build and repair

Use `get_miniapp_sdk(engine: "scriptwidget")` to find the exact installed declaration and documentation paths, then `write_miniapp`, `validate_miniapp` and `build_miniapp`. The package retains original editable sources. An import with retained source and a complete recognized authoring project, identified by the root `hanlin.authoring.json`, reruns the real compiler and reports file/line/column diagnostics. Source files alone do not establish that contract; an archived success report is not treated as a fresh typecheck.

The `.scripting` extension remains an accepted archive container for existing ScriptWidget widgets. It does not reactivate the frozen Scripting-JSC MiniApp engine.

The main app prepares widget source and resources. WidgetKit uses the installed native renderer and prepared package. A newly adopted native dependency is included by rebuilding the host and its extensions against the matching originals.

## Declaration regeneration and evidence

<!-- miniapp-snippet: widget.regeneration-commands -->
```bash
node Scripts/MiniApps/generate-scriptwidget-service-types.mjs
node Scripts/MiniApps/generate-scriptwidget-service-types.mjs --check
HANLIN_AUTHORING_TYPESCRIPT=/absolute/path/to/original/typescript/lib/typescript.js \
  node --test Scripts/MiniApps/Tests/scriptwidget-services.test.mjs
```

SDK staging invokes service generation against the actual host source before recording the output digest inventory. Source updates and generated declarations therefore share one build identity. The catalog generator remains separate and preserves the original component catalog.

The focused original TypeScript tests verify every generated native method reference, valid native option/result use and JSX, sixteen independently expected consumer errors across native services and presentation bindings, and refusal to fabricate a result schema for a newly introduced native method. Portable compiler evidence is separate from the combined Apple runtime/UI acceptance.

## Confirmed Shortcuts snippet results

The existing installed MiniApp entrypoint and its nativePresentations definition
can be selected by **Run MiniApp Snippet**. The action uses Apple's native
confirmation snippet and remains in the background. It returns only after the user
confirms the currently displayed revision and that session's explicit result has
been committed. **Show MiniApp Snippet** keeps its original immediate session-ID
return contract.

In ScriptWidget, supply a JSON value through the original presentation binding:

<!-- miniapp-snippet: widget.snippet-result -->
~~~ts
$presentation.setResult({ selected: ["א", "ב"], accepted: true });
~~~

Call this from the declared local action or when preparing the current UI state.
A plain result object, list, Boolean, number, string, or explicit null is accepted.
Undefined, nonfinite numbers, functions, cycles and other values that cannot be
encoded as JSON fail the operation. The call does not dismiss the snippet or bypass
the system confirmation. The existing $presentation.finish() retains its
translation-only meaning.

The corresponding original Expo Widgets callback returns its existing effects
field:

<!-- miniapp-snippet: widget.expo-result-effect -->
~~~ts
return {
  ...props,
  selected: value,
  __hanlinPresentationEffect: { output: { selected: value } }
};
~~~

Omitting output retains the previous explicit result; output: null supplies an
intentional null result. Internal widget storage is never used as an implicit
result. Strings return as UTF-8 text; other JSON values use the original
HanlinShortcutValueCodec canonical JSON representation. The host's shared
HanlinShortcutResultFile conversion also preserves native binary values for
other entrypoints; these JavaScript presentation result APIs accept JSON.

Each confirmed request owns an immutable UUID, input and installed-program
identity. Native controls carry the displayed state revision. A new action from
an old revision is rejected; an acknowledged nonce is not executed twice.
Confirmation seals the exact displayed revision. Cancellation writes a terminal
record even before the first render, so delayed callbacks cannot reopen the
session. The atomic state write and file synchronization complete before success
is returned. Existing session files without the additive result/terminal fields
remain readable.

This surface uses the existing prepared ScriptWidget and Expo Widgets trees with
App Intent buttons and toggles. It does not execute a full Expo/NativeScript app or
a web renderer inside the remote SwiftUI snippet. Arbitrary text fields, WebViews
and unsupported controls must use another explicitly selected presentation
surface. Actual system confirmation, cancellation and next-Shortcut consumption
remain separate Apple UI acceptance gates; source and compiler tests do not
substitute for them.

### The existing Share extension host

The same native descriptor is also admitted as the explicit share surface. The
Share host keeps the original invocation UUID as the presentation session ID and
sets requiresConfirmation to true. It uses the original intentEntities action
selection and does not publish a second MiniApp catalog.

HanlinNativePresentationContentView exposes onLoadingChanged and onExecution.
The host must clear its confirmation candidate when loading starts and retain only
the exact revision received by onExecution. That callback occurs after state
persistence and synchronization. Execution.hasOutput reflects the persisted
explicit result, including a result supplied by a prior action. An effect that
omits output does not make an existing result disappear.

Enable confirmation only when the current candidate hasOutput and loading is
false. Confirm through the same executor using that exact request and revision,
then finish the already claimed original invocation with its actual value. Cancel
through the same executor and original invocation lifecycle. These hooks do not
enqueue actions, manufacture receipts or open the foreground application.

The original initializer and its onEffect trailing closure remain unchanged.
The host initializer requires both onExecution and onLoadingChanged explicitly,
so legacy translation, keyboard and notification callers cannot silently bind to
a new callback. The Share host still owns its extension completion, result receipt
and system acceptance.
