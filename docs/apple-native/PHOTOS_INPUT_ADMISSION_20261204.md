# PhotoKit input admission — 4 December 2026

## Scope and original implementation

The original `HanlinPhotosOperationRequest` and `HanlinApplePhotosService`
now admit request bytes and creation resources before their existing JSON,
Base64 and coordinated snapshot allocations. This uses the unchanged public
`HanlinAppleMediaInputBudget`, its existing call-local accounting ledger and
`HanlinAppleResourceAccess.snapshot(maximumByteCount:)`. There is no additional
grant, file store, copier, Base64 parser or PhotoKit service.

All 22 operations, strict operation keys, original PhotoKit authorization,
resource-combination/content-type validation, native transaction, mutation
receipt, output and progress paths remain. No Photo Library change occurs in
the admission tests. Read/export output accumulation and library query result
collection are outside this input-only change; this is not a global memory
limit or a claim about PhotoKit's internal allocations.

## Trusted policy and compatible APIs

The existing non-Codable media policy supplies these defaults:

| Input | Default |
| --- | ---: |
| One inline or already-owned `Data` input | 64 MiB |
| All inline / `Data` snapshot bytes | 128 MiB |
| One authorized file snapshot | 2 GiB |
| All acquired snapshot bytes | 4 GiB |
| Number of creation resources | 64 |
| Request metadata / serialized overhead | 1 MiB |

The raw UTF-8 ceiling uses the shared policy's checked Base64 expansion and
padding calculation plus metadata overhead. With external resources, raw
request JSON is limited to metadata overhead alone. Zero, negative or
overflowing trusted policy values fail before parsing. Policy is supplied by
trusted Swift code; request JSON has no budget or authorization field.

The old entrypoint symbols remain and forward to `.standard`:

```swift
HanlinPhotosOperationRequest.decode(_:externalInputCount:)
request.validate(externalInputCount:)
service.execute(_:inputs:progress:)
```

The explicit overloads add a required argument of the existing policy type:

```swift
HanlinPhotosOperationRequest.decode(
    _:externalInputCount:inputBudget:)
request.validate(externalInputCount:inputBudget:)
service.execute(_:inputs:inputBudget:progress:)
// inputBudget: HanlinAppleMediaInputBudget
```

Original Host/Tool consumers can call the existing public
`HanlinAppleMediaInputBudget.standard.validateWireByteCount(_:externalInputs:)`
before constructing their own `Data`. Central consumer integration is owned
by the coordinating agent and is not part of this six-file leaf. The typed
Host uses `externalInputs: !inputs.isEmpty`; the fixed Photos Tool envelope
uses `false` before attachment resolution. Creation requests preserve the
original exclusive choice between JSON inline inputs and external inputs;
external arrays may contain both Data and authorized file URLs. Incoming
raw JSON still obeys its actual UTF-8 byte limit, including any caller-added
escaping or whitespace. There are no
new serialized fields, catalog operations or TypeScript response shapes.

## Admission order and ownership

The string decoder counts UTF-8 before `Data` or `JSONSerialization`. Typed
requests bound string values, array counts and inline encoded lengths before
their original Codable field validation allocates JSON. Exact encoded JSON
overhead is checked separately. Optional slash escaping is disabled only in
this internal validation encoding, so Base64 slashes remain payload bytes;
required quote/control-character escaping still counts toward metadata. Existing Foundation
Base64 decoding remains authoritative; known inline bytes are validated
sequentially through the original media ledger. Opaque native change tokens
count as metadata before their existing Base64 validation and secure native
unarchiver; their format is not interpreted by new code.

`create_asset` still validates original request structure, authorization,
native resource combinations and UTTypes before input preparation. The
original mutation extension calls the new internal
`HanlinApplePhotosInputAdmission.prepareSnapshots` seam. It prepares one input
at a time and passes the smaller of the per-input limit and remaining shared
budget to the existing coordinated snapshot operation before copying. Each
acquired input, including repeated references, consumes its actual byte count.
Inline and file inputs share the total snapshot budget; inline bytes also use
the separate existing inline total. A zero remaining budget fails before the
next file is opened.

Snapshots retain the original safe filename-extension behavior. Successful
snapshots remain owned by the original transaction's `defer`; failed or
cancelled preparation cleans every already-acquired private snapshot and
leaves the caller's original files unchanged. The service's original initial
task-cancellation check remains before Photo Library access. No new native
transaction, callback registry, permission prompt or lease is introduced.

## Verification

The original source checkpoint
`8a2988f6921d661cfc73d51d8a19e5cbd27d1529` completed the new admission suite:
**14 methods / 41 executions PASS**, zero failures or skips, on Mac2 with
Xcode 27.0 (27A266a) and Apple Swift 6.4. The actual phase ran
12:50:49–12:51:39 UTC on 4 December 2026. All 221 original component files
were hash-verified before and after the job. A plain-import client then
typechecked the existing and new public entrypoints against the built module.

Those cases cover raw wire boundaries, malformed oversized JSON, typed
metadata and change-token admission, JSON escaping, Foundation Base64
validity/padding, decoded aggregate limits, source counts and rejected JSON
budget injection. Real ImageIO PNG fixtures exercise inline/data/file and
mixed/repeated external inputs through production preparation, the original
coordinator, exact remaining-byte limits, cleanup after failure/cancellation,
filename and source preservation. The native PhotoKit resource-type
capability call runs without a library mutation or prompt.

An independently reviewed boundary was measured separately. A request
containing the valid Base64 value `////` has 77 canonical JSON bytes, four
encoded payload bytes and 73 metadata bytes. Apple Foundation's default
encoder emits 81 bytes because it optionally escapes those slashes. The
unchanged production implementation rejected the exact valid typed boundary
with `media_request_byte_limit_exceeded`. Test-only source
`2af2585962fd1bfa8241321fe54f7591473bb73a` preserves that actual one-test
failure and complete source, binary and raw-log custody.

Source `d0c88fc7cc2c4f6657e85d294dd92de2771d23f3` changes only the internal
validation encoder to `.withoutEscapingSlashes`. Outbound DTO serialization
is unchanged. The new slash boundary and the original affected newline
escaping test completed **2 methods / 2 executions PASS** at
13:06:25–13:07:07 UTC. The one-byte-smaller trusted policy still rejects the
request through the existing ordered wire-limit check. All 221 source files
again matched their manifest. This is a separate targeted gate, not a
single combined suite run or a replay of the original 41 cases.

Both gates compile the entire original four-module dependency closure:
HanlinPlatformContracts, HanlinScriptContracts, HanlinScriptServices and
HanlinScriptDeviceServices. Existing Photos, Media, ResourceAccess, Vision
and PDF cohorts were not replayed. The original 14/41 closure contains
285 files; the separate RED/PASS boundary closure contains 563 files. Sources,
products, commands, compiler identities, raw logs, manifests and released
own-workspace locks are retained and verified on Mac2 and GCP.

Full App/Host/UI, actual Photo Library creation, permission prompts, physical
device and end-to-end behavior remain **NOT_RUN** for this leaf. The focused
tests do not create a PhotoKit mutation or claim a global memory bound.

## Coordination and evidence

The initial isolated branch is `hanlin/completion-photos-input-a88b616f`, based on
`40fed869239e7ee0f374fc8d6261d1388b4a07b3`. The parent explicitly allocated
exactly the original Photos Contracts/Service/Mutations files plus this
helper, new test suite and document after fresh Asana, Heartbeat, actual
worktree/ref/process and two-Mac checks. Shared Media budget/ledger,
ResourceAccess, central Host/Tool/catalog and all other teams' files are
unchanged. The first 53 inaccessible/removed worktree paths remained
`UNKNOWN`; the fresh 13:01 successor census recorded 44 unknown entries,
no scoped WIP, and only the owned Photos branch among matching new paths.
The qualified successor is isolated on
`hanlin/completion-photos-slash-a88b616f`; the original 8a profile and its
14/41 receipt remain unchanged.

Evidence is under
`/mnt/development/projects/evidence/hanlin-completion-a88b616f/photos-input-admission/`,
with the ownership census under `photos-input-discovery/`. Earlier census
permission/timeout failures are retained alongside the successful read-only
Git object batch census; they are not treated as ownership proof.

Final source identities and exact files are recorded in `SOURCE-VERIFIED-04.json`.
Native receipts are `NATIVE-CUSTODY-VERIFIED-01.json` and
`slash-boundary/NATIVE-CUSTODY-VERIFIED-02.json`. The original failure and
focused correction remain separately addressable; remote archive receipts
live alongside them. Central root source a874b236 received a bounded
independent source review only, recorded in `ROOT-CENTRAL-PEER-02.json`.
