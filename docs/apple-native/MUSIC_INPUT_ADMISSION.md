# MusicKit request input admission

## Scope and provenance

This isolated five-file change continues the original MusicKit implementation
delivered by FINAL03 at `bdacb5dd52ca035681ea89b6ad1ca61e0c500fcd` and explicitly
handed back in Asana `1221153872768064`. The active requirement is APPLE03
`1221037587993893` under Apple master `1221037595047730`. The allocated base is
`1fd808c81a6336348bec796a0d7fc28e1a964607`.

The original request decoder created UTF-8 Data before checking its byte count,
and direct typed validation encoded requests and walked strings/arrays before
checking their work size. This change admits those inputs before the subsequent
allocations and loops. It preserves the original 24 operations, native MusicKit
calls, permission flow, playback serialization, library mutation acknowledgments,
late-cancellation receipts, DTOs, and operation catalog. It does not create a
second music engine or change playback, library, or catalog behavior.

The five owned paths are Music Contracts, Music Service, the new Music Input
Budget, the new Music Input Admission tests, and this document. Global catalog,
Host/Tool, App membership, localization, MusicUnderstanding, SoundAnalysis, and
the foreign Media catalog are outside this change.

## Trusted Swift policy

`HanlinAppleMusicInputBudget` is a public `Sendable` value with immutable fields.
It is deliberately not `Codable`. The policy is chosen by trusted Swift callers;
operation JSON cannot supply or widen it. Every field must be positive. The
limits are independent: the aggregate text allowance may be smaller than the
single-string allowance when the host wants a stricter aggregate.

| Property | Standard value | What is counted |
| --- | ---: | --- |
| `maximumRequestJSONBytes` | 64 MiB | Raw request UTF-8 bytes and exact typed JSONEncoder output bytes, checked independently |
| `maximumStringUTF8Bytes` | 1 MiB | Each caller-supplied free-form string |
| `maximumTotalStringUTF8Bytes` | 8 MiB | Sum of all free-form string occurrences in one request |
| `maximumCollectionElements` | 65,536 | Sum of `kinds.count`, one present `item`, and `items.count` |

The free-form fields are `term`, `identifier`, `name`, `description`,
`authorDisplayName`, `item.identifier`, and every `items[].identifier`. Repeated
identifiers are charged every time. Empty strings consume zero UTF-8 bytes but
still consume their collection slots. Fixed enum values are covered by the
serialized request limit. No output, Music library size, native page size, or
player queue size is inferred from these input allowances. Existing positive
`limit`, nonnegative `offset`, native defaults, and omitted values retain their
original meanings.

`validateWireByteCount(_:)` is public so a known-family Host/Tool caller can use
the exact same policy before making Data. It first validates the policy, then
rejects negative or excess counts. The generic outer Tool/Host envelope is a
separate caller boundary; this leaf does not claim to bound that earlier parse.

## Entry points and order

The existing public function signatures remain forwarding entry points with
the standard policy. New overloads require the explicit `inputBudget` argument:

```swift
HanlinMusicRequest.decode(_:inputBudget:)
HanlinMusicRequest.validate(inputBudget:)
HanlinMusicItemReference.validate(inputBudget:)
HanlinAppleMusicService.execute(_:inputBudget:)
```

Raw decode checks UTF-8 byte count before Data and the original JSON parser. It
checks native `NSArray.count` values and the optional singleton before bridging
the reference array, walking its elements, constructing kind sets, or decoding
the typed request. Wrong shapes, unknown fields, explicit nulls and original
operation-specific errors remain rejected. A dictionary larger than its known
key set fails before constructing another set of its keys. The parser itself
is Apple's original Foundation parser; no parallel JSON parser is added.

Direct typed validation first checks the trusted policy, all collection counts,
then free-form UTF-8 bytes, before JSONEncoder, trimming, Set creation or walking
native references. Subtraction from an admitted remaining allowance avoids
overflow when charging cumulative values. The exact encoded byte count is also
checked before JSONSerialization; control-character and slash escaping therefore
cannot bypass the wire allowance. Nested item validation receives the same
explicit policy instead of silently reverting to the standard policy.

The service keeps its original MainActor API. Cancellation is still checked
first. Input validation follows before any native authorization query, permission
request, library access, subscription call or player access. The original native
body after this admission is byte-identical. This bounds caller input work; it
does not make a Foundation parse or String traversal asynchronously cancellable.

Stable budget failures are `HanlinAppleDeviceServiceError.invalidRequest` with
the following messages:

| Message | Meaning |
| --- | --- |
| `music_invalid_input_budget` | A trusted policy field is not positive |
| `music_request_json_byte_limit` | Negative or excess raw/encoded request bytes |
| `music_string_utf8_byte_limit` | One free-form string exceeds its allowance |
| `music_total_string_utf8_byte_limit` | Cumulative string occurrences exceed their allowance |
| `music_collection_element_limit` | Negative or excess cumulative element charge |

Budget errors may precede an original semantic error for oversized malformed
inputs. Within admitted bounds, the original semantic validation remains in
place. An empty playlist edit array continues to express the original explicit
empty-list intent; omission continues to mean no items edit. Native source
identifiers, library/catalog distinction, duplicate values, and order are never
normalized or deduplicated by admission.

## Verification and limits

The new suite passed **19 methods / 66 actual executions** on macOS 27 with
MusicKit at the frozen source below. It covers tiny exact/excess raw and encoded byte boundaries,
multibyte strings, each input field, aggregate repeats, empty-string collection
charges, raw malformed-element arrays before bridging, invalid policy on every
entry, overflow-safe counters without huge allocations, original optional and
paging semantics, public function references, all 24 service operations rejecting
invalid policy before native access, and cancellation before the new admission.
The one permitted new native query is passive `MusicAuthorization.currentStatus`
through the new required-budget overload; it must leave native state unchanged.
There are no account queries, network searches, authorization prompts, library
changes, playback actions or downloads in this suite.

The initial source-freeze receipt correctly recorded these cases as
`AUTHORED_NOT_RUN`. The subsequent acceptance uses the exact same four Swift
blobs from `6871241dec8d4661a9a7f99ce78f04519d013ca4`; this successor changes
documentation only. Independent full-five-file source review and whole-file
inverse checks were clear before the sole new native execution.

| Gate | Actual result | Receipt |
| --- | --- | --- |
| Portable Swift 6.4.3 grammar | Four Swift files passed; syntax only | `SOURCE-FROZEN-01.json`, SHA `8b3e8f9c86af9a303267401ae44a224eb6fb8157b9d92fe22fe0013d9a819989` |
| Independent source peer | Full five files clear; both whole originals recovered | `personal/MUSIC-687-PEER-01.json`, SHA `8b14de85f1ad49b1c011fc77635e36f9dd5b12aed238f79258c0c0bf17966614` |
| Original four-module macOS native gate | 19 methods / 66 executions, zero failures and zero skips | `job_7af69565e9ae`, finished 2026-12-04 17:51:39 UTC |
| Plain public-import client | Actual Apple Swift typecheck passed without `@testable`; no runtime calls | `PUBLIC-CLIENT-RESULT-01.json`, SHA `50f15253fe232ec8ab6bb060266f5a51a4d93254aaddc1b74db24a6ea79829da` |
| Generic iOS 27 Simulator arm64 | Build-for-testing passed; zero runtime executions and no simulator lease | `job_e22cd39c25f5`, finished 2026-12-04 17:55:47 UTC |

The original four-module closure contained **235 production/resource files and
the one new test file**. All 236 source hashes and the package remained unchanged
through the native and iOS gates. The package keeps the original dependencies,
resources, platform flags and README exclusion; only isolated package/test-target
names differ from the previously verified component template. Source transfer
reused 220 hash-matching files and sent only 16 changed/new blobs. No production
source exclusion or substitute module was introduced.

The native raw log SHA is
`faf117ebaae37b19ecbc451fd8e5961fe47a41916349a12d3b23abd88fa0cde9`.
The iOS raw log SHA is
`6aa53efb9f110fbc7d547d717781602cf4c9c04a298734a75b37df4333d0700d`.
The existing absent-README package warning and original SoundAnalysis weak-capture
warning are retained in the raw native log; neither was hidden or changed in
this scope. The iOS receipt also retains the actual build diagnostics.

The GCP evidence directory is
`/mnt/development/projects/evidence/hanlin-completion-a88b616f/media/music-input-admission`.
Its `NATIVE-CUSTODY-01.json` SHA
`a82279ffc07d8b2193c0d735ca22d0311af8c1be4bfd543d2803172838daa2f3`
records 19 exact native/public artifacts rehashed after transfer.
`IOS-CUSTODY-01.json` SHA
`808977f7d9dc40efec3b037233328141e87c2c9c0290e644b15335379c3afcc5`
records ten exact iOS artifacts. The native and iOS product binaries remain on
the owned Mac profile with their actual hashes; those custody receipts do not
claim that binary bytes were copied to GCP or archived remotely.

Both native phases ended, their actual process IDs were absent, and the owned
workspace/phase locks were reacquired and released. Capacity was measured at
each entry, including real memory/swap/disk conditions and UID process counts.
Counts were diagnostic observations, with no artificial count cap or change to
OS limits. An archive status timeout is preserved separately; it did not become
a hold on an independently fitting native phase. No old cohort was replayed.

Original evidence is reused unchanged: FINAL03 Music macOS five methods / 21
executions passed, and iOS 27 arm64 and x86_64 build-for-testing passed. Its
`MUSIC_NATIVE_HANDOFF.json` SHA-256 is
`a3e82b0b1557f630a7663f2d74a9118252d0336c4043805d6c11f5c8db5b72fc`.
Those earlier receipts do not cover this new input policy. Live account,
library/player mutations, full App/Host acceptance and release remain separate.

The ownership census preserves 41 historical missing Hanlin worktrees as
UNKNOWN and all retained foreign owners. In particular, old MusicUnderstanding,
SoundAnalysis and Media catalog work is not treated as free because no compiler
is observed. The new worktree is sparse to the exact five allocated paths;
creation preserved the shared Git config SHA before and after.
