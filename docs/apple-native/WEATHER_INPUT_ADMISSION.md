# Original Weather request input admission

## Scope and behavior

The original Weather request decoder now admits UTF-8 wire bytes before creating
its Data or parsing JSON. The change is limited to the original contract, a
trusted Swift policy, this document and one new focused test suite. The original
WeatherKit service remains the sole provider implementation.

HanlinAppleWeatherInputBudget is an immutable Sendable Swift value and is not
Codable. Its maximumRequestJSONBytes defaults to 1,048,576; the boundary is
inclusive. A trusted Swift caller may supply a different positive ceiling,
including a larger one. Zero and negative ceilings fail validation with
HanlinAppleDeviceServiceError.invalidRequest("invalid_weather_input_budget").
A negative known count or count over the chosen ceiling fails with
HanlinAppleDeviceServiceError.invalidRequest("weather_request_json_byte_limit").

The policy has no date, horizon, result-count, distance, region or paging quota.
All original request semantics and native provider limits remain in force.
The already-owned String is counted through its UTF8 view; no reduced peak-memory
or timing measurement is claimed.

## Public API

The exact original function signature remains available, including as a function
reference:

    public static func decode(_ json: String) throws -> Self

It forwards to the required-budget overload with the standard policy:

    public static func decode(
        _ json: String, budget: HanlinAppleWeatherInputBudget
    ) throws -> Self

The policy also exposes the count-only entry needed by existing trusted Host
boundaries:

    public func validateWireByteCount(_ count: Int) throws

After admission, the original sequence is unchanged: Data, the original shared
date decoder, original object/key validation, then request.validate(). No second
decoder, request model, executor, grant or registry is introduced. JSON fields
cannot select or widen the policy; existing operation keys still govern admission.

The raw request is scalar-only: fixed operation/unit enums, coordinate values,
dates and optional integer paging. Direct typed validation and its initializer
are unchanged. No redundant typed string/collection accounting was added.

## Original behavior retained

All twelve original operations remain: current, hourly, daily, minute, alerts,
availability, attribution, forecast, dailySummary, hourlyStatistics,
dailyStatistics and monthlyStatistics. Their request keys, required coordinate,
unit selection and default native queries are unchanged. Allowed optional null
fields still decode as nil; invalid keys and original semantic errors remain
distinct from the new wire-budget errors.

The original shared ISO timestamp parser still requires an explicit timezone and
retains its fractional/whole-second handling. Dates are not reconstructed or
rounded by this change. Date interval pairing/order, positive limit and
nonnegative offset keep their original validation. Caller-controlled large
intervals and paging remain valid when the original semantics admit them.

The entire WeatherKit service, cancellation ordering, authorization/account
configuration, attribution, unit conversions, forecast/history projections,
independent data sets, counts and paging remain unchanged. This change does not
contact Apple, create WeatherService or assert live WeatherKit availability.

The original shared HanlinAppleWireRequest implementation, all result DTOs, the
catalog and both previous Weather test files remain byte-identical.

## Earlier Host/Tool boundary

At the allocated base, the original HanlinSystemServicesBroker first creates
Data(parametersJSON.utf8) at its generic Apple entry and later invokes Weather
decode. This leaf protects the native Weather decoder only. It does not claim
the generic Host/Tool/apple.invoke envelopes have been bounded.

Root owns that earlier boundary and may call the same public count validator
after the original family/capability/operation checks. No central Host, Tool,
global catalog, metadata, graph, localization or entitlement file is changed here.

## Focused acceptance plan

The new HanlinAppleWeatherInputAdmissionTests suite contains 16 methods and
43 expanded cases. It exercises inclusive known-count boundaries, invalid
policies/counts, exact-boundary JSON, one-byte overflow, UTF-8 versus Character
counts, escaped wire spelling, malformed-input precedence, a larger trusted
ceiling and both old/required-budget function references.

Compatibility assertions cover all twelve operation defaults, rejection of
JSON policy fields, original allowed-null/error semantics, fractional instants,
large caller-controlled date/paging values and unchanged typed validation.
Only real Foundation and original request/helper types are used.

At this source checkpoint, the 16/43 tests are AUTHORED_NOT_RUN. Portable Swift
grammar, native execution and the public-client typecheck are recorded separately
in immutable evidence when actually performed. Independent full source peer
precedes the focused native run. No old forecast or history cohort is selected.

The planned native gate uses the original four production modules and the single
new test suite on macOS, followed by a plain public-import function-reference
typecheck without invoking a provider. No iOS-specific source is changed.
Additional platform compilation is required only for a concrete affected
integration obligation; no duplicate build is implied by this document.

No claim is made for a live signed account, WeatherKit network call, full App,
physical UI, SDK producer, release or whole-project completion.

## Source ownership and provenance

Allocated branch: hanlin/completion-weather-input-a88b616f.
Base: 16adfb69fd2b411d944f14490574f9ec7a6fea6f, tree
7588b498544b31691046bad2a5be780c758267c3.

The original contract SHA256 d75984fa567c5dc16b1b83ea7f0118de300934213efb752f7f9defa534a6aebe
matches the prior released Weather source 9f7c8257990a8a61335de3b3bdb360deca001d36
and its accepted root intake 21eb6bdb0d2b347770aeeb21498ef1ac77984e61.
That is a narrow affirmative handoff, not release of unrelated retained owners.

Fresh discovery and immediate prewrite checks cover actual Git refs, physical
worktrees, both Macs, Heartbeat and APPLE01/master task state. Unknown and
empty-index checkouts remain untouched. The active SoundAnalysis scope was
explicitly skipped before this allocation.

Evidence root:
 /mnt/development/projects/evidence/hanlin-completion-a88b616f

- weather-input-discovery/PROPOSAL-04.json, SHA256
  9ec59e36d6d4513813bb7f353fba65db3851303c6283e750954939318e5004a6.
- weather-input-discovery/PREWRITE-DELTA-05.json, SHA256
  0f5015b5822e7fc681f253e96ec2c16460c462a2024fdfe0291c326e6a5acbb4.
- weather-input/ALLOCATION-01.json, SHA256
  a02cde7ae7843ac03aa86345820783df5114e24278974ecda906a5a3d04fb0b6.
- weather-history/WEATHER-HISTORY-HANDOFF-01.json, SHA256
  bf36681160d604199a021d1d8387ba4ba25d43f18d472bfd015fee57768fb269.

Original Weather history13/50 and earlier forecast evidence remain tied to their
own sources and are not represented as newly executed by this change.
