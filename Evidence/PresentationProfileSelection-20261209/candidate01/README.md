# Selected profile definitions — source-only candidate

The original public resolver now rejects conflicting definitions for the selected
profile reference. It uses the existing PresentationProfile equality and
PresentationResolutionError.duplicateRegistration(reference.key). The product
delta is three inserted lines in the existing resolver.

Both public host initializers and synthesized decoding accept the host's profile
array directly. The original resolver previously chose its first matching
id/version without comparing the remaining matching definitions. The inspected
built-in catalog, document, preview and Share constructors currently provide
unique references; no production duplicate or security bypass was demonstrated.

## Scope and compatibility

Only the three original Swift files named in SCOPE.json change. Selection still
uses explicit conversation assignment, then the matching content binding, then
the host default. Equal duplicates, distinct versions and conflicts under an
unselected reference keep their previous behavior. Original missing-profile,
conversation, shell, catalog, capability and render-target checks are retained.
Historical resolved snapshots are not rewritten.

Base 82b6bdcf is an evidence-only successor of the readset's 91dc8495; the three
baseline inputs are identical. This branch is isolated from the root workspace
and from the frozen A2UI packet03/control03.

## Evidence and validation

REVERSAL.json reconstructs all three originals exactly. The original eight
PresentationScope methods and fourteen HostSurface methods are byte-preserved.
Six appended methods describe eight new parameter cases. The complete two-file
subset contains 28 methods/38 authored cases; those counts are not an entire
target or executed-suite result.

The actual product git diff --check passed. All Swift compilation, original
baseline reproduction, and Swift test execution remain NOT_RUN. There was no
Mac action, allocation, package resolution or alternative test harness.

The initial new-worktree setup stopped because --no-checkout had left its index
absent. The preserved read-only reconciliation proved a newly created empty
worktree, then original git read-tree -m -u HEAD populated the three scoped
files and a clean index. No existing product or user file was overwritten by that
setup recovery.

The private readset and complete original task responses are retained separately
under H/presentation-next-source-gap-audit01. Original task comments were requested
with a 50-comment cap; no complete latest-story claim is made. The independent
source peer is pending with /root/shortcuts_source; root owns integration and any
actual Swift execution.
