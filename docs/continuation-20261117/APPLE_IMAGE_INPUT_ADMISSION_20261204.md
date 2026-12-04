# Original Image input admission

## Scope and authority

This leaf extends the existing `HanlinImageOperationRequest` and
`HanlinAppleImageService` on frozen source
`c6565a9034f74c53dd7715fd572a1c670af76589`.
The original Core Image, ImageIO, Core Graphics and Core Text renderer, image
DTOs, metadata policy, caller-selected pixel limit and output encoder remain
in place. There is no new decoder, image engine, grant store, file service or
resource coordinator.

The owner-requested Apple Files/Image work includes resilience to large files
and documented input limits (Asana `1221037366220835`). A fresh 09:56 UTC
ownership census and the immediate prewrite 10:01 UTC census covered the
registered and actual GCP worktrees, branch source, Heartbeat and processes.
Personal and Media independently denied Image scope overlap. The stopped
FINAL03 originals remain untouched. Inaccessible or removed worktree entries
are recorded UNKNOWN; their absence is not evidence of inactive ownership.

Exactly six paths are allocated: the original Image contracts, service and
Edits files, the new trusted input budget, the new admission tests, and this
document. Shared ResourceAccess, central catalog, Host, UI, original Image
tests and original Resource tests are unchanged.

## Trusted defaults and exact API compatibility

`HanlinAppleImageInputBudget` is a Sendable Swift policy and is deliberately
not Codable. Its default allowances are:

| Allowance | Default |
| --- | ---: |
| One actual primary/composite input read | 67,108,864 bytes (64 MiB) |
| Cumulative actual reads in one Image call | 134,217,728 bytes (128 MiB) |
| JSON/options allowance above aggregate Base64 expansion | 1,048,576 bytes (1 MiB) |
| Derived total UTF-8 request ceiling | 180,005,548 bytes |

The wire ceiling is `ceil(maximumTotalInputByteCount / 3) * 4 +
maximumRequestOverheadByteCount`. Division occurs before rounding, and
multiplication/addition use overflow-reporting arithmetic. Nonpositive or
unrepresentable policies fail explicitly. A trusted Swift caller can select
other positive, representable limits. Request JSON keeps exactly its original
keys and cannot raise or select this policy.

All three existing public signatures remain as exact forwarding entrypoints:

- `HanlinImageOperationRequest.decode(_:externalImageProvided:externalOverlayCount:)`
- `HanlinImageOperationRequest.validate(externalImageProvided:externalOverlayCount:)`
- `HanlinAppleImageService.execute(_:input:overlayInputs:outputURL:)`

Each forwards to an additional overload with a **required** final
`inputBudget: HanlinAppleImageInputBudget` argument, using `.standard`.
The old parameter defaults and function-reference arities remain. No existing
symbol is replaced with a newly defaulted five-argument overload.

For example, a native caller may use:

```swift
let policy = HanlinAppleImageInputBudget(
    maximumInputByteCount: 8 * 1_024 * 1_024,
    maximumTotalInputByteCount: 24 * 1_024 * 1_024
)
let request = try HanlinImageOperationRequest.decode(
    json, externalImageProvided: true, inputBudget: policy
)
let result = try await HanlinAppleImageService().execute(
    request, input: authorizedInput, inputBudget: policy
)
```

`authorizedInput` is still supplied by the original Host lease. This policy
never authorizes a URL or manufactures a caller/session identity.

## Admission and actual read accounting

The original JSON decoder checks the UTF-8 wire count before creating Data or
parsing JSON. A direct typed Swift request checks its existing source strings
and collections before the original Codable validation, then checks the exact
serialized request. The pre-encoding source-value check is a lower bound,
not another JSON encoder or a claim about Foundation's allocation behavior.
The internal validation encoder avoids redundant slash escaping; native DTO
encoding and output artifact bytes are not changed.

Each inline payload is admitted by encoded length before Foundation's existing
`Data(base64Encoded:)` decoder. Its actual decoded byte count then enforces
padding-sensitive per-input and aggregate limits. Existing Foundation validity
semantics remain; there is no new canonical Base64 normalization rule.

The execution worker starts its own call-local ledger. Before each original
snapshot acquisition it computes:

```swift
min(maximumInputByteCount,
    maximumTotalInputByteCount - consumedByteCount)
```

Zero remaining bytes reject before invoking the coordinator or opening the next
resource. The original `HanlinAppleResourceAccess.snapshot` receives this
`maximumByteCount`, so its existing bounded data/file path controls admission
before copying. Once admitted, the actual private snapshot byte count is
charged to the ledger. Snapshot cleanup remains paired with the original native
read and happens on success, native failure and cancellation.

Every composite edit charges a read, including two edits that refer to the same
authorized overlay index. An inline overlay checks the remaining allowance
before allocating its decoded Data. There is no cache or deduplication that
could conceal repeated work. Structural request validation still finishes
before any resource lease is opened. External overlay completeness is checked
without materializing `Set(0..<externalOverlayCount)`.

The original cancellation handler still joins the native worker. Checks remain
before snapshots, native stages and output publication. Admission failure does
not publish a partial output or alter the input. The existing scoped authority
and exclusive output commit remain the original mechanisms.

These are input byte and wire limits. They do not bound decoded pixels, the
Core Image graph, ImageIO metadata allocations, total process memory, output
encoding size or capture. The existing optional `maximumPixelCount` behavior
is unchanged. No image, metadata or result is silently truncated.

## Focused validation

The new original package suite declares **12 methods / 30 executions**:

- Invalid/nonpositive/overflowing trusted policies at the real request decoder.
- Exact wire boundary, oversized malformed JSON and UTF-8 byte counting.
- Padding-sensitive Base64 byte boundaries, retained Foundation validity and
  forbidden model-supplied policy fields.
- Inline overlay admission before an invalid external URL is opened.
- Real Core Graphics/ImageIO PNG metadata via data and coordinated files,
  including exact input sizes and unchanged source bytes.
- Real native repeated composite rendering through data, file and inline
  overlays, then rejection when the same actual reads exceed the aggregate
  allowance; no output publication on failure.
- Exhausted aggregate rejection before opening a subsequent missing file.
- Exact old decode/validate/execute function-reference signatures, ordinary
  native execution through them, and bounded validation of Int.max external
  resource counts.
- Original cancellation before resource access.

The prior original Resource seven methods / ten cases remain applicable to the
byte-identical coordinator (production SHA256
`ee995fb6264f6a021a51c51ff35c68f71754e72acae334f2ac4c2f34e71941a5`).
Those tests and the existing Image service suite are not replayed by this gate.
The new suite must run against the exact original module closure; no substitute
App/framework types or copied miniature implementation are used.

## Verified native acceptance

The original source checkpoint `859debf9a1b336c8a306a70a98c0a9e9900a1322`
was compiled and tested on Mac2 in `job_58972324f72a`, from
2026-12-04 10:18:17.978 UTC to 10:19:07.460 UTC. The actual result was
**12 methods / 30 executions PASS**, with zero failures or skips and exit 0.
The exact five Swift blobs, assertions and native fixtures remain unchanged
in this documentation successor.

The profile staged all four original production modules and only the new
Image admission test file: 206 exact Git files plus the unchanged original
747-byte Package.swift. All 207 source hashes were checked before and after
execution; no source drift occurred. SwiftPM used two jobs and an isolated
managed cache/workspace. The command selected
`HanlinAppleImageInputAdmissionTests` only; no simulator or old Image/Resource
suite was used.

Environment: Xcode 27.0 (27A266a), Apple Swift 6.4
(swiftlang-6.4.0.34.1), macOS 27 arm64, Testing Library 2084. Actual entry
capacity was 77,839,802,368 free bytes and 52 percent memory free. The one
existing SoundAnalysis weak-capture warning was recorded without editing
that unrelated source.

| Evidence | SHA256 |
| --- | --- |
| 207-file source manifest | `53f53d723484f4f9fd3b43885d0409e527a32219ab57b2681d4e87752011041f` |
| Full native build/test log | `b53ecb72ff3560952e485a45d17a0a155c8c5a610c29fd0ea396ca757c8ef56d` |
| Bounded native runner | `fc0481740464fd93bd2f1856123307b880680b2b3018cc5572c672614f0209ef` |
| Actual native test binary | `774ad61a0802a9cc47db6830ddf3274601ec984bbacc71e922687d3ea9cc0c58` |
| Complete custody archive | `733058d8c865f3ac13cb640edd35cdfe445adeca9accedbeb93fb2d42c281647` |

The 8,452,378-byte archive was transferred to GCP and all 233 manifested
source, receipt, runner, log and test-product files were hash verified.
Canonical evidence is under
`/mnt/development/projects/evidence/hanlin-completion-a88b616f/image-input-bounds/`:
`NATIVE-CUSTODY-VERIFIED-01.json`,
`native-closure-01/evidence/NATIVE-ACCEPTANCE-01.json`,
and `native-image-input-859debf9-01.tar.gz`.
The archive retains the actual compiled original test bundle and resources.

Initial source packaging/EOF validation and a subsequent portable grammar
failure remain in `DIFF-CHECK-INITIAL-01.json` and `SOURCE-GRAMMAR-02.*`.
They were corrected before the frozen native run; `SOURCE-GRAMMAR-03.*`
records syntax acceptance. None is relabelled as an earlier native pass.

Full App, live Host transport, UI and device acceptance remain **NOT_RUN**
for this leaf. Root owns the central Tool/Broker pre-parser hooks and uses the
public `HanlinAppleImageInputBudget.validateWireByteCount(_:)` seam before
their own Data/JSON conversion. The component result proves the scoped native
input-admission behavior described above, with no total-memory claim.

## Central Tool and direct Host intake

The integration root now applies the same public standard policy before
`AppleNativeTool.execute` decodes the fixed `apple_image` tool envelope and
before `HanlinSystemServicesBroker.executeApple` converts a known Image
operation's parameter string to Data. The Tool's whole envelope shares the
original derived ceiling; it does not add an allowance supplied by JSON.
The original resource binding, service invocation, result cards, artifact
publication and other families remain on their existing paths.

The generic `apple.invoke` transport has a separate outer envelope whose
operation ID is discovered by its original canonical JSON decoder. That
outer conversion precedes `executeApple`; this change does not claim to
bound it before parsing. No JSON substring inspection, second decoder,
global family policy, or altered legacy Speech limit is introduced.

The two central Swift files pass portable grammar and exact source-order
review. The native 30-case receipt applies to the unchanged shared policy
and service; it is not a full-App or live Host transport result. Those
acceptance gates remain with the original App integration owner.
