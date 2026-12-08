# SwiptermKit admission and execution record

This work implements the admission/measurement/maintenance preparation for
[HANLIN-LINUX](https://app.asana.com/0/0/1221274717260888). It does not register
a Linux provider in either shipping application. The MASTER requires G0 and G1
before a production adapter and G6 before TestFlight.

Conversation: `conv-ff770f81be75451e8b0afb40f1d7e7da`.
The original Linux POC remains
[ISH-ARM64-07](https://app.asana.com/0/0/1220546608369952); these results extend
that POC rather than creating another production engine.

## Current source and ownership

The published App160 branch was revalidated at
`b597867b63772a6bf8e691348466bafaf7fbe5b6`. The current MiniApps response
branch was revalidated at `65901ab12e170d140b6317a71a238f6a464bf895`, and the
current Apple snapshot leaf at `4ddb6e7da458f265681043c8bdaeb6c837de94fd`.

`source-identity-20261208.json` records exact Git objects. The upstream
scripts, performance analyzer, durable job store, Skill planner/registry and
host broker are identical across these source points, including both observed MiniApps advances. Other source
areas differ, so this is a scoped identity proof, not an assertion that the
applications or their complete tests are equivalent.

The active application release belongs to
`conv-8c41bf36fbf9486abf72060e38d617e3`. This work uses isolated Mac1
worktrees; it does not move its release branches, modify its caches, select
its simulator, rebuild its original runtimes or replace its signing inputs.

| Execution owner | Scope |
| --- | --- |
| `/root/upstream_gate` | Official source, artifact/rootfs provenance, standalone native POC |
| `/root/quality_upstream` | Original upstream inventory, candidate admission and focused controls |
| `/root/mac2_inventory` | Original performance analyzer and Runtime Tooling benchmark intake |
| `/root` | Source reconciliation, acceptance record, integration and handoff |

## Executed results and remaining acceptance

This checkpoint reflects actual execution on 2026-12-08. It is an internal
admission tranche, with production integration still dependent on G0/G1.

| Work | Observed result | Evidence and limit |
| --- | --- | --- |
| Original pinned SwiptermKit native POC | All 11 functional checks and completion PASS | [Canonical R5 summary](../../../Scripts/Runtime/linux-poc/evidence/20261208/native/native-poc-summary.json); SHA256 `134a3ceda312a99cc3f2f9853ff19c89c9193deb0d70d71e287f9e595b12f65e`; macOS host only |
| JIT and process behavior | JIT disabled and unprepared; eight guest processes ready before release; PTY stdout/stderr, exit7, SIGKILL and lifecycle PASS | Original framework runtime, not a mock or rewritten engine |
| Files and networking | Unicode roundtrip, controlled readonly/parent/symlink mount fixtures and guest loopback PASS | Narrow executed fixtures; complete tenant/network security admission remains open |
| Corresponding-source producer | First run's original guest and kernel commands succeeded; guest evidence collection failed | [Run48045992874](https://github.com/davidpovarsky/hanlin-ai/actions/runs/48045992874); exact e2fsprogs notice filename corrected, failure retained |
| Complete corrected source chain | RUNNING from `975b2a4e98998bf819fb153a76273a9212cd1726` | [Run48047989349](https://github.com/davidpovarsky/hanlin-ai/actions/runs/48047989349); native producer and rebuilt-binary functional test not yet accepted |
| iSH ARM64 reference | Seven of eight functional checks PASS; host CLI nonzero exit propagation FAILED | [Comparator report](benchmark-ish-comparator.md); this does not establish the behavior of iSH's embedded API |
| Same-Mac2 paired reference campaign | 70 unique invocations completed: 5 warmups and 30 timed samples per engine; all output checks PASS | [Full report and raw evidence](benchmark-host-paired.md); bounded intake verified both host rows; no physical-device or automatic-routing admission |
| iOS Simulator | One actual XCTest PASS, zero failures,11 functional rows PASS | [Simulator report](simulator-poc-20261208.md); exact original release, verified IOSSIMULATOR binary/ad-hoc signature; prior packaging/init failures retained |
| Physical iPhone/iPad | NOT_RUN: zero physical devices on both Macs | CoreSimulator devices reported by devicectl were explicitly excluded using hardware reality |
| Existing benchmark tooling | 57 unique controls PASS:20 analyzer,27 bounded intake,10 original collector | Required empty/malformed evidence fails; explicitly unselected empty performance reports cannot block unrelated release work |
| Original source monitor | 34 controls PASS and actual canonical receipt bytes/hash verified | A POC observation never sets native/product/distribution acceptance |
| Original Renovate extraction | Actual extraction PASS, all five tracked sources discovered | Original manager/config retained; protected live activation credentials absent |
| Complete dependency inventory | Actual ENOBUFS reproduced and fixed; complete inventory PASS | 1,888 manifests plus native lock; exact Git path/blob set independently verified |
| Source/build controls | 18 producer/input/routing,10 rebuilt-consumer and10 inventory controls PASS;15 original dispatcher controls PASS | Tooling controls, distinct from actual source execution |
| Evidence retention | Encrypted canonical POC archive uploaded and restored with exact binary hash | No cleanup/deletion of local producer or unrelated owners' data |

The source-built native operation verifies all four guest/kernel inputs
against the exact workflow source, run and attempt, hashes all six generated
framework slices, and runs the canonical functional harness linked to the
newly built local frameworks. The first failure cannot qualify for that
chain: its recorder did not retain the guest output before the notice
failure. A complete new run preserves the original provenance rule. Independent audit
then identified two remaining source-input retention gaps: the original Arm
AARCHMRS generator archive/cache and the distinct gomobile/gobind bootstrap
module versions. Supported preseed/retention controls are being added without
changing the upstream engine. Current source execution does not close these
gaps by itself. A separate 30-minute bounded native-host soak is being prepared.

The paired host experiment's initial external-lifetime median/p95 was
748.747/944.040ms for iSH and1004.475/1188.846ms for SwiptermKit. An11.154580s
Swipterm sample is retained. The host load was11.53–28.30, thermal/energy
telemetry was unavailable, and the cause of contention is not established.
These numbers include different original consumer startup paths and are
descriptive observations of this one workload. They cannot justify engine
selection on iOS or a general engine-speed claim. The 1052-obligation device
matrix remains incomplete, with zero measured device rows.

## Reuse the existing execution contracts

| Need | Authoritative existing implementation | Admission consequence |
| --- | --- | --- |
| Runtime lifecycle | `AppRuntimeCore.swift` | Add a provider only after G0/G1; no parallel manager |
| Host and workspace authority | `HanlinRuntimeBroker.swift` | Use the existing context and workspace identity |
| Durable jobs, output, interrupted recovery | `RuntimeJobStore.swift` | Preserve the unique execution ID and no automatic replay |
| Capability identity and registration | `SkillRuntimeContract.swift`, `SkillRuntimeRegistry.swift` | EngineID already supports stable raw strings; no second registry |
| Readiness and engine choice | `SkillRuntimePlanner.swift` | Selection occurs before effects; failed execution does not select another engine |
| SDK and app runtime kinds | `RuntimeModels.swift`, `RuntimeCapabilityContract.swift` | A future Linux case needs all consumers and old serialized-value checks |
| Upstream maintenance | `Scripts/Runtime/upstream-sources.json`, `run-upstream-bot.mjs` | Extend the original Renovate path and candidate proof; no second bot |
| Measurement and acceptance | `Scripts/Runtime/run_runtime_tooling_acceptance.py`, `Scripts/CI/analyze_performance_results.py` | Missing samples must fail admission; retain original xcresult provenance |

The existing runtime dependency lock, Package.swift files, app projects,
production registration and runtime routing are unchanged by this admission
tranche. Node Mobile, CPython, TypeScript, ios_system, JSC, QuickJS,
Expo/Hermes, NativeScript, WASM and remote Piston remain under their existing
owners and contracts.

## Gates

`admission-status.json` is the explicit gate ledger. A successful standalone
macOS POC does not pass physical iPad/iPhone acceptance, demonstrate Apple
App Review acceptance, establish a safe guest security boundary, or prove a
performance advantage over Hanlin's native engines.

G0 requires a documented distribution model covering the exact combined
work, corresponding source, licenses and notices. Hanlin's root license is
MIT; that alone does not settle the complete linked dependency graph.
SwiptermKit's GPL-3.0-or-later terms, its native kernel's separate GPL terms,
and existing third-party dependencies must be assessed together. No
alternate rightsholder license or accepted combined distribution model was
present in the MASTER/context when execution began. Do not relabel this as
an inability to experiment internally or as a universal impossibility of
GPL distribution.

The review record must distinguish the native kernel from the VMM path.
It must also address Apple rules 2.5.1, 2.5.2, 2.5.4 and 4.7.2–4.7.3:
[App Review Guidelines](https://developer.apple.com/app-store/review/guidelines/).
No JIT enablement, private API, OTA engine replacement, permission bypass or
silent network exposure is admitted.

G1 requires source/build input closure and actual device proof in addition
to successful package consumption. An official release artifact with a
matching checksum is verified artifact consumption, not a reproduced
producer build. Simulator slices are not physical-device execution.

## Evidence semantics

- `EXECUTED_PASS`: the named check really ran with the recorded inputs.
- `REUSED_VERIFIED_PASS`: an authentic prior receipt and complete unchanged
  dependency closure justify reuse; it was not rerun.
- `FAILED`: an executed requirement failed; its raw output is retained.
- `NOT_RUN`: no execution evidence exists.
- `BLOCKED`: a specific dependency, device, access or licensing gate prevents
  that operation.

The benchmark intake keeps all original requested engines and metrics in
the matrix, including unavailable/not-run rows. macOS smoke timings and
host RSS are labeled macOS observations and must not be used to enable
iOS automatic routing. A fair short-task comparison needs the required
warmups and timed samples, exact workload/input/output identity, device and
toolchain provenance, thermal/battery conditions, and the native baseline
versus feature-off and feature-on candidates.

## Live upstream activation limits

A read of repository-secret names on 2026-12-08 confirmed that
`HANLIN_UPSTREAM_PROTECTION_READ_TOKEN` and `RENOVATE_TOKEN` were absent.
No secret values were read. The repository has auto-merge disabled. These
are current observations, not an excuse to fabricate a protected merge
receipt or copy broad personal credentials into CI. The original
UPSTREAM-01 owner retains the protected-pipeline activation task.

The new candidate record can be monitored and tested without adding a
shipping runtime pin. A future release must provide actual update-PR,
native/consumer-regression and rollback evidence before being called
continuous accepted maintenance.
