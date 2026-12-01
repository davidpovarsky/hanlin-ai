# Unified Apple host bindings — implementation slice

The one native implementation and its operation contracts live in
HanlinScriptDeviceServices. The application uses the existing
HanlinSystemServicesBroker, HanlinHostServicesBroker, adapters and tool catalog.

## Wire contract

- Existing host operation apple.catalog accepts HanlinAppleCapabilityQuery.
- Existing host operation apple.invoke accepts operationID, an object named
  parameters (default {}), and schemaRevision (default 1).
- A wire operation never accepts caller identity or replacement permission
  decisions. Native execution uses the bound host context.
- Calendar operation IDs are calendar.<original EventKit operation>; the app
  manage_calendar schema forwards to HanlinCalendarOperationSchema.
- Native notification receipts distinguish acceptance from future delivery.
  Removal requests have no native completion acknowledgment; callers reconcile
  by reading pending/delivered notifications.
- Present invalid/null trigger values are errors; absence alone selects the
  documented immediate default. JavaScript rejects nonfinite/undefined/cyclic
  payloads before serialization instead of silently changing intent.

## Installed consumer paths

| Consumer | Path |
| --- | --- |
| Swift SDK | Public native DeviceServices request/result types and services |
| Swift MiniApp | Existing SwiftMiniAppHostServicesAdapter.invokeApple / appleCapabilities |
| Expo | Existing bound hostServices.apple facade |
| NativeScript | Existing session-bound @hanlin/host-services facade and native request callback |
| Agent tools | Existing NativeToolCatalog, AppleNativeTool family projections, original manage_calendar |
| Node / TypeScript free code | apple export from the original hanlin:runtime module and original durable command port |
| Python free code | Per-job native callable through original PythonRuntimeBridge; from hanlin import apple |
| JavaScriptCore free code | Per-job synchronous apple facade in the original JavaScriptCore execution context |

Node/TypeScript example using the installed execution context:

    import { apple } from 'hanlin:runtime';
    const definitions = await apple.catalog({ family: 'contacts' });
    const result = await apple.invoke('contacts.search', { query: 'David', limit: 100 });

Python uses the same native broker and native JSON contracts:

    from hanlin import apple
    definitions = apple.catalog({"family": "contacts"})
    result = apple.invoke("contacts.search", {"query": "David"})

JavaScriptCore exposes synchronous calls on its dedicated interpreter queue:

    const definitions = apple.catalog({ family: "system" });
    const result = apple.invoke("system.information");

Its existing public-API cancellation limitation for running JavaScript remains
explicit; an OS call can cooperate with cancellation, but arbitrary running
JavaScript is not reported as forcibly terminated. Python releases its GIL while
waiting for native OS work. Retained Python callbacks stay bound to their original
job and fail after that job unregisters; they cannot adopt the next job's profile.

Every job captures its own host context. A shared runtime process does not adopt
the first launcher's profile for subsequent jobs. An observer of a submitted job
does not replace or remove that job's owner context. Already acknowledged
mutations are not replayed after observation failures or late cancellation.
All embedded-language Apple calls retain their command intent and actual native
response under the original job's commands directory. Interrupted or uncertain
calls are reconciled from those receipts rather than implicitly resubmitted.

## Presentation and configuration

The original ToolPresentationProfile, NativeToolResult, NativeUIBlock and
HanlinComposerConfiguration render activity, expandable cards, native
notification settings/Maps links, contact/container lists, WeatherKit
attribution and optional user configuration. Composer preferences are applied
as explicit user values and validated before the native call.

## Verification provenance

- Exact commit 190b0bafa3dfa512e898c5c12fa5655fd960fcce:
  HanlinPlatform-Package on iOS 27 simulator passed 135 tests / 205 parameterized
  cases, zero failures and zero skipped. This predates Location, Weather and the
  later null-input corrections.
- Integration working source on 6ff5473f55 plus the recorded patch:
  19 Node 24.5.0 / Expo tests passed, covering actual execution Workers,
  owner separation, lossless streams, failure/cancellation receipts and
  pre-serialization validation. The Apple native responder in the portable
  tests is explicitly a transport fixture, not a real OS permission or mutation.
- NativeScript generated facade/declarations passed the original strict
  compiler and drift workflow after regeneration.
- On the Mac, original Host production preparation at 8502a7773f and a74db6bea4:
  195 tests passed, one long-duration test skipped, zero failures; the actual
  packed archive passed its JITless fetch check. This is Host evidence, not Apple
  permission or mutation evidence.
- Python runner with the new adapter source: 20 tests passed, one long-duration
  test skipped. It exercises original CPython/thread ownership and explicitly
  labeled language-transport fixtures. The new actual embedded Python/JSC
  native-broker tests are authored in HanlinEmbeddedAppleBindingTests and remain
  to be run in the native application.
- Full app compilation, real native mutations, cross-consumer acceptance,
  visual/device checks and release gates remain required for this slice.
