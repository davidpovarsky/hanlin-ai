# Shared Cloud Host wire admission

## Original boundary and defect

The original HanlinAppleCloudRequest decoder already limits raw request JSON to
1,048,576 UTF-8 bytes before constructing Data. The shared
HanlinAppleCloudHostRequest decoder previously constructed Data and parsed
canonical JSON before reaching that check.

For the five core actions, the existing limit therefore applied only after the
Host normalized and re-encoded parameters with the selected operation. The six
advanced actions used their original dedicated decoders without passing through
the core request decoder. Oversized malformed input and large amounts of raw
whitespace or JSON escaping could consequently allocate before the original
Cloud request ceiling applied.

## One existing ceiling

HanlinAppleCloudRequest now exposes the unchanged value as
maximumRequestJSONBytes and a public static validateWireByteCount(_:) method.
The original decode(_:) signature uses the same helper and retains the original
cloud_request_size error. Negative supplied counts are rejected; the exact
upper boundary is admitted.

The shared Host decoder keeps its original invalid-family-prefix error first,
then invokes that count check before Data or canonical JSON parsing. All eleven
actions use this same admission boundary:

- collections, status, fetch, query, modify;
- changes, export_asset, prepare_share;
- ensure_zone, ensure_subscription, remove_subscription.

The core decoder still checks the final canonical request after the Host injects
its operation. Admission of the original parameters does not waive the original
core request ceiling or any strict request validation.

This change adds no configurable policy, parser, storage, container, runtime,
operation, resource grant or model-controlled budget. It uses the original
canonical codec and native request DTOs.

## Preserved behavior

All existing operation selection, mismatch and unknown-operation errors,
defaults, strict key validation, typed values, canonical Int64 strings, date
precision and account/schema authorization remain in their original code.
Authorized asset handles retain their original deterministic ordering and
binding. Native Cloud service, asset/share/control/change/subscription code,
R1 bounded snapshots, output schemas and transport formatter are unchanged.

Typed Swift requests are not assigned a synthetic JSON wire size. This leaf
does not add semantic budgets to already constructed native values. It makes no
claim about the size of native CloudKit results or the memory used by Apple
while processing an admitted request.

## Integration boundary

The public count validator is available to the original Host/Tool owner for
known Cloud transport envelopes before their own Data allocation. This leaf
changes only the shared Cloud request and shared Host request decoder. It does
not change the generic apple.invoke envelope, central Broker/Tool, global
catalog, UI, FileService or any ScreenCapture implementation.

## Focused validation

The initial source freeze authors only
HanlinAppleCloudHostInputAdmissionTests: seven methods / 33 planned executions.
It exercises the actual original shared/native decoders, with no substitute
Cloud implementation:

- Inclusive, negative and Int.max count admission using the unchanged ceiling.
- Oversized malformed input rejected before parsing for all eleven actions.
- Exactly 1 MiB of valid raw parameters admitted through every original action.
- UTF-8 fixture content and original scope/default projection retained.
- JSON escapes counted before canonical normalization.
- Original core raw limit and prefix/mismatch/unknown-operation errors retained.

The selected suite constructs no CKContainer, accesses no account or network,
does not ask for permissions, and performs no record/asset/share mutation.

At source freeze, native execution and public-import compilation are NOT_RUN.
Portable Swift grammar checks are recorded separately; they are not an
Apple-framework compilation claim. Independent source review precedes the
focused original four-module component gate. Actual process capacity and
cache/workspace ownership must be observed before native dispatch.

Previously accepted Cloud service, precision/schema/transport, R1 snapshot and
Screen suites are not replayed for this narrow boundary change. Their original
source-qualified evidence remains separately attributed. Full App, live
CloudKit account/container, sharing and physical-device acceptance remain
separate open gates.

## Executed acceptance on the frozen source

The implementation source is `f3086a49c876769370d4ea506b52c5959f0019c2`,
tree `43ce721052ab030d4b5bac8c4db388852c2576f1`. The final documentation
commit does not change the two production files or the new test file.

Independent review read all four files and the actual current Broker/Tool
callers. Two independent full-file inverses recovered the original production
files. The review is recorded in
`personal/CLOUD-HOST-F308-PEER-01.json`,
SHA-256 `e72a4981d9e7dc2a546f97edc5f84c5031c12671b50c64e51d89e57a8c5c28ef`.

On 2026-12-04, the focused original four-module macOS gate executed from
17:44:32.172 to 17:45:28.654 UTC on Mac1. Xcode 27.0 build 27A266a and
Apple Swift 6.4 compiled the actual 237-file closure. Only the new suite ran:
**seven methods, 33 executions, all passing**. The same gate typechecked a
separate client with ordinary `import HanlinScriptDeviceServices`, exercising
the public count constant/helper and both public decoders; it passed.

The profile is `completion-cloud-host-input-native`, workspace
`/Users/m1/builds/hanlin-completion-cloud-host-input-f3086a49-a88b616f`,
derived cache `7a972b87f907296a4640b90d`. The original accepted 747-byte
four-module Package.swift was reused without substitutions. Of the 237 stage
files, 227 were reused read-only from an existing closed profile after exact
hash verification; ten were transferred from the frozen Git source.
The complete manifest SHA-256 is
`82389873b98f090ba16217a3b2b2d16f04d35adac615ec4694123fd39f164830`.
All source hashes remained unchanged after execution. The native processes
ended, and the workspace/phase locks were independently probed free at
17:46:38 UTC. No simulator was used.

The first attempt, `job_ac9c0c113cf9`, stopped before any Swift process or test:
the original archive-status helper exceeded a 15-second pre-entry timeout.
That failure and its raw receipt remain preserved. A distinct qualified runner
extended only that timeout to 45 seconds and changed output receipt names;
source, selectors and assertions were identical. Its actual native job is
`job_650c19d27c3a`. Both entries checked actual process slots, memory pressure,
storage and owned locks; unrelated GSD and Lorvex work was preserved.
The original retained SoundAnalysis line-319 compiler warning was recorded
without modifying that separately owned implementation.

### Evidence and custody

Evidence is rooted at
`/mnt/development/projects/evidence/hanlin-completion-a88b616f/cloud-screen-next-gap`.

| Evidence | SHA-256 |
| --- | --- |
| NATIVE-ACCEPTANCE-21.json | `0ce388a2ce68fcbc56f40d1e26d56150594b9b73a5176b537a7ee68effb8410d` |
| native-raw-02/native-cloud-host-input-f3086a49-02-result.json | `42efcdfbc4b70e1029d18e9ea3ae39932a64ad7e44e84c9ffc7cfbaf8deb9cab` |
| native-raw-02/native-cloud-host-input-f3086a49-02.log | `9576ec8f97a3cf44753bf5e1f00d43c475f4484ff0f88513f662f9fff9015851` |
| native-raw-02/PRODUCT_MANIFEST.json | `2cd3b5887e4b0005ee93f23ef7aa5068e6ca234dc8f237c02e0279370588c1bb` |
| GCP-ARCHIVE-CUSTODY-23.json | `5b59e3f98ecbf6d4354cfcec96e082aa2f64eaa7fa0df8e23bb104d66f4434dd` |
| cloud-host-input-f3086a49-native02.tar.gz | `3753d97a45b32aeed210a3d7844fc6bf33503dd5ae86a670ebf8c7dc15f0a0a2` |

The 22,919,136-byte archive retains 307 verified payload files, including all
237 original stage files, 53 native product files, metadata, raw logs and the
earlier pre-entry failure. After transfer and safe extraction on GCP, all 307
payload hashes matched. The Mac and GCP originals remain retained.

The encrypted archive upload attempted at 17:49:19 UTC failed with Google Drive
HTTP 403 / per-minute shared-client quota. `REMOTE-ARCHIVE-01.json` and its raw
log preserve the actual failure. **Remote encrypted offload is not verified.**
No credentials, client identity, quota, remote configuration or foreign data
were changed. This custody limitation does not change the executed local
native result, and no retained evidence is deleted.

The original Tool still canonical-encodes already parsed values before calling
this shared decoder. No new pre-encoding bound for that outer Tool path is
claimed. Full App/Broker integration, live iCloud accounts, sharing UI and
physical-device behavior were not executed by this gate.
