# Weather Host and Tool raw input admission

## Original boundary and scope

The original Weather native decoder now shares HanlinAppleWeatherInputBudget.
Its exact single-argument decode API remains available, and a required explicit
Swift-budget overload admits UTF-8 wire bytes before constructing Data.

The original typed Host knows the registered weather operation before parsing
parametersJSON; the fixed built-in weather Tool knows its family before parsing
argumentsJSON. Both formerly constructed generic Data and canonical JSON before
the Weather decoder could reject excessive raw bytes. Oversized whitespace or
malformed JSON therefore reached that earlier allocation and parser.

This leaf changes only the original central Broker and Tool with two small
guards, adds HanlinAppleWeatherInputAdmissionHostTests.swift to the original App
tests, and adds this document. It reuses the separately owned original native
policy from Weather source 778d93da428504b6d72c7759c24c805b45680e7e. No second
parser, policy, service, WeatherKit provider, forecast engine or quota is added.

## Change and original behavior

The direct Host applies its existing weather capability check and
HanlinAppleWeatherInputBudget.standard.validateWireByteCount to the original
parametersJSON.utf8.count before generic Data allocation. Existing schema
revision, operation allowlist/global membership, Task cancellation and typed
resource checks remain earlier. The complete later Weather operation agreement,
canonical parameter encoding, original decoder and weatherService execution are
unchanged. The original HanlinAppleJSONValueTransport result encoding continues
to preserve native historical/baseline/metadata Date precision.

The original HanlinHostCallContext initializer preserves declared capabilities
and adds "all" for the personal-host policy. The family check therefore does not
deny a normally constructed context solely because its declared metadata names
another family. The new fixture verifies that unchanged policy and the actual
typed byte-budget rejection. Existing operation allowlists remain independently
enforced. No context initializer, authority policy or shared error formatter is
modified by this leaf.

The fixed .weather Tool admits its complete raw argument envelope with the same
standard policy before generic Data and JSON parsing. Descriptor matching,
Composer fields, allowed envelope keys, native dispatch, result formatting and
error conversion remain unchanged. The later direct Host guard is retained.

The shared standard is 1,048,576 UTF-8 bytes, inclusive. The original native Swift
API permits an explicitly supplied different positive budget. No caller JSON key
can select a budget or enlarge capability authority. There is no new forecast
count, date horizon, coordinate, region, native result or paging limit. Admitted
JSON still goes through the original shape and Weather semantic validation.

The native policy throws the original HanlinAppleDeviceServiceError.invalidRequest
with weather_request_json_byte_limit for excessive wire input. That error is
Equatable and its associated code is available to Swift callers. The current
generic RuntimeToolSupport formatter uses Error.localizedDescription; this leaf
does not claim the associated code appears in localized Tool text or change
shared failure classification. Tool fixtures compare the actual original error
formatter, while direct Host fixtures verify the precise typed error.

The generic invokeApple(operation: apple.invoke, payloadJSON:) path parses its
outer envelope before discovering a family. That separate original boundary
remains unchanged. This leaf guards the direct known-family Host and fixed Tool;
it does not claim every runtime or outer-envelope allocation is covered.

## New original App tests

The new serialized MainActor suite contains 14 methods / 31 expanded cases:

| Obligation | Cases |
| --- | ---: |
| Every original Weather operation rejects oversized raw input before parsing | 12 |
| UTF-8 transport charges accented/Hebrew/astral bytes | 3 |
| Inclusive Host boundary retains original object and operation agreement errors | 2 |
| Admitted Host keeps exact original closed-key validation | 1 |
| Existing operation scope, schema and cancellation precedence; preserved personal Host capability policy | 4 |
| Original primary/comparison typed-resource rejection | 2 |
| Tool oversized malformed/whitespace input before attachment lookup | 3 |
| Tool UTF-8 byte admission | 2 |
| Exact/admitted Tool envelope retains original shape and native error conversion | 2 |

All requests terminate on existing invalid input, authority or cancellation paths
before any WeatherKit query, attribution fetch, location/permission operation,
network call or native service execution. The real Host and Tool are called; an
attachment callback only counts whether it was invoked. Fixtures are bounded
near the standard wire ceiling and cancellation tasks are joined.

All 31 App cases are AUTHORED_NOT_RUN at source freeze. Actual Swift 6.4.3
frontend grammar passed for all three affected Swift files at 23:44:50 UTC on
4 December 2026, exit 0 with empty diagnostics. Receipt
SOURCE-AND-GRAMMAR-02.json has SHA
2aa17a747c9c498d51f54af281bea950e2fcca64fa76c71a4a6736ac35ea4e81.
Portable grammar is a syntax check only. Actual App graph membership, Apple typecheck and
original App acceptance remain with the original integration owner. No existing
forecast/history13-method/50-case suite, other Host suite, SDK or native cohort
is replayed by this leaf.

## Ownership and evidence

The isolated branch hanlin/completion-weather-host-input-a88b616f starts at
b53827e3273769d2fa2c2f1444bad02159755594, whose complete tree equals public16adfb69.
The native four-file policy, Screen card helper and MiniApps CLI work are separate
owners and paths. Original PRO03 retains the six global files, App/SDK graph,
producer, signing and release. Existing native queues and all UNKNOWN scopes
remain protected.

Allocation 26447e8a19eadd79e6de72937b7534016f6e86d8c319014bdcc21d839c07e8d2
follows fresh Asana/Heartbeat, all current Git refs, 1,519 observed GCP roots,
127 directly verified physical/HEAD entries and both actual Macs. Later actual
Mac checks verified 53 and 37 entries against their own HEAD, with unchanged
non-Git native profiles retained as UNKNOWN. Empty-index all-deleted component
checkouts, aliases and permission failures were observed without modification.
The new FINAL01 editor fixture head has no scoped source delta; it is not a
competing Weather writer. No missing process or old report was used as release.

Whole-file inverse proofs recover both original production files byte-for-byte;
all source outside the exact four paths and shared Git configuration remain
unchanged. Source hashes, grammar, independent review and final handoff are
retained under evidence/hanlin-completion-a88b616f/weather-host-input.

## Independent fixture correction

Full independent source review of 408e9e272953739535edb47190f85124e89eaae9
identified an impossible test expectation: a normally initialized personal Host
context cannot yield a family-capability denial from declared metadata alone.
The successor changes only that test and this document. The two production files
remain byte-identical to 408e9e. The original peer finding and source-freeze
receipts are preserved. All 14 methods / 31 cases remain AUTHORED_NOT_RUN;
the corrected test receives a separate portable syntax check, recorded in
FIXTURE-CORRECTION-04.json. No App or native test is replayed.
