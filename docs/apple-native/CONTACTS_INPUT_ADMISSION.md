# Contacts input admission

This leaf bounds inputs to the original Contacts contract and service. It retains
all 16 operations, their applicable keys, strict null/foreign-field rejection,
native Contact values, limited authorization, permission ordering and the single
original save transaction. It adds no store, vCard parser, renderer or permission
mechanism.

## Trusted Swift policy

`HanlinAppleContactsInputBudget` is a public `Sendable` Swift value, not `Codable`.
Only the calling host can provide a different policy. Request JSON cannot grant a
larger budget or change authorization. All policy fields must be positive, and
the two binary allowances must have representable Base64 encoded ceilings.

| Standard bound | Value | Scope |
| --- | ---: | --- |
| One semantic string | 1 MiB of UTF-8 | Structured request filters, identifiers and contact fields |
| Cumulative semantic strings | 8 MiB of UTF-8 | Every occurrence, including repeated labels and identifiers |
| Cumulative collection elements | 65,536 | Every supplied array entry, including repeated values and clear fields |
| Image data | 16 MiB decoded | Separate encoded-length and actual decoded-byte checks |
| vCard data | 16 MiB decoded | Separate from structured semantic strings and image data |
| Contacts imported from a vCard | 4,096 | Checked after Apple's parser, before mutable copies and save-request population |
| Actual request JSON | 128 MiB of UTF-8 | Checked before creating `Data` or parsing the caller's JSON |

`maximumImportedContacts` is not a parser-allocation bound. The original
`CNContactVCardSerialization.contacts(with:)` can allocate its native contact
array within the admitted vCard bytes before the resulting count is available.
The check prevents a larger mutable batch and save request. Native parsing is
synchronous; cancellation is observed before and after that call, not claimed to
interrupt the parser internally.

Structured semantic strings include names, filters, identifiers, postal-address
components, date labels, relationship labels/values, social profiles, instant
message addresses, calendar identifiers and clear-field names. The image and
vCard Base64 strings have separate binary allowances. Fields produced by Apple's
vCard parser are governed by the admitted vCard bytes and parsed contact count;
they are not reinterpreted as structured JSON or silently altered.

## Compatible entry points

The exact original public symbols remain available and forward to `.standard`:

```swift
HanlinContactOperationRequest.decode(_:)
HanlinContactOperationRequest.validate()
HanlinContactFields.validate()
HanlinAppleContactsService.execute(_:)
```

Each has an explicit `inputBudget:` overload for a trusted Swift caller. The
existing internal `apply(_:to:)` symbol also forwards to its budget-aware overload,
so existing native callers and tests retain their entry point.

The integration owner's pre-parser seam is:

```swift
try HanlinAppleContactsInputBudget.standard
    .validateWireByteCount(parametersJSON.utf8.count)
```

This helper only checks a known family's actual wire size. It does not select the
operation, grant contact permissions, or bypass the original decoder. Central
Tool/Broker hooks and catalog registration are outside this five-file leaf.

The original typed validation path does not create JSON. That remains true:
typed requests and fields receive semantic, collection and binary admission
directly, before their existing validation and native work. Their wire policy
does not invent an encoded representation merely to measure it. When a caller
does provide JSON, its actual escaping and whitespace count toward the wire
limit; Foundation's default slash escaping is neither subtracted nor ignored.

## Original processing and mutation behavior

The raw decoder admits the actual UTF-8 byte count before its original
`Data`, `JSONSerialization` and `JSONDecoder` calls. The original operation keys,
nested-field checks and null rejection are preserved. The admitted JSON parse
can allocate before typed collection validation; there is no streaming JSON or
zero-allocation claim.

Typed admission walks the original properties sequentially before their existing
array concatenation, `Set` creation, Base64 decoding and native mutation. Repeated
values count separately. Each next byte or element count is compared with the
remaining cumulative allowance before addition. Base64 expansion uses
`ceil(n / 3) * 4` with checked arithmetic, without `n + 2` or an unchecked product.
The encoded ceiling precedes Foundation decoding; the actual decoded count is
checked as well because identical encoded lengths can contain different amounts
of padded data.

Foundation's original strict Base64 validity is retained. Empty image data remains
accepted where the original contract accepted it; the original nonempty vCard
request requirement remains separate. Validation and native execution each retain
their bounded decoding work. No single-decode or binary-cache claim is made.

The existing Contacts actor still checks cancellation and validates the request
before authorization. It retains the original authorization prompt ordering.
The vCard helper runs in the original import path after authorization, uses the
same native parser and preserves its order. After the contact-count check it
creates the same mutable copies. Cancellation is checked during preparation and
again at the original boundary before `CNContactStore.execute`.

There is still one `CNSaveRequest` and one store commit for an import. A successful
commit retains the original committed receipt and any verification warning if
readback fails; a late cancellation does not reinterpret an accepted write as
uncommitted. This leaf does not retry writes or mutate a live store for testing.

The complete native-presentation prefix, exact-contact validation, permission
checks and archive/restore transfer remain unchanged. `HanlinAppleContactsPresentation`
and all NativeApp/UI/transfer files are outside the scope. Existing search limits,
offsets, caller-selected page size, output enumeration, exports and result DTOs
are preserved. These input bounds do not establish a global output, execution
time, contact-store size or process-memory bound.

## Focused native verification

`HanlinAppleContactsInputAdmissionTests` executed **21 methods / 60 cases**, with
**zero failures and zero skipped cases**, on the exact frozen source
`50513eddc3ac4e01c31cdde8aedc514725586870` (tree
`5e63a040d0622f1b3c114534e1a104cb69457cae`). The original four-module closure
compiled with all 226 source/manifest files verified before and after the gate.
Only the new suite ran. The earlier source checkpoint retains its honest
`NOT_RUN` status; this document is a later documentation-only successor.

The cases cover invalid/overflowing policies, exact wire boundaries, malformed
oversized JSON, Hebrew/combining/emoji UTF-8, cumulative and repeated inputs,
nested values, padded binary sizes, actual Foundation validity, opaque binary
allowances, rejected JSON policy grants and preservation of the direct typed API.
They also exercise raw slash escaping as actual caller bytes and retain exact
legacy function references.

Native fixtures use real `CNMutableContact`, an ImageIO-produced PNG, and the
original vCard serializer/parser. They check rejection before mutating a contact,
exact image data, imported order/fields, exact vCard bytes, the post-parse batch
limit and cancellation before both the new policy and native entry. A separate
plain-import client passed Swift 6 typechecking against the actual compiled
module, checking the public budget and decode/validate/execute overloads without
`@testable`.

| Native evidence | Exact value |
| --- | --- |
| Host | Mac2, arm64 macOS 27 |
| Xcode | 27.0, build 27A266a |
| Swift | Apple Swift 6.4, swiftlang-6.4.0.34.1, clang-2100.3.34.1 |
| Execution | 2026-12-04 14:42:43.296–14:43:28.697 UTC |
| Original driver | `xcrun swift test --jobs 2 --filter HanlinAppleContactsInputAdmissionTests` with isolated managed paths |
| Job | `job_22a34ab22681` |
| Source manifest SHA-256 | `afdb01c69c29f31012a6a1204e4148c847dbd7e6294ee0b724f570a37d2b27da` |
| Raw native log SHA-256 | `c80e968482f0fb20541c4981cf0592785338ad92d82b76df98a2e6ad173e4196` |
| Native acceptance SHA-256 | `ab1b9493dd96339a8286b64a61f69279db71f8e52d849ba11f02da2b4b49476a` |
| Public client source SHA-256 | `af72960d6df04056a16fbd15cf9ce0fec515f71b003a80123b4c7c94e4184b16` |
| Phase release SHA-256 | `7631ac7c0dda8264ba33c30e9fbf61b6f608dcec0ea1d02c3502296687554b46` |

The complete original dependency compile retained an existing warning in the
separately owned SoundAnalysis service; this leaf did not edit that source.
Contacts also emitted sandbox messages for its preference-file access. The raw
messages are preserved. They did not cause a test failure, and no permission
request or live store write was performed to suppress them.

No live ContactStore CRUD, Contacts permission prompt, original Contacts cohort,
Contacts presentation/transfer cohort, Calendar/Notification suite, simulator,
full App/Host/UI or physical-device acceptance is included in this focused gate.
Those prior source-specific receipts remain separate and are not replayed or
relabelled as acceptance of this leaf.

## Ownership and evidence

The isolated branch is `hanlin/completion-contacts-input-a88b616f`, based on
`e433e167134f8cf39169964513f8c455c8259f8e`. Its only existing source preimages are
`HanlinAppleContactContracts.swift` blob `42faed7f968e10cdd45bfdebfecd40191b8bfca7`
and `HanlinAppleContactsService.swift` blob `ae73c00cbb7e2ae00547d2e147f80495cbb3e92a`.
The other three paths are the new budget, new focused test suite and this document.

Discovery evidence is under
`/mnt/development/projects/evidence/hanlin-completion-a88b616f/personal-admission-next-gap`.
`CONTACTS-OWNERSHIP-02.json` covers the actual worktrees, refs, Heartbeat and both
Macs. `CONTACTS-SOURCE-OWNER-PROOF-03.json` preserves all contract/service variants,
42 callsites, the actual expanded native-profile check and the original FINAL03
stopped handoff. The old child Heartbeat was not treated as proof of inactivity.
`CONTACTS-DELTA-06.json` records the immediate allocation refresh: 284 registered
and 487 physical worktrees, 1,354 refs / 1,152 heads, no scoped WIP/new-path claim,
and 44 unknown entries retained. Unrelated GSD builds/tests on both Macs remain
owned by their original operators.

The implementation evidence directory is
`/mnt/development/projects/evidence/hanlin-completion-a88b616f/contacts-input`.
`ALLOCATION-AND-PREIMAGES-01.json` records the isolated checkout, the exact original
blobs and the additional scoped status check. Immediately before writing,
`CONTACTS-PREWRITE-DELTA-07.json` refreshed 559 known worktrees and 1,362 refs at
14:40:03 UTC, with no scoped WIP/process/new-path history and 44 unavailable roots
still recorded as unknown. Both Macs were inspected. The source freeze is
`SOURCE-FROZEN-02.json`, SHA-256
`76145a61108731ceb2bd499c2be5278fd34cd8bd94b8bbc46bd6105caf237a83`.

The native workspace is
`/Users/m1/builds/hanlin-completion-contacts-input-50513edd-a88b616f`.
The raw log, full command/result, source manifest, public client, product custody,
acceptance and release receipts are under the matching Mac2 evidence directory
`/Users/m1/evidence/hanlin-completion-a88b616f/contacts-input` and the GCP directory
above. The managed derived key is `08046332cfb62dfd19cb3d43`; the original shared
package depot was used under its shared manager semantics. No foreign workspace,
cache, simulator, process or permission setting was changed.

The closed source/product archive contains 291 files, 21,588,764 compressed bytes,
with SHA-256 `eb2ea72415d69c697bd60d0677854077c102524e00134945a42127ea33811a90`.
Its custody manifest SHA-256 is
`70c50ea6e6d26cc9bdcdf7e657c243d9cf6f707cdc53e2a64e35b6522271f2e4`.
Every archive member was independently rehashed after transfer to GCP;
`NATIVE-CUSTODY-VERIFIED-01.json` has SHA-256
`b2a6ea7d08e6991d20b86453f6e1411ebe81e4a1e9f8da666e924c08704b2b1c`.
The first original encrypted-archive attempt failed with the provider's
`RATE_LIMIT_EXCEEDED` response. `REMOTE-ARCHIVE-01.json`, SHA-256
`238b52d87078fa9110d47f56b6e304b6cfe517d4f0048d3b2ee3b436e0c5c30d`,
preserves that failure. Both the Mac2 archive and the verified GCP copy remain
intact; no credential, quota, archive configuration or cleanup change was made.
Encrypted remote offload is still pending and is not presented as successful.
Root retains central bindings, public branch publication and original
release-owner coordination. Full App/Host/UI, iOS simulator, physical-device,
live ContactStore and release acceptance remain outside this targeted result.
