# Screen Capture result card decoding

## Change

The original Screen Capture card already decodes the native
HanlinScreenCaptureResult and the canonical Host output array. It previously
called the raw-JSON incompleteness classifier after that work, causing the same
two entry points to decode again inside the card path.

The card now passes its existing result and outputs to one private typed
predicate. The raw-JSON classifier retains its original signature, decoder,
date strategy, canonical Host-output decoder and malformed-result true fallback,
then calls the same predicate. There is no new parser, result model, cache,
capture session or output publisher.

This is a bounded source change in the original helper. It removes the repeated
native-result and Host-output decoder calls during construction of one card.
The central Tool still invokes its raw classifier separately, and the separate
committed-file classifier is unchanged. No end-to-end single-decode, latency,
allocation, memory or whole-App performance result is claimed.

## Receipt and presentation behavior retained

The typed predicate contains the exact existing conditions, in the same order:

- Failed native phase, failed recording, failed buffering or any non-nil
  lastError produces an incomplete result. An empty error string remains present.
- A recording receipt or file-backed frame without any Host outputs is incomplete.
  An inline frame alone does not require a registered file.
- Any Host output without its returned file reference, or with registration,
  naming or nested artifact-registration error, makes the result incomplete.

A completed publication with publicationDurable false is not automatically
classified as incomplete; the original predicate never treated that field as an
error. This change does not infer durability, repair receipts or re-register files.

Every card field, warning, child order, recognition serialization and raw-copy
action is unchanged. Preview and Share continue to use only the exact file
references carried by the original Host outputs. A native file marker alone
does not create an action. A later registration/naming failure retains the native
commit acknowledgment and any returned file reference, without another capture
or publication. The original action execution and authority checks remain elsewhere.

Missing, null or empty optional Host output arrays keep their original decoding.
Malformed native or Host output JSON still makes the raw classifier return true,
while card construction throws its original decoding error. The separate native
commit-marker decoder remains independent of malformed Host output metadata.

The entire description, Composer/apply behavior, request decoder, interactive
continuation and committed-file helper remain byte-identical. The shared Composer
default-display issue has been handed to its original owner and is not changed here.

## New source-level regression suite

HanlinAppleScreenCaptureResultDecodingTests contains 11 methods and 39 expanded
cases. All are AUTHORED_NOT_RUN until the original App acceptance graph executes
them. They use the original native DTOs, canonical Host-output codec, returned-file
value types and original NativeUI presentation API.

| New method | Expanded cases | Behavior |
| --- | ---: | --- |
| nativePhaseClassificationMatchesTheCard | 9 | All current phases, including cancelled and cancelling selection, preserve card/raw classification. |
| outputFailuresAndEvenEmptyNativeErrorsRemainIncomplete | 6 | Recording/buffering errors, non-nil empty errors, warnings and active states retain distinct outcomes. |
| nativeReceiptMarkersNeverInventRegisteredFileActions | 4 | Recording/file-frame/inline-frame/no-marker results preserve commit markers and action absence. |
| optionalHostOutputFieldKeepsTheOriginalEmptyDecode | 3 | Omitted, null and empty output arrays remain equivalent for an ordinary status result. |
| hostReceiptFailuresKeepAcknowledgmentsAndOnlyReturnedFileActions | 5 | Missing reference, registration, naming, nested artifact error and non-durable acknowledgment preserve receipts/actions. |
| oneFailedOutputDoesNotDiscardOtherOrderedReceipts | 3 | A failed output at any of three positions keeps all ordered returned references and issue text. |
| frameFieldsWarningsAndOriginalRawCopyArePreserved | 1 | Native fields, session, dimensions, fingerprint, warnings, expansion and original JSON copy remain intact. |
| recognitionKeepsItsOriginalSerializedChildAfterOutputCards | 1 | Recognition remains an original serialized text child after output cards. |
| malformedNativeResultsKeepTheRawFallbackAndThrowFromCards | 3 | Malformed and missing native DTO fields preserve failure behavior. |
| malformedHostOutputsDoNotEraseTheSeparateNativeCommitMarker | 3 | Invalid output array/item shapes fail presentation without erasing a separately decoded native marker. |
| boundedEmbeddedReceiptsKeepCanonicalValuesAndEveryReturnedAction | 1 | Eight bounded value receipts preserve canonical payloads, output count and all sixteen returned actions. |

These are synthetic, explicitly bounded value fixtures. The file URLs and file
references are not grants or existing files; image/base64 fields are not decoded
as images. No capture, OCR, recording, registration, storage, file opening, sharing
or other native action is invoked. The bounded payload case is a functional fixture,
not a benchmark. Random presentation IDs are deliberately excluded from equality
assertions; observable values and actions are checked directly.

No old Screen native, recording, input-admission, continuation or Host test is
edited or replayed. No full App, simulator, device, producer or release gate runs
in this source task.

## Scope and provenance

Base: b53827e3273769d2fa2c2f1444bad02159755594, tree
7588b498544b31691046bad2a5be780c758267c3.

Isolated branch: hanlin/completion-screen-result-decoding-a88b616f.

Exactly three paths are allocated: the existing AppleNativeTool+ScreenCapture.swift,
this document and the new HanlinAppleScreenCaptureResultDecodingTests.swift.

The original helper is 11,438 bytes, Git blob
bfe13808899aad5c86fdf6b34c607457d54bae5c, SHA256
5f25c3ae72e6007b218b8b4b8457274589dd141912e7571d928a2f75ada83636.
Its affirmative Screen Host release was d6dc06c0/public4e0259f6, followed by the
root-owned canonical Host-output correction a20cfcb7. Current root allocated this
narrow follow-up after reading the complete helper, canonical codec and proposal.

Actual refs, physical worktrees, both Macs, Heartbeat and current Asana checks
were refreshed before writing. Unknown roots and all retained foreign scopes
remain protected. The immediate GCP check observed 1,868 refs and 1,519 roots with
no scoped dirty files or processes; the actual two-Mac checks retained only the
already released variants.

Evidence is under:
 /mnt/development/projects/evidence/hanlin-completion-a88b616f/media

- screen-result-decoding-discovery/PROPOSAL-06.json, SHA256
  af7cebaafb30be7f50a869b786d78e48b2d3aca2a6a83583adceb8c6584c1669.
- screen-result-decoding-discovery/IMMEDIATE-PREWRITE-07.json, SHA256
  ef92e7b8e21be0a2fd71b27958066bdb955923023576ccd3d4be0efe45496f07.
- screen-result-decoding-discovery/IMMEDIATE-HOSTS-08.json, SHA256
  5a33a02784e060e2477bb0a1a66725f0737c39310fee6c6b542b099c4c79418d.
- screen-result-decoding/ALLOCATION-01.json, SHA256
  54e11c94bf83239f732d0052938fcb05f7033a166c88bb65007d920a67c8bfd9.

The frozen source receipt records the complete inverse back to the original helper,
all outside-scope tree identities, actual installed portable Swift grammar output
and the independent source peer separately. Grammar/source review is not App
compilation or execution. Root retains integration and publication.
