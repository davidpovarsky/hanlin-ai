# Caller-selected original widget execution limits

## Contract and implementation

The existing HanlinScriptExecutionLimits is the single immutable configuration.
Every field is optional. Omitted and JSON-null fields mean **no product ceiling**;
an explicitly specified value must be a positive integer. Unknown fields are
rejected so a misspelled limit cannot silently remove a caller's bound.

| Field | Enforcement |
| --- | --- |
| timeoutMilliseconds | Original execution session's monotonic deadline; guarded JavaScript, native waits, callbacks, and renderer traversal share cancellation |
| compileTimeoutMilliseconds | Existing Babel compiler before/after public JavaScriptCore evaluation and during its existing AST traversal; each compiled module gets its own invocation deadline |
| maximumSourceBytes | UTF-8 authoring source and imported/dynamic source; the original XML input uses the same source bound |
| maximumPreparedSourceBytes | Prepared JavaScript, including existing artifact/transpile-cache hits and dynamic eval cache hits |
| maximumOutputBytes | Exact UTF-8 encoded result: the Hanlin adapter's Codable evaluation envelope, the original renderer's ordered array of tag/props/children roots, or the original XML response |
| maximumElementNodes / maximumElementDepth | Resolved element trees, component-resolution depth, and original XML elements; one counter per Dynamic Island root preserves the original region semantics |
| maximumPropertiesPerElement / maximumMaterialBackgrounds | Resolved native element properties and non-spacer material backgrounds |
| maximumSnapshotEntries / maximumSnapshotFileBytes / maximumSnapshotBytes / maximumSnapshotDepth | Existing streamed immutable execution-package copy |
| maximumActiveSnapshots | Actual retained original snapshot leases in the same execution-container directory |
| maximumMemoryBytes | **Explicitly rejected by this JavaScriptCore consumer.** Public JavaScriptCore exposes no enforceable per-context heap cap |

The authoring compiler, HanlinScriptWidgetRuntime.run/performAction, and
HanlinOriginalScriptWidgetSession accept the same DTO with .unbounded as the
default. Existing calls remain valid. Legacy static ceiling accessors now return
optional values and report nil instead of advertising the removed fixed limits.

No dispatcher, VM, registry, native service, or second JSON parser was added.
Immutable cache retention sizes still govern evictable caches; a cache miss
recompiles the source and does not reject an execution.

## Safety and real platform boundaries

Original cancellation ownership, exact-once terminal delivery, active request
accounting, package identity/generation checks, descriptor-based file access,
no-follow rules, hard-link rejection, atomic publication, and snapshot leases
remain authoritative. Unbounded time does not disable explicit cancellation.

Tree resolution, nested child-array traversal, prepared-tree Codable/hash/equality,
and snapshot copy/removal use explicit frames instead of recursive Swift calls.
Cycles are rejected using live object or pinned directory identities; shared
acyclic subtrees remain valid. Root Fragments preserve original normalization.

Foundation remains the JSON codec. A nonrecursive graph check rejects reference
cycles before invoking it, and actual Foundation representation/depth failures
are propagated. OS file-descriptor, disk, memory, parser, and WidgetKit lifecycle
limits remain real constraints. These are not described as product quotas.
Public JavaScriptCore cannot forcibly preempt a native parser or built-in C call:
the existing compiler checks before/after those calls and guards JavaScript AST
work, loops, functions, catches, and dynamically compiled code. A requested heap
bound is rejected rather than silently accepted.

## Validation authored for the exact change

- DTO old-wire compatibility, null/unbounded semantics, bounds above the former
  8 MiB ceiling, and 18 invalid/misspelled/type cases.
- Native compiler/run fixture above former 512 KiB source, 2 MiB prepared source,
  1,000 nodes, depth 64, 128 properties, and four-material defaults.
- Caller-selected exact-bound and over-bound cases for nodes/depth, properties,
  materials, output, prepared source, authoring source, and unsupported heap caps.
- Real compiled guarded loop timeout, explicit cancellation of an unbounded
  original session, and dynamic cache-hit validation.
- Real Foundation cycle/deep-value handling, prepared tree Codable compatibility,
  equality/hash, and more than 32 simultaneous actual snapshot leases.
- Existing original HTTP fixture now declares its own five-second test execution
  bound instead of reading a removed production default.

These are authored native tests, not claimed test passes. Native compilation and
execution are owned by the root integration lane and require exact-source receipts.

## Public API evidence

Inspected the installed iPhoneOS 27.0 SDK JavaScriptCore public headers on the
Scaleway Mac on 2026-12-01. They expose garbage collection/managed references,
not a per-context memory or native-parser preemption limit. Apple's public
[JSVirtualMachine documentation](https://developer.apple.com/documentation/javascriptcore/jsvirtualmachine)
describes the same supported bridge memory management and threading behavior.
This was read-only SDK inspection, not a compilation or runtime test.
