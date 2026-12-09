# MiniApps provider product projection correction

Only `Scripts/CI/IntegrationValidation/miniapps_provider_sources.json` changes on isolated branch `hanlin/miniapps-provider-products-20261209-3be487f3`, based on exact `7c2454c971953e31fa08090cbcec19e534f13123`.

The checked-in MiniApps target already declares and links 40 unique products. Its validator manifest listed 37. The correction appends only `iTorahShortcutsKit`, `iTorahShortcutsActions` and `HanlinSchemaValidation`, matching the existing SDK writers and physical graph. The prior 37 entries/order and every other JSON value are preserved. PBX, Package, pins, producers, validators and all test bytes remain unchanged.

## Actual selected evidence

The same two original methods ran once against each input vector:

| Vector | Actual outcome | Unittest duration | Known process scope |
|---|---|---:|---|
| Original manifest fd4e | 2 FAIL | 0.087 s | PID/PGID 3827572 absent twice |
| Corrected manifest eaeacb1d | 2 PASS | 0.123 s | PID/PGID 3828557 absent twice |

The positive baseline fails at the original exact product-set assertion (project_graph.py:296). That earlier assertion also prevents the negative case from reaching its expected missing-framework-link message. Both unchanged methods pass after the metadata correction. No selected case was skipped and no earlier pass was reused. The other 22 methods and all native acceptance remain NOT_RUN.

The original d204 bounded driver's 1,650-byte process-control loop remains byte-exact: child 60 s, TERM drain 5 s, KILL wait 2 s. The task preflight/one original unittest command and final custody summary are the only surrounding adaptations. Both runs ended naturally without signals or timeouts. All 15 materialized inputs (8 runtime inputs and 7 provenance guards) and the Git index remained unchanged during each run.

## Preserved limits and diagnostics

The phase used existing /usr/bin/python3.12 and original PYTHONPATH, with no install, stub, resolver, compiler or Mac. The original host gate remains 5 GiB disk free / 1 GiB MemAvailable; this phase caps incremental disk and address space at 256 MiB. Each raw output file is additionally bounded at 8 MiB. Current observed child RSS is reported as the maximum child value, not as an exclusive per-test peak.

The new no-checkout worktree initially had an empty index. Original read-tree populated only the 15 real Git files. A planning assumption of physical 0644 was corrected to the observed shared-worktree 0664 while Git modes remain 100644; no chmod or source substitution occurred. A constrained threaded Git lstat attempt failed before tests, then the same read-only Git check used serial per-command mappings under the unchanged cap. All raw setup diagnostics are retained.

This source is uncommitted and unpushed. Root owns integration and publication after independent source review. TaskWorkspace consumer/domain-provider and native dependency acceptance remain separate.
