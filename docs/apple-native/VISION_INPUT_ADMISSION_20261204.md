# Vision input admission — 4 December 2026

## Scope and original implementation

This change adds trusted input admission to the existing `HanlinAppleVisionService`,
its request decoder, and its existing native document request. It retains the
20 original operations, Vision request selection, ImageIO preparation, original
ResourceAccess snapshots, normalized coordinates, ROI correction, confidence,
orientation, downsampling choices, output formats, cancellation and cleanup.
Tracking and VisionKit retain their existing separate policies and services.

The source is based on `acd1638e13140705c431631c6299c55987c5ca06` in
`hanlin/completion-vision-input-a88b616f`. The exact six-file source and validation
identities are recorded under
`/mnt/development/projects/evidence/hanlin-completion-a88b616f/vision-input-admission/`.
The original FINAL03 checkout and all earlier test evidence remain unchanged.

## Trusted policy and source compatibility

`HanlinAppleVisionInputBudget` is `Sendable` and is deliberately not `Codable`.
Its positive finite defaults are 67,108,864 bytes per actual image read, 134,217,728
bytes cumulatively per invocation, and 1,048,576 bytes for JSON/options overhead
in the total wire ceiling. The wire ceiling is the overflow-checked Base64
expansion of the cumulative limit, four bytes of extra separate-input padding,
and the overhead allowance. It covers the original primary/comparison pair.
It is a transport admission limit, not an estimate of native decoded memory.

The old public symbols and default arguments remain exactly available:

```swift
HanlinVisionOperationRequest.decode(_:externalImageProvided:externalComparisonProvided:)
request.validate(externalImageProvided:externalComparisonProvided:)
service.execute(_:input:comparisonInput:)
```

Each forwards to an overload with a required trailing
`inputBudget: HanlinAppleVisionInputBudget`, using `.standard`. A trusted Swift
caller can provide a different policy. Original JSON keys are unchanged and
never grant byte limits, resource authority or a caller context.

`budget.validateWireByteCount(_:)` and `budget.maximumRequestByteCount()` are public
so the existing Host can apply this exact policy before its own Data allocation.
The shared decoder calls it before constructing `Data(json.utf8)` or parsing JSON.
Typed request validation admits both encoded source lengths before any Base64
decoding. Unknown/null field rules and Foundation's original strict Base64
validity semantics remain intact.

The mixed Vision Tool also exposes `vision.track_object`. Its public pre-parser
seam is `budget.validateToolEnvelopeWireByteCount(_:trackingBudget:)`, whose
tracking policy defaults to `.standard`. It delegates to the larger of the two
original family ceilings, validates both trusted policies, and rejects negative
or excessive counts. It does not copy Tracking arithmetic or alter Tracking
source. After operation selection, each original native decoder still applies
its own family policy. Central Host/Tool changes belong to the integration owner
and are outside this six-file leaf. The generic `apple.invoke` outer envelope
has not been changed by this work.

## Actual resource accounting

One call-local ledger follows the primary input, comparison input and the
existing document preparation path. Metadata-only operations do not read an
image. An inline input is length-checked before Foundation decoding, then its
actual decoded count is checked for padding-sensitive limits. No array of
decoded images or alternate decoder is introduced.

Before each original snapshot, the remaining cumulative allowance is computed
without unchecked arithmetic. The existing
`HanlinAppleResourceAccess.snapshot(_:maximumByteCount:checkCancellation:)` receives
the smaller of that remainder and the per-read limit. Zero remainder fails before
opening the next resource. The ledger records the actual Data count or the size
of the resulting private snapshot. The same data or URL supplied twice counts
twice. Source files stay unchanged, failed preparation cleans its snapshot, and
outer request cleanup owns completed preparations.

This policy bounds admitted encoded inputs and copied snapshot bytes. It does
not claim to bound ImageIO decompression, Vision model or inference memory,
decoded pixel buffers, mask outputs, or the entire process. Existing pixel,
metadata, downsampling and inference defaults have not been silently changed.
Existing callers, including PDF OCR, use the same original Vision service and
therefore receive its standard input admission through the preserved entrypoint.

## Focused validation and honest acceptance

The new `HanlinAppleVisionInputAdmissionTests` suite contains 16 methods and
44 verified macOS executions. It covers invalid/overflowing trusted policies,
UTF-8 wire boundaries before JSON parsing, typed primary/comparison admission,
both original mixed-Tool ceilings and invalid constituent policies,
strict Base64 and padding, rejection of JSON policy grants, exact native image
bytes from Data/file/inline sources, orientation and source preservation,
oversized original snapshots, repeated native comparison reads and remaining
budget, zero budget before a missing second file, original native document
recognition, cancellation, independent call ledgers and exact public symbols.

The document fixture's CoreText/CoreGraphics/ImageIO implementation is copied
unchanged from the existing `HanlinAppleVisionDocumentTests.documentFixture`.
Expected text is never injected into a native observation. New document checks
exercise `RecognizeDocumentsRequest` with the new trusted admission policy.

Only the new suite is selected in the original four-module native component
profile. Existing Vision, document, Tracking, Image, PDF and Resource cohorts are
not replayed. Their old receipts remain attributed to their actual sources and
platforms; this leaf does not relabel them as a new combined pass. A source freeze
and grammar check are not native acceptance. The native results, compiler warning,
failure attempt, actual counts, hashes and custody are recorded below.
App, UI, JavaScript bridge, simulator and physical-device acceptance are separate.

## Verified native handoff

The exact tested source is `d18be1ee9d58d37cc3aeb71a7b0e362e0861a4e5`, tree
`5b897e9aa6ae2108aa5e550e0fe92c4da823ff11`. The final handoff changes this document
only; all five Swift files remain byte-identical to that tested source. Source
`89ec346d3e45eea28434be88ec8a6ba26b3fdcd0` and its original 14/39 plan remain
preserved. It never ran: the mixed-Tool addition was qualified before the first
native dispatch, with the original 14 methods' text and assertions unchanged.

On 4 December 2026, the original four-module component ran on Mac2 with Xcode
27.0 (27A266a), Apple Swift 6.4 and macOS 27 arm64. Job `job_809446b1a607` started
at 12:03:06 UTC and closed at 12:04:40 UTC. All 217 original manifest files were
verified without source drift; 200 were reused after hash verification and only
17 files differed from the earlier closed component profile. Its 16 methods
performed 44 cases, with zero failures or skips. The actual native suite took
44.239 seconds, including three real document-recognition cases. This timing is
an observed run, not a performance benchmark.

The native test driver returned zero. The combined wrapper returned one because
its subsequent plain-import client used the obsolete `debug/Modules` location.
That failed probe, command, log and receipt remain unchanged. The same client
bytes then passed typechecking against the actual emitted original modules in
`out/Products/Debug`, at 12:06:18–12:06:25 UTC. This qualification changed only
the compiler's module paths and used an owned module cache. It neither edited
source nor repeated native cases. The client uses ordinary
`import HanlinScriptDeviceServices`, with both the default and explicitly supplied
tracking policies. The original unrelated SoundAnalysis capture warning remains
in the log and was not edited by this leaf.

Canonical evidence is under `vision-input-admission/native-d18be1ee/` beneath the
project evidence root. `native-closure-01/evidence/NATIVE-ACCEPTANCE-01.json` records
every method and its actual parameter count. `PUBLIC-CLIENT-02.json` records the
qualified command and emitted module hashes. `NATIVE-CUSTODY-VERIFIED-01.json`
records the 285 payload files, including exact source, original native products,
logs, source manifests, the failed initial public-import attempt and its successful
qualification. The archive is `native-vision-input-d18be1ee-01.tar.gz`, 20,925,200
bytes, SHA256 `d72c21e5b65e27643616e071bf397c167f3db40ca3f4cdea59c05890b7e9b447`.
Original sources and receipts remain available. No existing native cohort was
replayed; no new App, iOS Simulator or physical-device acceptance is claimed.
