# Original TabularData preview accounting

## Scope

This leaf continues the original TabularData implementation for APPLE-NATIVE-TOOLS-02
(Asana 1221037366220835, master 1221037595047730). Its isolated base is
932cb2a71a8644c25c4965cee048a7099700ccf5. It changes only the internal accounting
helpers in HanlinAppleTabularService+Columns.swift and adds one focused native
test file and this document. The adapter and native DataFrame are not replaced.

The original Columns source was delivered by this completion media lane at
5b18a9291cfd1d5e8b3e83a0a3d27aeb9e67705f. All other Tabular production files,
public request/result/operation shapes, Host and built-in tools, catalog,
generation and original test cohorts remain unchanged.

## The performance defect and bounded correction

Previously, requireOutputBudget(frame, limit:) allocated one cost for every
native row and visited every column/cell, then applied prefix(limit) to the
completed cost array. A one-row preview could therefore account all 250,000
admitted cells and allocate 10,000 row costs, even though only one row's costs
were used.

The new internal rowByteUpperBounds(frame, limit:) determines the prefix row
count before allocating costs or visiting cells. Scalar costs, name overhead,
output byte limit and original error are unchanged. The original no-limit
rowByteUpperBounds(frame) entry forwards with frame.shape.rows; both native join
inputs still use that complete-frame path. CSV export still requests
frame.shape.rows before Apple's original csvRepresentation and retains its
independent actual output-byte guard.

This changes preview accounting work from all admitted cells to returned cells.
It does not reduce input validation, input parsing, native operation work,
DataFrame memory, or the cost of producing the complete CSV. It does not
introduce pagination, omit input validation or change native table results.

## Limit, error and cancellation behavior

- Zero internal accounting limit returns no row costs. Column iteration,
  cancellation checks and name overhead remain. The public request's rowLimit
  of zero is still rejected by the original validator.
- Oversized internal limits, including Int.max, clamp to the actual native row
  count through Range.prefix; there is no allocation sized from that limit.
- A negative internal limit retains the standard nonnegative prefix precondition
  of the original implementation. Public negative rowLimit is rejected before
  native execution. Tests never intentionally enter a fatal internal precondition.
- The no-limit helper and full-frame CSV guard still charge all rows, including
  large values outside the requested preview. Invalid typed scalars in omitted
  input rows still fail original input validation.
- Per-column Task.checkCancellation remains in the original location, including
  when the requested prefix has zero rows. This does not add interruption inside
  Apple's synchronous parser, sorter, join or CSV writer.

The unchanged admission costs preserve UTF-8 escaping bounds, canonical base64
size, nil versus empty values and fixed native scalar allowance. Native
Int/Bool/Float/Double/Date/String/Data and their existing scalar encoding are
unchanged. Result rowCount, returnedRowCount and truncated remain the actual
original values.

## Actual verification and retained first failure

Tested source: `af50cf3c9b4bcadeef57acac153426c0644b641d`, with the original
production change from `e7a866094f9dd2fd257e904560195bfa2e17f058` unchanged.
The original four-module macOS profile compiled and executed exactly the new
11 methods / 33 cases successfully, including one diagnostic benchmark, on
2026-12-04 at 19:58:46–19:58:55 UTC. The job was `job_d296e43b4c36`, with one
Swift worker; all 239 source/resource/document/test file hashes and the focused
Package.swift remained unchanged. Own processes and workspace lock were
observed closed at 20:00:06 UTC. No other service cohort was executed.

The first attempt at source `e7a866` executed zero tests and zero benchmarks.
Swift Testing rejected a redundant suite-level `@available(macOS 12.3,
iOS 15.4, *)` annotation. Independently, its external supervisor timeout was
incorrectly set to 20 seconds and expired before a native exit receipt could
be captured. The compiler's actual failure, raw log, initial source and lease
are preserved; that native child exit code remains unknown. The correction
removed only the single annotation after both the canonical and focused
Package.swift minimums were verified as macOS 26 / iOS 27. All assertions,
fixtures, production and previous documentation were byte-identical. The
qualified successor used a 900-second external background budget and the same
540-second internal child limit. Full source peer `8191cd9e` and narrow
correction peer `f0cb6c7f` are recorded separately from runtime evidence.

New correctness cases cover hand-calculated mixed native column costs;
zero/overlarge limits and empty typed columns; exact Int64, fractional native
Date, floating special values, UTF-8/escaping, binary data and null/empty
previews; unchanged metadata; complete CSV beyond the maximum preview size;
large omitted-tail CSV and both-side join admission; returned-row byte
rejection; invalid omitted input scalars; public negative/zero limit errors;
and full/limited cancellation.

The diagnostic uses one actual 10,000-row / 25-column DataFrame (250,000 cells)
within existing admission. It compares the limited path with the retained
production full-row helper followed by prefix in the same process, using limits
1, 200, 1,000 and 10,000. Both paths are warmed once; five measured samples per
path/limit alternate invocation order and consume/assert equal accounting
results. Raw DispatchTime monotonic nanoseconds, workload, checksum and OS are
printed in the native log. No copied baseline engine or duration threshold is
used. These are accounting measurements, not full-app, UI, device, network,
input-parsing or complete-service performance claims.

Observed medians from the five raw samples per path are below. Each pair
returned exactly equal accounting costs and consumed its checksum. These
numbers describe this one process, native DataFrame and accounting workload;
they are not an end-to-end application benchmark or a timing acceptance gate.

| Requested rows | Complete-row accounting median (ms) | Limited accounting median (ms) | Equal row-cost sum |
| ---: | ---: | ---: | ---: |
| 1 | 63.804416 | 0.015334 | 1229 |
| 200 | 64.387041 | 1.296750 | 293080 |
| 1,000 | 64.451458 | 6.525958 | 1466360 |
| 10,000 | 64.865708 | 64.965459 | 14665040 |

The 10,000-row case measures the unchanged full-work case and has similar
observed cost. The smaller previews avoid accounting omitted rows; input
validation and actual native operations still process their original scope.
All raw samples remain in `TABULAR-PREVIEW-af50cf3c-NATIVE.log` (SHA256
`4275db6af960ecca779f9ce6eaa57f7898e65674f1c0b8cb08b44ec0ff338903`).
The first failed log has SHA256
`b5477edf792568ded6298a00af4376da7e1b59a8d687c274880101a80a5aad87`.
The actual compiled test executable is retained on its owned Mac cache with
SHA256 `cb2cdaab298c66fe27234632f740613cb4d203eb87e50762c7dae08972622892`;
no product is deleted or moved by this handoff. A fresh archive-status request
timed out; no new remote archive success is asserted.

No previous Tabular, Host binding, ResourceAccess or APPLE285-R1 cohort is
replayed. The original initial 24-pass/6-fail gate and corrected 7-method/10-case
native acceptance (plus 5-method/17-case Host binding) remain their original
source-qualified receipts. Separate original iOS compilation is retained and
is not relabeled as a new iOS run for this loop change. App/SDK/UI acceptance
belongs to the original owners.

## Ownership evidence

The allocated exact three paths were checked against 1,782 refs, 1,290 heads,
actual physical worktrees, Heartbeat, the complete original Asana leaf and both
Macs immediately before implementation. One Columns source variant was found;
both proposed new paths were absent. Forty-three unresolved historical paths
remain UNKNOWN. Retained Core/SDK/MCP, MusicUnderstanding, SoundAnalysis,
Translation and global release owners are unchanged.

The allocation and full source/caller/ownership proposal are under
/mnt/development/projects/evidence/hanlin-completion-a88b616f/media/
tabular-preview and tabular-preview-discovery. No native phase, foreign process,
device, credential or common Git configuration is changed by source allocation.
