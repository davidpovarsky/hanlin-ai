# MiniApp OpenUI Share adapter

Status: source-only adapter awaiting integrated native qualification. The original renderer and Platform value bridge exist; this adapter has not passed an integrated native or system Share gate. Shortcuts routing, metadata extraction, actual form input and the following Shortcuts action require separate measured acceptance.

## Source ownership

The optional original HanlinMiniAppShareUI product consumes HanlinRichUI/OpenUIBlock, HanlinPresentationKit/MessageOpenUIStateStore and OpenUICommitScope. It does not create a renderer, parser, task store, catalog, AI dispatcher or outcome coordinator. HanlinMiniAppShareSession and the NativePresentation executor continue to own the invocation, durable revision, confirmation and cancellation. Root owns the lower metadata/descriptor/program publication and package graph; this lane adds only the narrow upper files and tests.

## Declared form result

The OpenUI program and its original profile are pinned by the installed package. A declaration uses contentType openUI, a sourcePath, an exact profileID/profileVersion and a required resultStateKey. The installed descriptor also pins the program reference/hash and permits the share surface explicitly. A metadata declaration does not prove a profile or catalog is installed; the upper host resolves the exact original reference with ProfileResolver and .swiftui availability.

Original OpenUI variables are raw top-level state keys including their dollar sign. For example, declaring $result uses resultStateKey `$result`. Matching uses exact UTF-8 bytes, without Unicode aliasing, path interpretation or implicit state export. A missing key cannot confirm. A present null, false or empty string is a value. The result can be an explicitly assigned object for multiple fields. Original date wire objects remain JSON objects; this surface does not claim native Date/AppEntity output conversion.

The lower original state seeds `$input` from request.parameters and `$inputText` from request.inputText only when creating the invocation. Inputs can be JSON scalars, arrays or objects. Remounting or resuming never overwrites edited variables with the original input. Binary and other values without a lossless plain-JSON representation must use a supported different input path; they are not silently flattened. The original bounded Platform/Presentation conversion rejects unsafe integer coercion and colliding destination keys.

## Done and cancellation

The upper presentation retains one original MessageOpenUIStateStore and one original OpenUICommitScope. The original renderer's throwing state-validation callback converts the full merged candidate and synchronously stages it through the existing durable CAS. Only a successful write replaces the current prepared revision; the original state store then accepts the values and acknowledges that renderer input. No asynchronous void onChange save is used. Failed validation or a stale/cancelled/profile-changed session leaves the previously accepted state intact and keeps unacknowledged native typing as a draft. Accepted edits therefore survive owner recreation before Done. A view mount gets a fresh lease. An older callback cannot regain authority when that same presentation object is mounted again. Before refresh discards an owner, cancellation starts or a terminal result finishes, the original session calls retireMount() synchronously. This permanently retires that owner's local mount witness, including a late onAppear; ordinary disappearance alone still permits a fresh active mount. Retiring this witness never writes a durable outcome.

The existing Share session calls acknowledgedValues(endingInput:) during explicit Done. Its input closure ends native/marked text only in this extension's mounted view. The original transport then waits for the exact renderer's input acknowledgement and runs the original native Form validator against that same generation, edit sequence and acknowledged state. Invalid fields return a retryable commit failure, without poisoning renderer readiness or reloading the draft. The upper host checks the original live catalog, artifact, session revision, identity, profile and mount before accepting the snapshot. It validates the aggregate plain-JSON state budget and requires the exact declared output key.

A missing declared result at Done leaves the already accepted draft durable. Returning acknowledged values does not complete an invocation. The existing session must call stageRich with the owner's latest prepared revision, then confirm the returned revision. Both operations retain the original locking and terminal winner rules. Cancellation uses the existing cancel operation; an already committed success remains success. Failures keep the editable state available and do not open the main app. Each accepted input updates the same owner's prepared revision. After a separate caller stages a change, it must use that returned revision for confirmation or an explicit refresh; a superseded owner cannot write again.

## Capabilities and limits

This first adapter uses the original native OpenUI controls and their existing local interpreter. The live .swiftui implementation still uses a hidden WKWebView for original parsing/evaluation. It is not a widget engine, arbitrary JavaScript runtime or Snippet capability claim. Original native support remains the subset listed by the bundled catalog metadata and NativeOpenUINode; an available profile does not imply every React component has a native mapping.

The adapter rejects host ToAssistant/default-button, URL, Query and Mutation callbacks. It does not translate them into MiniApp actions or AI calls. Original local Set/Reset expressions remain local. Direct native links are also discarded by the host environment. Existing renderer asset/media behavior is not replaced by the adapter.

An input acknowledgement alone retains its existing transport and durable-draft semantics. Share Done explicitly opts into the same validation loop used by original native Form submission, after that ACK and before Done returns values for terminal confirmation. It validates all named Forms using the pinned lang-core rules: required, min/max, minLength/maxLength, email, url, numeric and pattern. Values and selection defaults keep the original interpreter semantics; no independent coercion or rule engine is introduced. Untouched required fields are included. Invalid rules leave the accepted draft editable, and repair can be retried without remounting.

Validation does not invoke a submit action, tool or mutation. Original Set/Reset remain available to repair the form; standalone fields and default ACK-only commit callers are unchanged. The public validation overload fails closed when the renderer cannot return a Form-validation result, including React. This adds no React or other-surface Form-Done capability. In live policy, a mixed action plan may still make local changes before a later unsupported host action fails; there is no whole-plan atomicity claim.

## Acceptance scope

New focused tests cover declared-key isolation, absent versus null, Unicode key identity, original date/negative-zero output, resumed values, original numeric/collision checks, aggregate JSON limits and exact profile admission. Original-store cases also exercise remount leases, invalidation before mount, revision replacement, cancellation and rejected host actions. Mounted component tests also cover accepted input surviving owner recreation, a missing result preserving durable input, and real renderer rejection after cancellation, revision replacement or a profile change. The held-ACK test uses the actual bundled OpenUIBlock, UIKit Input and original commit operation; it holds the real acknowledgement reply, then checks successful confirmation, cancellation, a newer durable revision and failed reply delivery. The earlier 26-method / 37-case record is a historical source-review cohort, not the current suite total. Its native qualification and every newer authored case remain NOT_RUN until compiled and executed against their exact lower contract and real original resources. These authored mounted cases still require actual native execution; physical marked-text composition and independent concurrent invocations remain separate acceptance work. Actual Share and Shortcuts execution, final receipt/Get output, the next action and absence of foreground app launch remain separate gates.


## Form Done validation evidence

The focused JavaScript cases execute the actual bridge and original native interpreter with
the existing WK-message test endpoint. They cover untouched required fields, original
numeric and length bounds, typed values, several named Forms, repair without reload,
ACK-only callers, and edited/replaced/disposed or changed-state acknowledgements. Original
Form submission, selection/default behavior and local Set repair keep their existing tests.
A new mounted Share case and commit-scope cases are authored but remain **NOT_RUN** on
Apple platforms. JavaScript/source checks do not prove native UI, package compilation,
Share return propagation or physical acceptance.

The new public `OpenUICommitScope.commitPendingChanges(for:validatingFormRules:validating:)`
overload is an explicit native-Form opt-in. The original public overload remains ACK-only.
Share requests the opt-in; the original scope, MessageOpenUIStateStore and Share session
retain all identity, state, cancellation and terminal authority.

## Separate-package consumer boundary

The adapter uses only public Presentation SDK APIs. Its local mount, renderer, identity and overlapping-Done guards throw the existing public `HanlinNativePresentationError.staleAction`; they never name the Presentation package's internal commit-error enum or write a terminal outcome. Errors thrown by the original public commit operation pass through unchanged.

A source review of the first unexecuted candidate found cross-package references to `package`-scoped `OpenUICommitError`, non-Equatable error-value assertions, and a test call missing the public `validating:` argument. These are corrected in the owned adapter/test files without broadening original renderer visibility. Exact public-error pattern matchers preserve the expected stale-authority cause. The failed-reply test now requires its unique original WK exception message; the three renderer-rejection cases require the original public validator's exact localized reason, so unrelated timeout/readiness failures cannot satisfy them. Original state, input preservation and durable revision assertions remain.

A flat single-package native wrapper would conceal package access-control failures. The pending native qualification must preserve the original HanlinPlatform, HanlinPresentationSDK, HanlinExpoRuntime and HanlinAppExtensionsSDK package identities, independently of the dynamic host's single-image link ownership. That historical 26-method / 37-case count is retained for provenance; it does not describe the current test files. Newer authored upper cases likewise require their own native qualification.

## Declared action output schema

The installed action's optional output schema is checked after acknowledged values are staged
and before the original confirmation operation writes a completed result. The existing Share
adapter name delegates to the shared `HanlinNativePresentationOutputSchemaValidation.validate`
in HanlinTranslationUI. It uses the original bounded offline schema engine and preserves the
JavaScript Binary64 conversion policy. A declared schema without a usable validator fails
closed; a rejected result remains a durable draft, and an already completed winner is retained.

This output assertion is separate from the Form-Done validation described above. Neither
step triggers a Form action, and neither broadens the original component-specific rule semantics.
The shared schema adapter adds no renderer, action dispatcher or state owner. See the
[shared presentation contract](MiniAppShortcutsSurfaces.md#declared-output-schemas) and
[exact new candidate evidence](../../Evidence/NativeOutputSchema-20261208/README.md).
