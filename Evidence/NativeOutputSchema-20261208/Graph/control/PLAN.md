# Frozen original native manifest evaluation — source proposal only

Owner /root/shortcuts_source; conversation conv-3be487f363704f81bcec61339386b15f.
Exact Hanlin source 61d240f80db8178e56202ef9827e338af687ec53. No native command, device, compiler product build, resolver, dependency fetch or archive transfer has been launched by this preparation.

## Scope and reuse

Evaluate exactly Packages/HanlinAgentSDK/Package.swift (ac6f005d63b884d38699b1d24ad2fa3c9265e51b639aaacef2b5fcc2d547af71, 3867 bytes) and Packages/HanlinAppExtensionsSDK/Package.swift (d7673f786b99f3e135651e1a4b75c8d5f4f5907536c92f189df946a06c3d73a8, 4961 bytes).
The former is byte-identical to the lean-schema source manifest already reviewed; the latter moves the original leaf schema dependency to existing TranslationUI.
Use the original swift package dump-package route recorded by appextensions-manifest-5b96/run.py (1e088fd52e791a581493fad1f2fc28337de29817ea2ac2537413c8dcc9fa5984), and preserve full native stdout JSON plus stderr, actual command/exit/time/source prefix. No JSON is authored to represent an evaluated graph.
The private native layout is /Users/m1/builds/shortcuts-schema-manifests-61d240f8-3be487f3/source/Packages/<original package>. Both exact manifests are copied. Empty local sibling directories HanlinPlatform, HanlinPresentationSDK and HanlinExpoRuntime preserve the same directory layout admitted by the previous manifest-only evaluation; they contain no fabricated Package.swift or targets and are not evaluated.
Root separately owns reuse of25 unchanged original native evaluations and the original graph generator. A regenerated root Package.swift requires a later, separately frozen evaluation. No old targets/products count is assumed for either changed package.

## Native controller reuse

Use the original direct-parent guardian b6131d294f4221d5ae6a27deb1fab5a3f24001b13667d3213d2edb4a0f335d18 and parent/probe route from the actual lean8 gate; this does not re-execute those tests.
Guardian delta is source/namespace, two phase names,30-second deadline, and split stdout/stderr file handles to preserve raw native JSON. Its signal/unknown/reap/ESRCH policy is unchanged.
The parent is adapted from that same prior runner, with source2 fences instead of fixture125, no test command/XML, 128MiB private allocation cap, and explicit raw JSON/package identity, guardian-group and postflight acceptance checks.
Each phase is explicit and single-use: agent01 then appextensions01; there is no automatic retry. Preserve failure and partial stdout/stderr. No privileged OS action or process signal outside guardian-owned child group.

## Proposed budget and admission

Mac1 only, original Xcode27.0 DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer.
Each original dump-package receives an independent absolute CLOCK_MONOTONIC30s budget (TERM at27, KILL at30 if needed); bounded guardian cleanup remains distinct from native budget. Parent has bounded4s resource-probe calls and retains ordinary30s/1GiB old SDK/probe evidence untouched.
At most128MiB allocated files across both new phases/caches/controllers, plus4GiB OS disk margin and at least14GiB existing-peer forecast. Existing manifest-only measured allocation was81,920B/AppExtensions and753,664B/root;128MiB allows new private module-cache variance. This is a measured admission/postflight condition with sampled abort, not a hard filesystem quota.
Both fresh admission samples require normal memorystatus pressure1, >=4GiB estimated available RAM, disk floor and zero newly observed swapouts. Runtime/postflight requires normal pressure,>=3GiB available and zero new swapout. Max RSS comes from the actual /usr/bin/time -l stderr. No new memory claim is inferred from disk size.
Before dispatch, obtain a fresh bounded native-process/resource snapshot and coordinate any actual same-host owner conflict; mere foreign job count does not reserve the host. This task requires no simulator/device lease.
Private scratch/cache/config/security/module-cache directories only; default sandbox remains enabled. SWIFTC_MAXIMUM_DETERMINISM is task-local; no effective frontend limit is claimed without actual evidence. dump-package is manifest evaluation, not target compilation or dependency resolution.

## Acceptance and artifacts

Before and after each phase, verify both complete manifest bytes/hashes plus SOURCE-MANIFEST and all3 controller hashes. Each strict accepted result needs child exit0, guardian exit0, normal final result, no terminationReason/signals/error, both owned group ESRCH observations, actual JSON parse with expected package identity, source unchanged and resource predicates. Native exit0 alone is insufficient.
Save actual native source prefix, raw JSON+SHA+bytes, raw stderr including maxRSS, toolchain output, UID/EUID, exact argv, absolute timing, arm/start/result events, native PID/PGID, independent process absence, before/after capacity, partial failures and SOURCE-MANIFEST. Restore/package transfer must preserve exact bytes. Root will rebase paths only through the existing original generator.
No new SDK runtime tests, old28-suite execution, Hanlin full build, simulator launch or UI/physical acceptance is covered.
