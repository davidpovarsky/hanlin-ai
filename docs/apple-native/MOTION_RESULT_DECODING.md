# Motion result decoding

## Scoped correction

The original `AppleNativeTool.motionResultBlocks(json:)` decoded the entire
`HanlinMotionResult` for its fields, then decoded the same JSON again to choose
the body and again to choose the block type. Paths with a native failure or
`noData` skipped the body classification but still decoded twice. Those decodes
also materialized the result's original sample array.

The helper now decodes that original DTO once, computes one local incomplete
flag, and reuses the flag for the body and block type. A private predicate takes
only the completion-status `String`. The existing raw-JSON classifier uses the
same predicate after its own original decoder. Only the exact strings
`partial`, `cancelled`, and `interrupted` are incomplete. Unknown, empty, or
differently cased strings retain their original behavior.

This is a source-level removal of redundant work. No elapsed-time, memory,
whole-App, sensor, or device performance result is claimed.

## Preserved behavior

The original description, decoder and ISO8601 strategy, progress delivery,
vector formatting, sensor titles, DTOs and native Motion services are unchanged.
No decoder cache, replacement model, parser, sensor manager or renderer was
introduced.

The card keeps every existing field, unit and optional-value rule. A supplied
failure description still takes precedence over the no-data and incomplete
messages. Failure text does not independently change the original status-based
block type. Direct pedometer data still takes precedence over the latest
sample; absent metrics stay absent and real zero stays visible. The exact
decimal step-count string is retained.

The original copy action keeps the caller's JSON byte spelling as a Swift
String, including whitespace and Unicode. Title, icon, expansion and action
behavior remain unchanged. No Open action, file authority, live sensor
observation or successful completion is invented.

The public/internal caller-facing helper signatures remain:

- `motionResultBlocks(json:) throws -> [NativeUIBlock]`
- `motionResultIsIncomplete(_ json: String) -> Bool`
- `deliverMotionProgress(_:sink:)`
- `motionToolDescription`

Malformed result JSON still throws from card construction, while the raw
incomplete classifier conservatively returns true.

## Boundary of the improvement

The central `AppleNativeTool` separately calls the raw-JSON classifier when it
classifies the overall tool result. That later decode is outside this leaf and
remains unchanged. The claim is one decode inside card construction, not one
decode across the complete execution/presentation pipeline.

This leaf changes only the original Motion extension and adds a separate App
test file plus this document. It does not edit the original MotionHostBridge
tests, native contracts/services, central Tool/Broker, shared UI, localization,
global membership, project graph or original producer queue.

## Source and ownership

Base: `b30eb67c200b3aefd2cb35d9da220ca31388f9b6`.

Branch: `hanlin/completion-motion-result-decoding-a88b616f`.

The original 6,119-byte helper is identical to the affirmative Motion binding
handoff `6fec1e87911b484b3ea9b8fe1e3e191980e01064`, recorded in Asana master
story `1221066153486627`. Its SHA-256 is
`3abfff785faf1dbf519d0b9d74ca6dcb24c4e26a824b63b21a1c9ba9e4f7b429`.

Fresh source/reference, physical worktree, Heartbeat, Asana and two-Mac
observations qualified the three-path allocation. Unknown roots, the separate
native Motion input work, original App/native queues and all retained
presentation/integration owners remain protected. No ownership was inferred
from idle processes or old reports.

## Verification

The new `HanlinAppleMotionResultDecodingTests` contains **9 methods / 23 planned
executions**:

| Obligation | Executions |
| --- | ---: |
| Completed, no-data, three incomplete and three unknown/case-sensitive status paths | 8 |
| Failure text precedence with unchanged status classification | 4 |
| Populated capability/capture field order, values and units | 1 |
| Direct pedometer precedence and exact decimal count beyond JavaScript's safe integer | 1 |
| Latest-pedometer fallback with real zero metrics | 1 |
| Vector values and relative-zero/absolute-altitude fallback | 2 |
| Bounded 512-sample DTO with one summary and exact original copy | 1 |
| Malformed result rejection and conservative raw classifier | 4 |
| Unicode/whitespace copy without re-encoding | 1 |

These are synthetic presentation-contract fixtures using the real original
DTO decoder and original card helper. They are not measured native sensor
observations. The sample fixture is bounded and carries no timing assertion.

The source proof recovers the complete original helper by reversing only the
private predicate, local flag and affected calls. All outside-tree entries and
the original HostBridge test source remain unchanged.

At source freeze, the new App suite is **AUTHORED_NOT_RUN**. Portable Swift
grammar and independent source review are separate checks. No App, native,
simulator, sensor, SDK or old-cohort run is dispatched by this leaf. Original
graph membership and App acceptance remain with their existing owner.
