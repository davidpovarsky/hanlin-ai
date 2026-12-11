# Explicit operational five-second snapshot profile

This opt-in profile changes only the warm observer's per-request scheduling
allocation. It does not change native59 test sources, case deadlines, product
artifacts, ownership, resource ceilings, the eight-second absolute LIVE
freshness limit, or the original runner's ten-second first-LIVE gate.

The historical default remains a three-second request. Select the new profile
explicitly with --snapshot-transport warm-serial --snapshot-request-seconds 5.
The original three-second worker establishes the owner's birth, is closed and
reaped, and is then replaced by an explicitly five-second parent/child worker.
All bootstrap, close and startup time remains subject to the existing runner
first-LIVE gate. No real-time scheduling guarantee or deadline renewal is added.

Each five-second request is constructed after reading the current phases. A
complete five-second allocation must remain inside the same absolute sample
deadline immediately before dispatch. Every retry uses that same deadline.
There are still at most four metadata attempts and one typed timeout retry.
A metadata reap wait requires at least one plus five seconds remaining and
the full request allocation is checked again after the wait. Complete samples
must still pass the original deadline check after machine sampling/evaluation
and before SAMPLES/LIVE publication. Late data is rejected.

The child receives the explicit profile through its owned launch arguments;
its local send deadline cannot extend the parent's earlier request deadline.
Default child invocation and three-second behavior remain intact. The exact
inherited three-second timeout text is relabeled only in explicit five-second
mode; the exception type/cause, custody and structured timing are retained.

## Actual qualification

- Run01: 42 PASS, 0 FAIL, 0 SKIP in 20.060 seconds. Ten new transport/budget
  controls plus 32 existing controls unchanged from the 87810 baseline.
- Run02: three additional main-loop controls PASS in 0.064 seconds. These cover
  the three-second bootstrap close before promotion, failed birth binding
  without promotion, and rejection of LIVE renewal after last_good plus eight.
- Run03: the two affected real timeout controls PASS after the diagnostic-only
  label correction, in 8.443 seconds. They repeat two already counted methods.
- Total: 45 distinct successful controls, 47 test executions. No native59
  acceptance, macOS performance qualification or additional product-test count.

The large-frame subprocess control transfers more than 26KB and completes
after 3.15 seconds using the same five-second child. The real five-second
timeout test proves exact owned-child reap and survival of a separate child.
Public-process census fixtures and controlled clocks are explicitly unit-test
seams, not actual Darwin or MiniApps acceptance.

The actual earlier Mac profile (93179/FULLfa7c) completed three default-three
requests quickly with only two owned processes. It does not reproduce the
prior 25.9KB/162-owned-process load and does not establish the historical run09
cause. Run09 remains a retained RESOURCE_ABORT before any native testcase.

The separate original59 runner still must execute all original assertions with
this profile declared in its evidence. Its retained first-LIVE10, freshness8,
whole900/case300 and resource/identity guards must remain unchanged. Existing
default-three evidence must not be described as five-second qualification.
