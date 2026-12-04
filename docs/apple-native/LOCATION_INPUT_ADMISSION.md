# Original Location input admission

## Scope and source ownership

This change extends the existing `HanlinLocationOperationRequest` and
`HanlinAppleLocationService`. It introduces no location manager, authorization
authority, provider, cache, background monitor, or operation. The seven original
operation IDs and response DTOs remain unchanged.

The exact allocation is five files: the existing Location contracts and service,
a new trusted input budget, a new focused test suite, and this document. The
original Host/Tool/global catalog, ScriptingPlatform callers, Map implementation,
and Calendar/Contacts/Notifications families remain outside this source leaf.

## Defect

The original string decoder constructed `Data(json.utf8)` before any wire-size
admission. Typed request validation then encoded the complete request to JSON to
check its keys. An arbitrarily large address, locale identifier or temporary
accuracy purpose key could therefore be copied and parsed before rejection.
The direct temporary-full-accuracy entry point also lacked the original typed
request validation before looking up its configured purpose key.

## Trusted native policy

`HanlinAppleLocationInputBudget` is a Swift-only, non-Codable value. Its defaults
are finite storage/work admission limits, not native location-quality limits.

| Property | Standard value | Boundary |
| --- | ---: | --- |
| maximumStringUTF8Bytes | 1,048,576 | Each address, locale identifier or purpose key |
| maximumTotalStringUTF8Bytes | 2,097,152 | Sum of all populated semantic strings, including repeats |
| maximumRequestJSONBytes | 16,777,216 | Actual encoded UTF-8 bytes before Data/JSON |

All policy limits must be positive. `validateWireByteCount(_:)` rejects negative
counts and admits the exact upper boundary. The semantic ledger subtracts from
the remaining positive allowance before adding, including when a trusted caller
supplies `Int.max`. No duplicate-value deduplication or string normalization
changes the caller's inputs.

These are separate wire and semantic limits. JSON escapes count at their actual
wire length. A typed request does not acquire a synthetic JSON wire size; it is
validated directly. Wire JSON cannot contain an inputBudget or override policy
fields. Existing strict top-level and nested-coordinate raw-object validation
still runs after bounded decoding.

## Original public API compatibility

The original entry points remain available:

- `HanlinLocationOperationRequest.decode(_:)`
- `HanlinLocationOperationRequest.validate()`
- `HanlinAppleLocationService.execute(_:)`
- `requestFullAccuracy(purposeKey:)`
- `currentLocation(forceRequest:maximumAgeSeconds:maximumHorizontalAccuracyMeters:configuration:)`
- `geocodeAddress(_:localeIdentifier:)`
- `reverseGeocode(latitude:longitude:localeIdentifier:)`

Each delegates to the same entry point with a trailing
`inputBudget: HanlinAppleLocationInputBudget` parameter and `.standard` policy.
The direct API defaults are retained, including `currentLocation`'s nil maximum
age. The operation dispatcher retains its original 30-second default for
`current_location`. Caller finite nonnegative age and horizontal-accuracy values
are not capped by the byte policy.

All budget-aware service entry points check task cancellation before admission.
The dispatcher passes the same trusted policy through the direct method it
calls; it does not silently replace a caller's policy with a second standard
validation. Temporary full-accuracy input now uses the original typed request
validation before its Bundle lookup or permission request.

Typed validation checks non-nil field presence directly. A populated false or
zero remains present and must belong to the selected original operation.
Allowed nil fields remain absent in typed values. Raw JSON key validation still
observes explicit null and unknown keys, preserving the original wire behavior.
Coordinate validation, finite numeric rules, required fields, whitespace rules
and enum decoding remain in the original validator.

## Native implementation preservation

Only admission wrappers, trusted-policy forwarding and the direct
temporary-full-accuracy validation are added around the original service.
The following original bodies remain unchanged:

- Manager construction and ownership, passive authorization mapping.
- CLServiceSession creation, diagnostics, invalidation and cancellation handlers.
- Current-location cache authorization, freshness/quality thresholds and native updates.
- MKGeocodingRequest/MKReverseGeocodingRequest construction, cancellation and results.
- Location/placemark projection, distance and accuracy configuration.

The source receipt contains a bounded whole-file inverse comparison for the
service and contracts. No authorization or native-execution success is inferred
from input validation.

## Original Host integration seam

A later root-owned integration can call
`HanlinAppleLocationInputBudget.standard.validateWireByteCount(_:)` before
allocating Data for a known Location transport envelope. This source leaf does
not modify any Host decoder, global registry, tool exposure, original grant or
ScriptingPlatform file. Native service requests still reach the existing single
implementation.

## Validation ledger

The production and test source frozen at
`1c45b63daedd24e39be465d6accd194686f21753` is unchanged throughout the
following gates. The final handoff changes only this document.

| Gate | Exact outcome |
| --- | --- |
| Portable Swift 6.4.3 grammar | Four changed Swift files PASS; grammar only |
| Independent source peer | CLEAR; full two-file inverse recovers both original production files |
| Original four-module macOS native suite | 18 methods / 59 executions PASS on Mac2, 2026-12-04 17:19:04–17:19:49 UTC |
| Plain public-import client | PASS on Mac2; existing request function references and explicit budget overloads typecheck |
| First generic iOS build-for-testing | Mac2 exit 65, zero runtime executions; clang could not spawn a linker while compiling the package manifest |
| Qualified retry, unchanged source | Mac1 generic iOS 27 Simulator arm64 build-for-testing PASS, jobs 1, 17:29:33–17:31:29 UTC; zero runtime executions |

Both native and iOS gates use the complete original four-module component
closure: 237 manifest entries, comprising 235 original production/resource
files, this one new suite and the unchanged original 747-byte component
Package.swift. Every manifest hash matched before and after the gates.

The macOS gate selects only `HanlinAppleLocationInputAdmissionTests`. It runs
real Foundation encoding/decoding and the original public request validator
without constructing CLLocationManager or invoking authorization, geocoding,
location or network services. The iOS build compiles the original service and
the uninvoked legacy/default/budget-aware public call shapes in the test source.
The plain-import client contains no @testable import and is not executed.

The first iOS failure is retained as its own real failure, not relabeled as a
pass. Read-only diagnosis measured Mac2 UID 501 at 2,659 processes against its
existing 2,666 per-user limit. The retry used the other already connected Mac
and its existing limits, a new owned profile, the identical source packet and
one compiler job. No OS limit, foreign process, simulator, source file or
assertion was changed to make the retry pass.

The original four-method Location suite was not selected again. No prior
native result is relabeled as a run of this source. Full App, shared consumers,
real permission UI, real geocoding, physical location hardware and device
acceptance remain NOT_RUN for this change. The iOS product is a Simulator
arm64 compile product, not a device or physical-location runtime result.

### Exact evidence

All paths below are beneath
`/mnt/development/projects/evidence/hanlin-completion-a88b616f/location-input/`.

| Evidence | SHA-256 |
| --- | --- |
| SOURCE-FROZEN-04.json | 70daa0caabdf10dfc12ff64a5c04883f31e8bcf8dfea334ebc980e3613bbf222 |
| SOURCE_MANIFEST-1C45.json | c6bd86cc9c6b4a7a298da235c1d8cf77df817897019d40d0ef9ade93be283b4c |
| VISION-PEER-1C45-01.json | 7ba9e8af1a311549c95ccfc290110732f9e7edb100f70bea8a60a61b978a8de9 |
| mac2-raw-custody-01/native/NATIVE-RESULT-01.json | 15830f50b7dd64f7e753deb35f0668fda9f274d8cd9f8281e004d4021b06a748 |
| mac2-raw-custody-01/native/native-location-input-1c45-01.log | ffd797c757572c07353aa4810467af82067f4822371a7394ff9eb95427a80a56 |
| mac2-raw-custody-01/native/PUBLIC-CLIENT-RESULT-01.json | 402811b0335396d0367886453ca9fb505824b9f947f81dbb086e1186867dcee0 |
| mac2-raw-custody-01/ios-failed/BFT-RESULT-01.json | 1ec1a7e80dc5d321b75b42cfd21fcceb48601df6460eef9243ea37fd508e4f01 |
| mac1-ios-raw-custody-02/BFT-RESULT-01.json | b0965db8eb1a568577f36aa7ec9c06dff22359978c53a7effd950c71e9c02517 |
| mac1-ios-raw-custody-02/location-input-ios-1c45-mac1-r2.log | c66802b7f4146abfd8e4c058c1a3acdf50b78e4eb035b08da98a1ea7b9695aee |
| mac1-ios-raw-custody-02/PHASE-RELEASE-CUSTODY-01.json | 7d07403fee23b77d6ce71b214d97a6e3fef2762e3cfe0eefb4c7f39ab1ccbe90 |

Raw GCP custody retains 20 Mac2 files / 322,836 bytes and 10 Mac1 files /
652,673 bytes, including exact commands, source manifests, measurements,
initial failure, successful retry, logs and closure receipts. The complete
original result bundles and products remain under their recorded owned Mac
paths. They are not represented as copied full build caches or deleted data.

The successful iOS test binary has 44,910,088 bytes, architecture arm64 and
SHA-256 `e250a1a324c8fe926a890fc767e832eb04e506b370a753e4ccc1a13a2822cdfb`.
The source/result receipts record the exact original product and xcresult paths.
Archive/offload receipts, when available, are separate custody evidence and do
not change the acceptance scope above.

The focused cases cover inclusive wire boundaries, malformed oversized input
precedence, UTF-8 and escaped-byte accounting, every semantic field, aggregate
repeats, direct typed validation independent of wire encoding, all original
operation forms, populated false/zero fields, raw null/nested unknown fields,
rejected model-supplied policy, finite numeric extremes, nonfinite rejection,
overflow-safe trusted limits, exact standard admission and legacy API references.
