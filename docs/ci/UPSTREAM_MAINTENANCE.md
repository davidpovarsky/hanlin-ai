# Upstream maintenance acceptance contract (2026-11-15)

Renovate is the only update bot. Its exact version, Node toolchain, lockfile, SRI and license graph live in `Scripts/Runtime/DependencyUpdates`. Automation Node is separate from embedded Node. Existing Tuesday scheduling is retained; no new push/PR trigger is introduced. Configuration follows the original [Swift manager](https://docs.renovatebot.com/modules/manager/swift/) and [regex manager](https://docs.renovatebot.com/modules/manager/regex/) contracts.

`upstream-sources.json` records original OpenClaw, tree-sitter-bash, swift-tree-sitter and Yams revisions. These records monitor source provenance; they neither vendor implementations nor claim the future Skills consumers are integrated. Yams 6.2.2 belongs to the Skill Format owner. Xcode shared project pins, private SDKs, NativeScript/Expo compiler sets and ABI updates require their canonical owners. Generated mirrors and fixtures are excluded. SwiftPM manifest proposals still require resolver/build evidence on Apple before acceptance.

The existing Runtime updater supports read-only `--plan`, isolated `--host-package=NAME --target-version=VERSION`, and existing lock synchronization. Native updates require explicit `--include-native`; source-patch drift fails before applying pins. Major, native, binary and source digest changes require manual review. A changed upstream release never updates an installed IPA automatically.

## Candidate lane

A same-repository isolated Host patch/minor candidate must change only the four canonical Host/Runtime manifests. `prepare-upstream-verification.mjs` authenticates actual PR HEAD/base/diff, original npm Git commit, SRI, stable version, embedded engine compatibility and unchanged license. Unscoped transitive graph or native artifact changes fail closed. Existing native identity and authenticated original artifact staging use the canonical preparation path, which can itself execute the Host builder. The later explicit Host call may only reuse that same-run output. Host execution is attributed to its actual origin stage on system Darwin Node24.5.0 (matching the embedded version), with packed JITless smoke; this is not an iOS embedded-binary execution claim. CycloneDX SBOMs, exact source context, actual metadata and artifact hashes are retained. This is Host proof, not an iOS app/UI pass or native binary rebuild.

`failure-demo` deliberately fails the real GitHub acceptance job. It is a negative demonstration, never a product test pass. `candidate` executes the actual affected tests. `check-upstream-merge-gate.mjs` authenticates current-head GitHub checks and a digest-verified workflow receipt. No receipt, failed/stale check, unknown source impact or missing branch protection blocks eligibility. The checker never calls a merge API. Previous passes can only be reused through the existing authenticated native identity closure; Host tests execute for the new graph.

## Activation and rollback

Automerge is disabled in bot configuration and was disabled in repository settings at inspection. The default branch had no protection. Therefore this implementation does not claim server-enforced protection against a human bypass. Enabling repository protections or Actions PR creation must be coordinated with the manager; a blocked bot action remains BLOCKED rather than a fabricated update success. Repository configuration stays unchanged by these tools.

Rollback restores the isolated parent manifest bytes and rebuilds the previous Host archive while retaining the original native artifact pins. It does not mutate sessions, storage, user Skills or permissions. Demo branches/PRs remain unmerged. Broad native mode creates candidate artifacts only (`publish_release=false`, TestFlight off).

## Evidence state before live candidate

EXECUTED_PASS: 23 focused updater/policy tests; strict actual Renovate 44.239.1 configuration validation; real read-only repository extraction/lookup on Node 24.22.1. Canonical runtime dependency hash remained unchanged after the pure-function refactor. Candidate/failure CI and rollback proof are pending; no full acceptance is claimed here.

The updater workflow is not registered on default main (actual dispatch404). Until integration, the already-registered manual `validate-app-split.yml` accepts an explicit upstream operation and calls the same updater workflow with native MiniApps jobs skipped. This adds no automatic trigger. Renovate Host proposals are synchronized through the existing updater using isolated temporary JSON files and a non-force Git ref update; candidate code is never checked out or executed by synchronization.

First candidate run 43754245990 at ea969bee passed 149/150 Host tests (one intentional skip), packed JITless smoke and unchanged native artifact authentication, then failed in the new SBOM step because the original Host preparation installs in a temporary work directory and removes it. No accepted receipt or retained Host artifact existed; this run is FAILED, not green acceptance. The correction generates SBOM from the lock alone and preserves the completed Host artifact independently of subsequent proof steps. A fresh complete receipt/archive is required because the original artifact proof is missing.

## Skills consumer handoff boundary

OPENCLAW-03 owns the real source/dependency audit, reproducible extractor/build and parity/JITless behavior. Its current Asana assignment states that a runnable isolated subset is unproven. UPSTREAM-01 therefore monitors the original source commit; it does not substitute a copied eligibility implementation, another Node authority, or a fabricated runnable package. Before promoting a new OpenClaw digest, that owner must provide the exact upstream tree/commit, entrypoints and dependency closure, source/archive SHA-256, retained original licenses and SBOM, extractor/build/toolchain identity, generated artifact SHA-256 and actual JITless/parity results. Swift↔Node DTO and permission ownership remain with existing Runtime contracts. If no runnable subset exists, the owner's evidence-based ADR is required; a source-monitor PR alone is not acceptance.

YAMS-02 and AST-04 own their canonical Swift manifests, source resolution and Apple tests. Add their real package paths to inventory/consumer acceptance only after source handoff; do not fabricate or edit their future manifests from this branch. Native/Swift digest proposals stay manual and unmerged until those consumer gates pass. Repository required-check activation and default-branch workflow integration are manager integration gates.

Real read-only Renovate extraction at 8b25e148 detected OpenClaw main advancing from 6341f93c9c565364ea86b417f21ffde4519b51b7 to aaee9202455e7af006778710cf166e953c054aa7. This is a real upstream digest drift proposal, not an applied library update or parity pass. The other three monitored source refs were unchanged. Original source-manager results and raw-log identity are retained under `docs/ci/evidence/upstream-20261115/actual-upstream-extraction.json`. The private SDK and Swift syntax compiler were actually reported disabled. Source extraction also revealed that the Swift NativeScript wrapper needs the same manual coupled-runtime exclusion as its build scripts; its package path is now explicitly excluded from independent updates.

## Actual SwiftPM update demonstration

The manager authorized a thin, unmerged validation branch containing the exact HanlinSkillFormat implementation/tests from owner commit 485933ba56952b4aef1363b88e5b4bc33bb2b94c. Only its test manifest changes from the owner's revision form to exact6.2.1, with a real SwiftPM-resolved original deaf82e867fa2cbd3cd865978b079bfcf384ac28 baseline. This is not a production downgrade or a claim of manifest byte identity. The same Renovate proposes exact6.2.2/a27...; the Apple lane builds/tests both real source graphs with forced-resolved versions, rejects unexpected source/test/manifest/lock changes, validates original tags including bounded annotated-tag peeling, actual checkout SHA and MIT license, and retains source SBOM and raw logs. Swift-only demonstration does not claim iOS app/simulator acceptance.

Reusable owner command: `python3 Scripts/Runtime/verify-swiftpm-pin.py Packages/HanlinSkillFormat 6.2.2 jpsim/Yams a27b21e0c81c5bf42049b897a62aaf387e80f279`. It validates the committed exact tag and resolved source/version/revision, then compares the actual upstream peeled tag commit; it never resolves/builds. Owner CI must separately run the real resolver/build/tests with forced resolved versions and its existing license/consumer gates. Revision-only manifests fail this release-update validator.

Node acceptance: actual green run43754712044 at77a225a5, baseline8b25e148, validationPassed:true andmergeEligible:false. Proof artifact14177409001 digest52b6dbf3988de43ac149077772d11e5b0b314bcade80230a1d3bc353f6047df7 authenticated against downloaded ZIP. Separate Host artifact14177109938 digest132509366eef94b89c10bce92bd85bc514cc3962acec344cd7611b2133cbd6a5; inner packed Host SHAde786941c6340de0ab9c6771181051954cb5120beb5af75e789a8ce61bba4b5a. Native artifact reused with its original provenance. Source/candidate snapshots are frozen per run, not relabeled to a newer baseline.

SwiftPM acceptance: real Renovate PR7 at9d5241766fea76830b5084f771ccdec98d57f6bb, baseline2b7f4a5490a7939c87f17939b883976146266bf0. Run43755952261 passed in2m15 on actual AppleSwift6.4.0.34.1/macOS27.0.1 arm64. Both the old Yams6.2.1 and candidate6.2.2 graphs actually resolved, compiled and executed20 SwiftTesting cases; no iOS26/27/app job was dispatched. Original owner Apple proofs were not reused because this new exact-release/forced-resolution harness and its compiler/environment closure were not authenticated as identical. NativeCYaml is built from the exact corresponding Yams tree. Artifact14178620163 digest68d5d0bb2c853fac90b8f8dd77f2fe8d29ef762d8ca7616f840d4c49ffac33d1 was downloaded and authenticated, including actual head-bound check and referenced workflow SHA. Original MIT license hashes match. Rollback actually restored both manifests byte-for-byte. A local deliberately wrong resolvedSHA was compared against the real untouched upstream tag and rejected with exit1; no remote tag/source was altered.

The original immutable Swift receipt contains an XCTest0 summary while SwiftTesting actually reports20 cases in each retained raw log. Acceptance already required a positive SwiftTesting or XCTest count, so tests truly executed; only the selected display field was wrong. `swiftpm-test-counts.json` records the original raw20 counts; the future receipt now reports the two frameworks separately. This reporting-only correction does not relabel the earlier workflow/source SHA or rerun its passing tests.

Remaining integration gates: import the source/config and owner exact-tag follow-up into the active integration branch; activate the existing scheduled workflow on default main and required GitHub branch checks through the manager; verify Actions PR-creation entitlement with the intended CI credential; connect actual OpenClaw/AST/Yams consumer proofs when their owners publish them. No server-enforced safe automatic merge or completed Skills integration is claimed. Automerge stays disabled and both demonstration PRs remain unmerged.

Semantic pin guard follow-up: the initial pin checker used a lexical exact-declaration match, which alone could accept a commented exact beside an active range/revision. The actual update harness already required the whole manifest to match the trusted owner template except its version form, so the demonstrated two source graphs were unambiguous. The reusable checker now evaluates the trusted manifest with original `swift package dump-package`, verifies exactly one active source-control identity/location and an exact-version requirement in that authoritative model, and retains manifest/resolved/model/toolchain hashes. Repository credentials are removed from the manifest-evaluation child. New commented-exact/active-range and duplicate-active controls supplement source/SHA/revision/annotated-tag cases. This evaluates trusted repository manifests, never user Skill code. A separate manual pin-only Mac run validates these changed semantics without repeating the already-passing20+20 package tests,149 Host cases, or any iOS26/27 obligations.

Final pin-only follow-up: sourcevalidator a123f1f2, combined trusted validation HEAD/workflow f5d8851bda0fac4e30bc86885e1f2260af2c1a3d, run43756710777 passed in33s. ActualMac9semantic controls passed19.414s, including commented exact with activefrom/revision, inactiveexact and duplicateactive declarations. Actualdump-package model confirms exactly6.2.2; manifest/resolved hashes match the frozen PR7 source. Artifact14177814502 digest56094e40017fd2f65df3bce012a3e98b9b38d3f34b038049d55047afaad468c2 authenticated. This is a separate validator proof, not a replacement or relabeling of PR7's20+20test run. The changed CI workflows also triggered34 scoped CI optimization regressions locally: PASS1.704s; intentional adversarial-error output is part of those passing tests.

Reviewable infrastructure PR8 targets frozen99af1a18 (earlier AppSplit work excluded from its diff). PR6 and PR7 remain isolated actual update demonstrations. Remaining integration/branch/CI-credential and actual Skills consumer gates keep UPSTREAM01 open; no main merge, release or distribution occurred.

## Required-check policy follow-up after review99f9d83a

The old checker tested only the upstream job and reduced protection to a boolean. Even the prior strict/upstream-context presence check did not evaluate additional server-required gates. The follow-up now preserves each actual raw GitHub check name, reads the complete classic `contexts`/app-bound `checks` union, verifies that the upstream producer is itself required under its real context, and requires every configured gate to pass at the exact candidate head. Explicit app bindings must match original API app IDs. Missing, stale, duplicate/ambiguous, failed, pending or skipped required checks cannot qualify. Logical known aliases help identify the producer only; they never rename a server context or supply a missing raw check.

The read-only report separates upstream `validationPassed` from `mergeEligible`, and records each configured context/app/matching check ID. Its positive scope is CI policy, not approval of PR reviews/deployments or an executed merge. Additional effective branch rules are fetched: inaccessible/unsupported rules or any additional ruleset require manual review and block eligibility until their full requirements are supported. Required legacy statuses without an unambiguous authenticated check run also remain blocked/unknown. No server settings or merge endpoint is written. Field semantics follow original [GitHub branch protection](https://docs.github.com/en/rest/branches/branch-protection) and [effective branch rules](https://docs.github.com/en/rest/repos/rules) documentation.

Focused follow-up controls cover protected-but-wrong-gate, extra-required failed/pending/skipped, a correct multi-app protected set, raw prefix mismatch, app bindings, checks-only and legacy contexts, malformed/duplicate configuration, stale extra-gate head, optional non-required failures, unknown/additional rulesets, and rejection of a caller-supplied protection boolean. Only affected policy controls execute; original Node/SwiftPM/negative/rollback proofs retain their original source/base/head/workflow identities. No149Host or20+20package tests are repeated for this helper-only change. The newer owner parser21 source remains outside the frozen485933ba demonstration and needs its own owner acceptance.

Policy follow-up source2dec3a60aed3116b8865d337b687df99beea9e7d:32 affected portable policy controls EXECUTED_PASS236.3772ms with exact Node filter `merge|only complete`; the6 unrelated updater/hash/impact controls were not repeated. A separate read-only live API/receipt check retained PR6 head77a225a5/base8b25e148 and original proof43754712044, returnedvalidationPassed:true/mergeEligible:false/exit1, kept rawprefixed check names and APIapp IDs, and observed effective rules=[] with no classic protection. No branch/repository settings, refs, merge endpoint or CI run changed in that check. Original acceptance artifacts were reauthenticated, not re-executed or relabeled. Evidence: merge-policy-followup-tests.log, merge-policy-followup-live.json and merge-policy-followup-identity.json.

## Host execution/reuse accounting correction (immutable historical evidence preserved)

Green43754712044/head77a225a5 **did execute**150 cases with149PASS/0FAIL/1SKIP in its `native-origin` stage (44,719.73225ms). The authenticated ZIP14177409001 contains `native-origin.log`: `prepare-runtime-core.sh` calls `runtime_host_archive.py sync`, whose canonical builder invokes `prepare-runtime-host.sh` and `npm test`. The packed JITless probe passes there, followed by the Prepared archiveSHAde786941.... The later `host.log` contains only the reuse line: that stage is **REUSED_VERIFIED_PASS for the same-run archive/input verification**, with0 fresh tests. The original schema1 receipt's unqualified `executed` field obscured this attribution and could falsely label an entirely cached future run; it is preserved byte-for-byte, with a separate `host-origin-derived-accounting.json` correction.

Prior run43754245990 at head ea969bee independently executed149/0/1 in its own `native-origin` stage, produced a different archive0730ae26..., then the overall run FAILED after the later reuse when SBOM failed. It did not supply the green execution origin. Full ea969bee→77a225a5 range audit found133 canonical fingerprinted source/test/fixture/build inputs unchanged; native preparation commands and Node setup unchanged, only4 unrelated-to-Host-test paths changed. The source closure, exact per-file hashes, toolchain commands and environment derivation are in `host-origin-source-closure.json`. No cross-run pass reuse is claimed: distinct runner/token/runtime data and unretained complete historical environment snapshots prevent such a claim.

Both original runs used actual Darwin arm64 systemNode24.5.0/npm11.5.1 from the same actions Node build; preflight records macOS27.0.1/Xcode27.1. The original opaque sourceInputsHash includes full process.versions/platform/arch, but schema1 did not separately serialize full Node/Python/git/environment snapshots. Native-origin had GH_TOKEN present (masked in original job logs); the later explicit Host step lacked that assignment but did not execute149. Therefore **repository-credential-free Host test execution is NOT_RUN/NOT_PROVEN** for this historical green. Native Node/Python binaries remain original authenticated reuse, not rebuilt.

Host artifact14177109938 outerdigest132509366e... and both ZIP CRCs were independently checked; its inner archive is exactlyde786941... and contains semver7.8.6. Green native-origin Prepared hash, Host metadata, inner payload and source context agree. The failed artifact14178031532 digest67333d... authenticates its earlier log, not a retained failed-run Host payload. Original artifact contents/status/receipt were never rewritten. Raw original logs and original job logs plus artifact/API/source identities are retained with the derived accounting.

Future receipt schema2 captures stage run/head/attempt/job, full Node fingerprint, canonical source-input hash, toolchain versions, non-secret input hashes and credential-presence flags. It requires a current-run fresh test/probe log matching actual archive and inputs. A late-stage reuse is linked to that real origin and reported separately. Cache booleans, metadata.tests or a reuse message alone produceUNKNOWN/NOT_RUN and nonzero receipt generation. Cross-run cache reuse remains unsupported without a separate authenticated original proof and complete unchanged-input closure. The consumer re-reads bounded raw logs/captures from the digest-verified ZIP and recomputes accounting rather than trusting an accepted flag. A legacy schema1 receipt is audit evidence, not an automatic schema2 consumer pass. Previous schema1 policy snapshots remain historical; this stricter generic contract does not fabricate a replacement receipt or erase the authentic original149 executions.

No Host149, SwiftPM20+20 or native/iOS CI was executed for this accounting correction. Focused controls cover actual-stage execution, same-run verified reuse, unknown cache-only metadata, wrong run/head/attempt/input/toolchain/hash, ambiguous origin, missing environment/direct capture, probe/count mismatch, ledger tampering and the real authenticated historical log. ZIP bounds/duplicates/schema controls and affected CI optimization regressions are scoped validation. No canonical Host business JS, native preparation implementation, permissions, external release or repository settings were changed.

Accounting correction validation:18 focused Node accounting controls passed521.1942ms,7 bounded ZIP-reader controls passed3.180s,33 affected policy controls passed1,167.131ms, and34 affected CI optimization regressions passed1.537s. The new capture/receipt schema2 pipeline itself has not been dispatched; no new149-case or native/SwiftPM run is claimed for it. This validates metadata classification and fail-closed consumer behavior, not a new full-CI pass.

A read-only live audit using code4b34f3e3590a0b6961fa1d120d9356d9dc67f45b reauthenticated original run43754712044 and returned `consumerAccounting.status=UNKNOWN`, validationPassed=false/mergeEligible=false/exit1 under the new generic schema2 contract, because the immutable old schema1 artifact has no stage captures. This is an accounting-contract limit, not a failed historical Host test. Its actual native-origin149PASS/0FAIL/1SKIP remains separately authenticated in the correction above. The old2dec3a60 policy report is retained as an old-contract snapshot. No artifact was modified, no schema2 legacy receipt was manufactured, and no149-test rerun was requested. Evidence: host-accounting-legacy-contract-live.json and host-accounting-legacy-contract-identity.json.

## SwiptermKit source monitoring — 8 December 2026

The original Renovate source registry now includes
`https://github.com/swipt-automation/SwiptermKit`. The existing Git-ref
manager watches `main` against its recorded immutable revision. This is a
monitoring input, not a product dependency. No engine, app package, existing
runtime pin, schedule, credential, branch rule or release setting is replaced.

`Scripts/Runtime/UpstreamCandidates/swiptermkit.json` keeps the observed
source revision, release tag/revision, separate binary-tag identity and expected
archive SHA-256/byte counts. It separately records the kernel source and unresolved
rootfs/e2fsprogs provenance. Published binaries, current source and guest images
must not be treated as one verified build merely because their names agree.

Both the existing inventory and `run-upstream-bot.mjs` load this metadata
through `upstream-source-monitor.mjs` before updater execution. The reader
rejects source drift, incomplete archive identity, unsafe paths/symlinks,
unknown gate states and attempted product/automatic/OTA promotion. Its output
always states `MONITOR_ONLY`, `distributionAllowed=false` and
`nativeAcceptanceVerified=false`. Even reported gate passes cannot turn
metadata validation into native or licensing acceptance. The existing
`dependencyImpact` and merge policy continue classifying these changes as
native/unknown and require manual review.

A Renovate digest PR changes the tracking revision; before it can be accepted,
its reviewer must refresh the candidate manifest with the corresponding release,
component provenance and actual evidence. An unchanged manifest fails the source
binding check. No automatic native build/release is dispatched by the Host-only
candidate path. RuntimeDependencies.lock.json remains the accepted native lock
and is not populated with this unaccepted runtime.

Read-only local metadata check:

```bash
node Scripts/Runtime/upstream-source-monitor.mjs
```

Original bot extraction/lookup still requires its pinned
`Scripts/Runtime/DependencyUpdates` tooling and normal authorized credentials.
Missing tooling fails before credential retrieval. A local metadata check is
not an actual Renovate lookup, a created PR, a live CI pass or continuous
maintenance acceptance.

The focused tests exercise malformed metadata, existing merge-policy rejection,
the real original-bot preflight, and update/reverse-apply restoration in an
isolated Git fixture. That fixture proves exact **metadata** rollback only.
Native binary replacement, guest data migration/rollback, source reproducibility,
both app regressions, device measurements and the original protected CI
demonstration remain separate open gates under HANLIN-LINUX-01/07/08. The
original PRO-03 protection-read credential prerequisite remains with its owner.

## Isolated original SwiptermKit source producer (manual operation)

The existing `check-runtime-dependency-updates.yml` workflow accepts the optional
`linux-source-poc` operation on a reviewed non-main branch. It uses two isolated
GitHub-hosted `ubuntu-24.04-arm` matrix jobs for the original guest and kernel
commands, followed by the original native producer on hosted `macos-26`. Each job
has a 60-minute timeout. This operation is excluded from the main dispatcher,
existing upstream acceptance, SwiftPM and RuntimeCore candidate paths. It never
uses the shared `xcode-27` machines. Existing operations retain their routing.

The official producer is pinned to
`swipt-automation/SwiptermKit@05619decd1b7af167232d589cbd9081931d2ad51`, the
source behind `binary.2efe5362f42b`. This is intentionally distinct from the later
package-manifest commit and newer monitored main commit. Go is exactly 1.26.8;
Go module and build caches, GOPATH and the upstream Linux cache directory are
isolated per job/run/attempt. Dependency download and `go mod verify` precede the
unchanged original producer commands. Existing checkout/upload/download action
versions are retained; setup-go@v5 follows the official upstream release recipe
because this Hanlin workflow had no previous Go setup action.

Before the guest producer runs, the wrapper seeds its original cache with the
original e2fsprogs 1.47.4 archive: 7,337,236 bytes and SHA-256
`fd5bf388cbdbe006a3d3b318d983b2948382440acc85a87f1e7d108653e8db0b`.
This pin comes from an independently verified developer signature anchored to
primary key `3AB057B7E78D945C8C5591FBD36F769BC11804F0`. The workflow checks the
archive hash; it does not claim to repeat that GPG signature verification.

The native job accepts exactly these four same-run, same-attempt, same-workflow
and same-source outputs: `build/initramfs.cpio.gz`, `build/vmlinux`,
`build/asm/host.h` and `build/modules.cpio`. It checks each file's size and SHA-256
before staging any input. Missing, failed, altered, symbolic or cross-run inputs
stop the job before the original native command; the upstream producer's
missing-file release-download fallback is not used. No existing input is replaced.

The original Go commands produce the archives. The receipt wrapper only records
identity, bounds and hashes, copies evidence, and preserves corresponding source.
Artifacts retain raw logs, actual toolchain/package versions, the exact original
Kit source archive and notices, the guest dependency archive, the pinned kernel
source archive and GPL notices, and native Go dependency source ZIPs with their
module checksums. Intermediate artifacts are required for the dependent native
job. Artifacts expire after 14 days and must be preserved by the execution owner
before acceptance evidence is considered durable. No release, tag, app package,
RuntimeDependencies lock, credential, permission policy or product pin is written.

A successful producer receipt means `BUILT` from the pinned source with recorded
inputs; it keeps `distributionAllowed`, `productAcceptance` and
`physicalDeviceAcceptance` false. The output ZIP hashes are compared with the
published ZIP hashes without claiming byte reproducibility in advance. Linux
package versions and the hosted Xcode image may differ from the upstream release.
This does not pass licensing, guest boundary, rootfs, physical-device, both-consumer,
update/rollback, performance or production-distribution acceptance.

The execution owner publishes the reviewed workflow branch, verifies its exact
head, and dispatches this existing workflow with operation `linux-source-poc`
and a unique `dispatch_token`. That actual Actions run and its receipts are the
native-source evidence. The portable receipt/routing tests are separate evidence.

### Retained evidence for reported monitor observations

A monitor can report a scoped executed observation without authorizing a product. When a gate reports EXECUTED_PASS or REUSED_VERIFIED_PASS, the original loader now reads its actual retained repository evidence through a bounded stream, rejects missing/oversized/symlink/escaping paths, and verifies SHA-256. A content match does not authenticate an issuer, establish full device acceptance, or authorize distribution. The canonical R5 macOS POC is the first such positive observation; G0, full source correspondence, physical devices, hostile guest boundaries and both consumers remain separate gates.

### Functional execution of freshly built frameworks

The native source job now runs the canonical `linux-poc` harness after its producer
receipt succeeds. It verifies that all six local framework binaries match the new
ZIP archives and that the linker aliases select those exact bytes. The original
upstream Package.swift must still use local Frameworks paths. A new private
consumer package changes only its temporary dependency to that local source path;
the tracked release manifest and Package.resolved remain untouched. The canonical
main.swift and run_poc.py are read from the same immutable Hanlin workflow checkout.

The wrapper reuses the canonical process-group timeout helper: 180 seconds for the
Swift consumer build and 60 seconds for execution with phase `all`. It uses its
own hash-verified Alpine archive, guest image and host-boundary fixtures. A pass
requires all twelve completed functional checks, explicitly disabled/unprepared
JIT, the native macOS kernel, and the eight-process readiness barrier. Missing,
duplicate, failed or incomplete check output cannot pass. The retained
`functional/summary.json` is separate from the source producer's `receipt.json`;
`BUILT` does not imply a functional pass. Raw canonical G0/G1 wording is retained
unchanged, including its generic incomplete-G1 message.

Functional evidence includes the generated consumer manifest, unchanged harness
and its hash, local framework hashes, linked executable hash, rootfs and fixture
inputs, bounded build/runtime logs and JSON receipts, and the raw timing record.
Licensing, physical-device, product and performance acceptance remain false even
when this finite source-built functional POC succeeds. Portable wrapper tests use
explicit mocked fixtures and cannot substitute for that actual hosted execution.

### Bounded complete inventory in sparse checkouts

The original dependency inventory queries Git only for its existing manifest
basenames and the native lock, preserving the original exclusions and ownership
rules. The filename response is capped at 8 MiB and 20,000 eligible index entries.
Each manifest is capped at 16 MiB; logical input bytes and the JSON report are
capped at 128 MiB. These bounds fail explicitly rather than truncating the graph.

Existing working-tree files remain authoritative, including the original updater
manifests before their first commit. Their hashes and index agreement are recorded.
A missing file is read from its exact Git index blob only when Git marks that path
skip-worktree. Sparse reads use one metadata batch and one bounded content batch,
verify each blob identity, and record the object ID and content source. A normal
missing file, conflict, symlink, invalid JSON or exceeded budget fails the inventory.
No files are materialized and no sparse/index configuration is changed. HEAD and
the manifest index are checked again before writing the report; sourceSHA remains
the observed immutable HEAD, while per-row origin and hashes describe actual
working-tree or index content. Native/source-monitor admission stays with its
original validators; a successful inventory is not a native or device test.
