# Native MiniApp surfaces for Shortcuts

The integration reuses the installed MiniApp publication, original native presentation engines,
Share Inbox, invocation executor and durable result store. iTorahShortcutsKit remains an
independent package. Hanlin supplies optional adapters in its own SDKs.

## Entry points and ownership

| Entry point | Owning module | Behavior |
| --- | --- | --- |
| Run MiniApp Action | Existing MiniApps host | Existing installed action and original runtime dispatcher. |
| Show MiniApp Snippet | HanlinTranslationUI | Preserves the existing display action and its session-ID result. |
| Run MiniApp Snippet | HanlinTranslationUI | Native presentation plus Apple confirmation; returns an IntentFile after durable confirmation. |
| Prepare MiniApp Share | HanlinTranslationUI | Produces a request file from the original native-presentation picker; preparation does not enqueue or execute. |
| Get MiniApp Result | HanlinScriptExtensions | Reads a succeeded receipt for exactly the supplied UUID, without requesting a foreground launch or replay. |
| MiniApps Share extension | Optional HanlinMiniAppShareUI | Original Inbox ingestion and native renderer, shown only after the original executor claims the request. |

The original Wait/Await action keeps its existing behavior. The new exact-result action is additive.
The Hanlin AI Share extension retains the lightweight HanlinShareExtensionUI product.
Only the shipping HanlinMiniAppsShare target directly links the optional interactive adapter.

## Share workflow

1. Add **Prepare MiniApp Share** and select an installed action from the existing native MiniApp picker.
   Supply text and JSON parameters. The prepared request currently expires after thirty minutes.
2. Retain the returned file and read its JSON dictionary. Read the command object, then its id,
   and retain that UUID for this invocation. There is no separate top-level invocation-ID field.
3. Use the system Share action to share that exact file with MiniApps.
4. Interact with the native view. Done becomes available after explicit output has been saved
   and the view has acknowledged the displayed revision. Confirmation seals that revision.
5. After Share returns successfully, call **Get MiniApp Result** with the retained UUID.
   Feed the returned text, JSON or binary file into the next Shortcut action.

The extension supplies NSExtensionItem output through Apple's normal completion API.
Whether the system Share action forwards those items directly to the next Shortcut action
still requires real system qualification. Exact-ID lookup reads the same durable receipt
and does not depend on such forwarding.

Interactive cancellation drains the native session and invocation before releasing the
extension. Persistence failure is reported as failure, not acknowledged cancellation.
A confirmation already durably completed when cancellation arrives retains its actual result.
The system host determines whether cancelling Share terminates the Shortcut.

## Native output and state

ScriptWidget uses the original $presentation.setResult(value) contract. The original Expo
native adapter carries output in __hanlinPresentationEffect.output. Absent output disables
confirmation; explicit JSON null is a valid result. Internal widget state is not returned implicitly.

For Share, the native session ID equals the invocation UUID. The original store owns
persistence, revision fencing, program identity, nonces and terminal state. Old view
generations cannot replace a current confirmation candidate. A stale displayed revision
requires refresh before it can be confirmed. The transient Share coordinator owns UI
readiness and continuation delivery only; it adds no persistent result registry or queue.

## Declared output schemas

The canonical installed action owns its optional output schema. Publication binds the same
declaration to either the native or rich presentation descriptor, using the existing action ID,
exported symbol and prepared-handler authority. A duplicate or mismatched declaration fails;
it cannot silently become a presentation without a schema. A genuinely undeclared legacy
presentation, or an authorized action without a schema, keeps its previous optional behavior.

`HanlinNativePresentationDescriptor.outputSchema` is additive. Its initializer defaults to nil,
and old descriptor/session encodings remain valid. `bindingActionOutputSchema` resolves the
original action declaration; `bindingOutputSchema` revalidates the supplied document. A declared
schema is bound to the displayed native session using its actual canonical content. Adding,
changing or removing that schema invalidates an old confirmation even when the program and
installed generation have not changed. A caller-supplied contentHash does not override this check.

Confirmation validates the exact durable output under the original session lock before writing
a completed result. The lower Platform API accepts its existing synchronous `validateOutput`
callback and fails with `outputSchemaUnavailable` when a declared schema has no validator.
HanlinTranslationUI supplies `HanlinNativePresentationOutputSchemaValidation`, a thin adapter
over the existing bounded offline `HanlinSchemaValidation` product. Both Run MiniApp Snippet
and the native Share coordinator use `validateNative`; rich Share retains `validate`.
The existing Share helper name aliases that adapter. No extra renderer, schema engine, catalog
or result store is added, and neither HanlinPlatform nor iTorahShortcutsKit acquires an
AgentSDK dependency.

Native validation uses the original exact JSON conversion, including Int64. Rich validation
retains the original JavaScript Binary64 boundary. This distinction describes the typed
confirmation/codec boundary; it does not make an unsafe integer lossless inside a JavaScript
producer or renderer.

A rejected or unsupported result does not write a successful terminal result. The shared
confirmation core keeps the draft; Share can refresh and correct it. Run MiniApp Snippet's
existing outer error handler cancels the session and throws on a confirmation error, so this
entry point does **not** promise correction within that same system Snippet session.
Cancellation and an already completed winning result retain their original behavior.

This contract covers these presentation paths. It does not establish output-schema enforcement
for every generic Run MiniApp Action runtime. The new source and pending regressions are
recorded in [Native output-schema evidence](../../Evidence/NativeOutputSchema-20261208/README.md).
An authored test or source review is not an Apple surface acceptance result.

## Generic broker action outputs

The original MiniApp request broker also supports an optional response-validation factory.
Its original `register(target:action:capability:handler:)` declaration is retained. Hosts opt
in through the additional overload with an explicit `prepareResponseValidation` argument;
the standalone Core module still has no schema-engine dependency.

HanlinMiniAppHost resolves the original installed action's `outputSchema` and supplies the
existing `HanlinSchemaValidation` implementation. Preparation happens after authorization
and before the handler runs. The admitted route's plan stays with that request even if the
route is replaced during an asynchronous handler. The original response-size check runs
before validation, and success is recorded only after validation and cancellation checks.
Actions without an output schema retain their previous behavior.

The host validates plain native JSON, including the original Int64 representation. It also
checks that the action declaration captured during registration still matches the declaration
selected before handler launch. The original cold NativeScript generation check remains in
place; this change does not prove all later generation races in live runtimes.

This applies to existing routes that use the broker, including the original prepared Expo
and NativeScript dispatcher branches. The separate compiled-provider `performIntent` and
direct legacy JavaScript resume paths remain outside this change. The new 13-case broker
suite, app dependency wiring and explicit acceptance boundaries are recorded in
[broker response-contract evidence](../../Evidence/MiniAppResponseContract-20261208/README.md).
An authored test or source review does not establish native execution or Apple UI acceptance.

## Admission and ordinary sharing

The request has format hanlin-miniapp-share, schema version 1 and the original
HanlinScriptResumeCommand payload. Its produced filename is MiniApp Request.hanlin-share.json.
Text and parameters participate in the exact command identity. Preparation verifies the
installed publication and immutable native program without creating a receipt or queued work.

Only the exact committed Inbox batch is considered. No latest-request lookup or scan of
other batches is used. Explicitly named or marked malformed requests fail closed.
Multiple requests in one batch are rejected before admission. Ordinary shared text, links
and files retain the original flow; ordinary items do not initialize MiniApp execution storage.
The original copy path preserves NSItemProvider.suggestedName for file-URL representations.

Owned files use original Inbox verification, then bounded no-follow regular-file reads with
byte-count and SHA-256 revalidation. Canonical value limits and the original invocation
lifetime constraints remain authoritative.

## Actual surface limits

A native presentation descriptor is required. These routes use the existing ScriptWidget
and Expo native presentation implementations and their supported components. They do not
make every HanlinRichUI, SwiftUI, JavaScript, Expo or NativeScript component available in an
Apple extension. A full MiniApp window remains an explicit separate route when its engine
or interface is not supported in the extension.

Preparation currently accepts text and JSON parameters and returns a request file.
Result mapping reuses HanlinShortcutResultFile: text, top-level data or supported JSON.
These entry points do not establish arbitrary native entity/file-collection transport,
unrestricted forms or full JavaScript runtime execution. Original codec errors remain errors.

## Acceptance and remaining gates

See [the exact Share acceptance record](../../Evidence/ShortcutsShare-20261207/ACCEPTANCE.md)
and the original presentation/source receipts for candidate hashes and outcomes.
Module compilation, model/store tests, metadata and actual Shortcuts/Share UI acceptance
are separate gates. No physical-device, direct Share-forwarding, full-app or distribution
success is inferred from compilation or an isolated test bundle.
