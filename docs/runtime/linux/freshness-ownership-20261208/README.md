# Source freshness and ownership reconciliation — 8 December 2026

## Result and scope

This is a read-only reconciliation by `/root/mac2_inventory`, conversation
`conv-ff770f81be75451e8b0afb40f1d7e7da`. Observations span **14:15–14:32 UTC**.
It changes no product code, engine selection, existing worktree, release owner,
service, simulator or other owner's job. The only write is this evidence directory
in an isolated worktree based on
`ba04abacd735acc0d675d8bbdea798cee8c25238`.

The three maintained refs are unchanged from the earlier source assessment.
All **eight scoped contract objects match between those three maintained refs**.
Our admission work intentionally changes three of those scopes: the Runtime
tooling tree, performance analyzer, and analyzer tests. The five remaining
contracts and original production trees match the App160 base. This is not a
claim that the entire maintained branches, all Node Host code, or every application
source file are identical.

No new engine execution, compilation, CI dispatch, full inventory, archive
operation, device action or test was performed by this lane. Hash checks below
verify retained bytes; they do not rerun or independently certify other owners'
functional outcomes.

## Maintained source identities

The exact `git ls-remote --heads` response was captured once at 14:17:37 UTC in
[the Mac1 raw observation](raw/mac1-processes-and-refs.txt).
[The object reconciliation](source-contracts.json) records all full Git object IDs.

| Maintained ref | Observed full commit |
|---|---|
| `codex/hanlin-app160-original-host-20261208` | `b597867b63772a6bf8e691348466bafaf7fbe5b6` |
| `hanlin/miniapp-response-contract-20261208-3be487f3` | `39e7a491c3fa61fd0325cbb96fef0669b52cb5a0` |
| `hanlin/apple-data-snapshot-failure-20261208-8c41bf36` | `4ddb6e7da458f265681043c8bdaeb6c837de94fd` |

The eight paths are exactly the keys from
`docs/runtime/linux/integration-validation/source-reconciliation-1308.json.reconciledOriginalObjects`:

| Contract | Between the three maintained refs | Admission root versus App160 |
|---|---|---|
| `Scripts/Runtime` tree | Identical | Intentionally changed tooling |
| `Scripts/CI/analyze_performance_results.py` | Identical | Intentionally fixed evidence analysis |
| `RuntimeCore/Core/RuntimeJobStore.swift` | Identical | Unchanged |
| `RuntimeCore/Core/Skills/SkillRuntimePlanner.swift` | Identical | Unchanged |
| `RuntimeCore/Core/Skills/SkillRuntimeRegistry.swift` | Identical | Unchanged |
| `HostServices/Runtime/HanlinRuntimeBroker.swift` | Identical | Unchanged |
| `RuntimeDependencies.lock.json` | Identical | Unchanged |
| `Scripts/CI/Tests/test_analyze_performance_results.py` | Identical | Intentionally changed analyzer controls |

The abbreviated RuntimeCore/HostServices paths in this table are under
`AI_HLY/Downstream/`. The full RuntimeCore tree, HostServices/Runtime tree,
dependency lock, `Package.swift`, and `AI_HLY.xcodeproj` tree are identical
between App160, the assigned combined root `ba04abac…`, and later published
root `cac91da4d7fb58b67ed7fbb3a635a6d7837dfb93`.
The latter differs from the assigned root only in four recorded documentation
paths. No branch was moved or rebased during the check.

### Four Node Host deltas remain outside that equivalence

App160 to MiniApps `39e7a491…` still changes precisely these four paths under
`AI_HLY/Downstream/RuntimeCore/Node/Host/`:

| Change | Path | Current SHA-256 |
|---|---|---|
| Added | `Tests/miniapp-visual-native-values.test.mjs` | `88f90be30e0f17084a8ddcabf551cae0eb7c5bad13d6db3f49538cf81eed69d6` |
| Modified | `miniapp-authoring.mjs` | `aebff2cde2cc422648760d5f988ddbb0ec44b0a4a85e5b4834f32a7f775f327a` |
| Added | `miniapp-visual-native-values.mjs` | `172e20ca0605da3251258341bf6dec3a336e1485844b6b8fba98f1824a014df8` |
| Modified | `miniapp-visual-structured-values.mjs` | `90315ba9ec72f4cd01cb38cca3841e727ca3843fba71488f05ab00277525468c` |

The earlier Node coexistence receipt is not transferred to the entire current
Host tree. The previous RequestFile-host prerequisite assessment remains in
`../latest-host-assessment-20261208/`; this check does not rebuild that host.

## Ownership, sessions and capacity

[Heartbeat selection](raw/heartbeat-selected.json) was read at 14:22:40 UTC
from a 1,143,211-byte snapshot with SHA-256
`2c1eeaee6da0b9f425e6465515dbb125e15913fb15fad3ee16330b38e2b9f234`.
The existing 600-second self-report threshold was applied at read time.
A stale self-report is **not evidence of a stopped agent**. Historical duplicate
aliases were not counted as new owners.

| Scope | Exact owner/evidence | Observed interpretation |
|---|---|---|
| Hanlin release | Conversation `conv-8c41bf36fbf9486abf72060e38d617e3`, agent `agent-9c19f2bbacf14d8287c58455fe2947e9` | Fresh working report; MiniApps BFT10 failed exit65, owner diagnoses retained logs; no release takeover |
| Current Linux integration | Our conversation `conv-ff770f81…`, agent `agent-a4b425662a294f3ca79451d7597b6ff7` | Self-report stale at the read snapshot; actual parent work continues independently |
| Independent runtime QA | Conversation `conv-b80134302b114f8ba4e67e686ceba4be`, agent `agent-fd03a98ba8f545069987d39907a7b7f1` | Self-report stale at 14:22; later retained receipt at14:24 observed below |
| Lorvex full SwiftPM | Conversation `conv-c301f03200624144b2dfbfffdd80bc58`, agent `agent-c4a76f68b06b4b41925203b8571c99aa` | Fresh report names job62e and PID11094; matches direct process/source evidence |
| MiniApps source worker | Conversation `conv-3be487f363704f81bcec61339386b15f`, agent `agent-9c293c1cf55e4140a146da3aff2a16c1` | Fresh source-only report; previous native preparation refusal closed |

The original inbox CLI was inspected, then its **read-only list** operation was
used at 14:27:24 UTC. Five relevant messages are retained in
[mailbox-selected.json](raw/mailbox-selected.json). No message was sent,
acknowledged, claimed, cleared or used to alter another owner's allowance.
The initial unprivileged database read failed for directory permission; the
original CLI's authorized sudo read-only route then succeeded. No access
configuration changed.

### Mac1

At 14:17:37 UTC, **PID11098 was Lorvex's active `swift-build -j 4 --build-tests`**,
not our inspector. Its cwd was
`/Users/m1/builds/lorvex-full-swiftpm-68a-c301f032/apps/apple`;
parent11094 ran original `script/verify_swift.sh --core`;
controller11024 ran the original full-SwiftPM controller in its own workspace.
The retained source is `68a86c191eca637f3d61aca98ba8d5eb346bedd6`.
Its existing binding file is 3,493 bytes with SHA-256
`56d1e1c5b90f2971efe42ac4612c241e732a060e92ec2d63024cb9308cb5e47e`.
[Source/controller evidence](raw/lorvex-source-and-controller-binding.json)
and mailbox message `msg-48169f405cad4515b06147d8e0e6947a` agree.

Mac1 has 10 CPUs and 16 GiB RAM. The 14:17 snapshot had
18,159,689,728 free disk bytes and load 5.74/4.22/3.51.
The separate 14:26:25 memory snapshot had 56,612 free 16-KiB pages.
These are timestamped observations, not current resource reservations or a
claim that another compile is prohibited.
The original inspector owner separately reported its earlier preflight refusal:
job `job_643caf875ba0` did not launch the runner. This check did not retry it.

At 14:26:25, `devicectl list devices --timeout 5` returned **12 simulated
devices and zero physical devices**. A bounded process-name scan at14:29 found
no matching Codex/AGY/OpenCode/Cezar executable names; it is not a claim that
remote ChatGPT sessions or unobserved coding runtimes are absent.

### Mac2

At 14:22:49 UTC, Mac2 was arm64, 10 CPUs, 16 GiB RAM, with
37,274,849,280 free disk bytes, load46.97/62.50/56.46, and4,472 free16-KiB pages.
An xcodebuild process37574 and Swift compiler children were observed.
At14:26:34, PID37574, parent37572 and compiler parent37989 no longer existed.
Their exact historical ancestry was not recoverable from that second snapshot.

A later owner mailbox report at14:23:38 names Lorvex's one original Today
native case on simulatorE0FD under conversationc301, agent
`agent-0a4c9cd75a24461a93dfcc444ea6f39f`. It is an **owner-reported phase**,
not retrospective proof assigning the exited PID37574 to it.

Go was absent from PATH. Bounded checks found no VERSION file at the default
Homebrew/Go paths or our comparator/benchmark tool paths, and no versioned
Go toolchain directory in the selected module-cache parent. Exact Go1.26.8
availability on Mac2 remains **NOT_VERIFIED**, not proven globally absent.
No binary was executed or installed. A first broader metadata probe timed out;
[that incomplete observation](raw/mac2-initial-probe-timeout.json) is retained.

Mac2 returned **20 simulated devices and zero physical devices**. No device
state changed. Load or free-page counts alone are not capacity admission gates.
This lane did not determine a new job's measured memory requirement, swap
trajectory or complete remaining-growth budget, and therefore issued no native
dispatch or reservation. The parent owns the distinct inspector decision.

The already-read Google Cloud state is x86_64 Linux, timestamp14:15:43,
load1.84/1.38/.98. No additional Linux toolchain/routing probe was performed
after the parent canceled that proposed alternate route.

## Independent QA evidence found without rerunning it

[The supplemental assessment](qa-supplemental-assessment.json) and retained
small raw files describe **another owner's** campaign under
`/Users/m1/builds/hanlin-heavy-runtime-qa-20261208`.

The log text for `heavy-r1/run.log` matches Sentinel
`job_90ab2de43ca1` (14:09:15–14:11:23 UTC), and `extra-r1/run.log`
matches `job_7867e353b092` (14:12:52–14:13:51 UTC), after terminal
whitespace normalization. [Exact log binding](raw/qa-job-log-binding.json)
retains both hashes/texts. Sentinel identifies the host and job; the independent
Heartbeat report supplies the conversation/agent attribution. A precise Asana
task ID was not present in these scoped receipts.

The retained campaign report is20,690 bytes, SHA-256
`d2c1f5b984df9cc0d8c0195f6908b7243a39a81b0f552bd6860f89c3acf00e24`.
All18 small result files listed by it matched their recorded hashes when read.
This is byte integrity verification, not a fresh engine run or independent
correctness certification.

### Engine and workload identities

The standalone Swipterm app receipt names source
`bf2cbe1f34ac318cd84d72fb3ef45552f42b7a13`.
Its retained Package.resolved (SHA-256
`1a098debebb2a57f7f304399a463ab73c9c1e468a984d7b172a33579c3d590d6`)
pins SwiptermKit **0.2.2026120804** at
`12384d711b95fce50da5ec43acba78e3be45c0b6`.
The observed guest identity says kernel6.12.120-swipterm, Alpine3.25.0,
Python3.14.10 / package3.14.10-r1, and Node26.13.1 / package26.13.1-r1.
Host VMM JIT was reported false; guest V8 default and `--jitless` are
distinct configurations. The installed guest packages exceed the original
16-package minirootfs. No original-rootfs SBOM is transferred to that modified
guest.

The native baseline is Hanlin build149203. Its own provenance resource explicitly
says **source unavailable for the local build**. The separate runtime manifest
names runtime-bundle source `d4d1b5e14e9f418e33878539b4e64642896dd3b2`,
Node24.5.0, and CPython3.14.6; that does not restore whole-application source
provenance. This lane did not reauthenticate consumed framework-member hashes
for either side. Our authenticated0804 native result is not silently substituted.

[Workload and wrapper source capture](raw/qa-workload-and-wrapper-sources.json)
retains the exact bounded scripts. Core workload SHA-256 values are:

| Workload | SHA-256 |
|---|---|
| Python8 workloads,3 observations each | `e91a70f92d32e0aecd368bf09a0d128cdbf4ee038ff16728d7fc4709bbc3b223` |
| Node wrapper workload | `42bc0adb4c31c3c3d400a64c4d6d8eedfb1833f8c8768999da2f3c7d3f767ebe` |
| Shared pureJavaScript workload includingWasm | `92f41bf183733a6a2cb551b3e564fb28c29a85993d6daf8a3eb56073c5796741` |
| Shell workload | `281b71894e9ac461dae26714539099891027db409358a129230f0655a35744f2` |
| TypeScript transpile workload | `9b3e095077b27adc11c55cbe691b0df4251887f8edcc2b008c8f3bcae8c242a3` |

### Twelve recorded failed rows

The campaign report declares174/186 comparative rows passed.
The12 failures were recovered from the actual retained raw JSON, preserving
source digest, exact zero-based sample index and error in
[qa-supplemental-assessment.json](qa-supplemental-assessment.json).
The row IDs below are review identifiers constructed from original
engine/name/sample fields; they were not injected into the original results.

| Row IDs | Original error |
|---|---|
| `hanlin_node/wasm_1M/0`, `/1`, `/2` | `RangeError: Maximum call stack size exceeded` |
| `guest_node_jitless/wasm_1M/0`, `/1`, `/2` | `ReferenceError: WebAssembly is not defined` |
| `quickjs/wasm_1M/0`, `/1`, `/2` | `ReferenceError: WebAssembly is not defined` |
| `hermes/wasm_1M/0`, `/1`, `/2` | `ReferenceError: Property 'WebAssembly' doesn't exist` |

The separate nativeNode single-addition fixture prints42 and succeeds; it does
not explain the mixed million-call failure. No engine defect root cause is
asserted. Missing Wasm support under a particular configuration remains a
recorded capability limitation for that configuration.

One source detail matters when reading the job status: the other owner's guest
harness discards individual command return codes outside package installation.
Therefore wrapper exit0 cannot override failed row/command records.
No harness was changed in this lane.

### Reuse disposition

**NOT_ACCEPTED for LINUX06 performance/device/routing admission.** The observations
are useful as supplementary capability and failure evidence for that exact
independent campaign. They have three warm observations per workload, sequential
suites, different native/guest versions, and shared-host contention. They do not
supply the required physical-device five warmups plus30short/fivelong measured
independent samples, complete source closure, p95, energy/thermal evidence, or
matched all-engine memory measurements.

The original report itself excludes full-appGUI, physical-device and integrated
PR48 routing acceptance. The standalone app's earlier UI launch was blocked;
that record is retained separately. No new full-engine matrix credit,
automatic fallback, replay or device acceptance is granted by this
reconciliation. The other owner's archives and processes remain untouched.

## Evidence closure

`evidence-manifest.json` hashes every retained file in this directory.
Large application binaries, frameworks, root images, build caches and archives
were neither copied nor republished. Raw snapshots are point-in-time facts;
resource measurements and self-report freshness do not constitute an exclusive
host reservation. The parent retains final integration, ledger and release
ownership.
