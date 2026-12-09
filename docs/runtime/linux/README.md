# SwiptermKit admission and execution record

This work implements the admission/measurement/maintenance preparation for
[HANLIN-LINUX](https://app.asana.com/0/0/1221274717260888). It does not register
a Linux provider in either shipping application. The MASTER requires G0 and G1
before a production adapter and G6 before TestFlight.

Conversation: `conv-ff770f81be75451e8b0afb40f1d7e7da`.
The original Linux POC remains
[ISH-ARM64-07](https://app.asana.com/0/0/1220546608369952); these results extend
that POC rather than creating another production engine.

## Current execution checkpoint — G4 desktop and source custody

**Nineteen original desktop Host fixtures passed in seven separate commands.** The [first ten](g4-original-node-host-results-20261209/root-review-closure.json) cover Worker lifecycle, real-Host MCP cancellation ordering and actual TypeScript compilation. The [three CLI fixtures](g4-original-node-cli-results-20261209/README.md) cover entry resolution, actual CommonJS argv/cwd/environment with large binary/Unicode input/output, and cancellation with partial output and frozen launch environment. The [two MCP event-stream fixtures](g4-original-mcp-event-stream-results-20261209/review.json) assert natural HTTP EOF when Stop overlaps spool removal and preservation of older spool output before the next same-Worker-batch frame. The [two Fetch fixtures](g4-original-fetch-results-20261209/review.json) cover actual transport selection and the original JITless probe's request, stream, clone, redirect, gzip, multipart and abort contracts. Its eleven child assertions are within the second test, not extra independent test outcomes. The [two Workspace I/O fixtures](g4-original-workspace-io-results-20261209/workspace-io-result-review.json) cover named fs and fs/promises imports, relative copy/rename destinations and native realpath inside the execution workspace. All five independent retained-result reviews are closed. The162 staged source inputs and installed lock remain bound by the original executed controller; prior commands were not replayed.

| Original group | Actual passes | Command seconds | Guard samples |
| --- | ---: | ---: | ---: |
| Worker lifecycle | 3 | 1.665870834 | 2 |
| MCP ordering | 5 | 1.206906833 | 1 |
| TypeScript | 2 | 0.796384708 | 1 |
| CLI | 3 | 1.371187333 | 1 |
| MCP event-stream lifetime | 2 | 1.490823042 | 2 |
| Fetch compatibility and original JITless probe | 2 | 0.498877959 | 1 |
| Workspace filesystem operations | 2 | 0.325766333 | 1 |

These are individual functional observations on authenticated **desktop Node24.22.1** while the Host declares **24.5.0**. They do not establish exact-version desktop, embedded NodeMobile, SwiftBroker, both-app, device or fullG4 acceptance. Sparse samples are not peak memory, CPU/energy, fair performance comparison or exhaustive descendant clearance. Original first-attempt failure and pending records remain unchanged; additive closures state the final scoped outcomes. All12 raw Workspace I/O receipts remain private. Its one sample covers the qualified leader and one matching known direct child, with111,476,736 sampled aggregate RSS bytes and36,864 owned allocated bytes; it establishes no peak, complete descendant census or fresh process-absence result. The original STARTED intent is unchanged, and a separate final operation records success. Its source-time3717 qualification remains historical; root separately bound the unchanged full Hosttree at724d before execution. All12 raw Fetch operation receipts also remain private. Its one resource sample binds the leader, test worker and original JITless probe; it is not a peak, complete process census or separately saved final absence table. The successful probe JSON was parsed by the original test but was not separately retained. All12 raw event-stream operation receipts and earlier token-bearing MCP records remain private; published event-stream results are explicit projections. The two guard samples captured only the test-runner leader. Original fixture child-exit diagnostics record two closed, non-forced SIGTERM exits, without arbitrary-descendant or host-wide clearance.

**Referenced source custody is204 of266 literal checksum rows, leaving62 unresolved.** The [53 additional original local source records](remaining53-local-results-20261209/root-intake.json) have seven actual serial collection receipts and a [closed independent result review](remaining53-local-results-20261209/result-review/remaining53-result-review.json). All53 saved API responses, decoded source bytes, Git identities and original recipeSHA512 values agree. The293 original capture payloads bind119,029 decoded bytes and185,446 API-response bytes, with53 HTTP200 responses and no retry or alternate request. The safe result retains286 exact source/API capture files, seven matching outer-status projections and28 canonical reference rows; all42 raw outer process/argument/environment/terminal records and the private retention reader remain excluded. The GCC30+15 selections are disjoint and count their shared excluded archive once. The additive custody chain is97→106→114→117→148→201→202→204; every earlier snapshot remains unchanged. The [one original Node template](nodejs-template-results-20261209/root-intake.json) adds one independently reviewed row: one HTTP200 response,208 decoded bytes and717 API-response bytes, with exact Git/API/recipeSHA512 correspondence. Its nine original capture payloads were verified; seven exact public source/API texts are retained, source/specification use canonical references, and the campaign marker plus six raw outer records stay private. The prior15 Node inputs are not recounted and its source archive remains uncollected. The32 uncollected archive hints and15 excluded declarations in this seven-profile cohort remain explicit. These literal custody rows do not establish complete corresponding source, notices, build equivalence or legal/security approval.

[Official metadata at05:04:39–42 UTC](current-candidate-0504-20261209/README.md) confirms unchanged latest Kit0804, package12384d7, producer3e36254 and advertised asset identities/digests. The original six metadata GETs and separate names-only inventory ran once. Fourteen distinct repository names were observed; the original protection-read and Renovate names remain absent in that repository-scoped inventory. No secret value, inherited/effective permission, signature or new artifact-body verification is claimed. The independent retained-record review is closed; raw API/PR/name/job records remain private. Earlier02:11 observations and source-time pending labels remain unchanged.

[The saved04:29 owner-ref stop,04:31 source reconciliation and04:34 publication](publication-3c4-20261209/publication-closure.json) record MiniApps724dfc83, Apple4ddb6e7d and releasea1fd228f. The first freshness audit failed before publication and remains preserved. The separate original reconciliation established the unchanged maintained Hosttree68c3114d and selected fixture/workflow bytes; it did not rerun or transfer runtime acceptance. The distinct normal fast-forward and exact draft-PR48 readback closed at3c4e2c73. That publication covered201 source rows and17 desktop cases only; later accepted Workspace I/O and Node1 are separate. These saved observations do not replace the fresh audit required for the next publication. The [saved Simulator owner-report assessment](simulator-owner-saved-assessment-20261209/README.md) contains no device class, readiness evidence or followable correction and does not change R5's block.

**G0/G1/G6 and downstream production gates remain open.** R5 still failed its readiness deadline before target build/XCTest; no R6 ran. The existing1934-manifest-plus-lock inventory and historical183 CI controls retain their original scopes; publication checks selected input identities and the39 consumed CI files. The23 distinct source/evidence objects retain verified copies on both Macs,2,306,591,021 payload bytes per set; cloud403 remains unresolved. Existing engines, release branches, provider registrations and shipping pins are preserved. The [single Node.js template actual result](nodejs-template-results-20261209/root-intake.json) is independently reviewed and accepted for source custody. The fixed association retains all17 original checksum records; one new template is counted,15 prior inputs stay counted once, and the archive is still uncollected. Historical source-time pending/authorization labels remain unchanged.

The [fresh two-Mac device availability observations](device-readiness-refresh-20261209/README.md) at04:26 UTC succeeded: Mac1 lists17 simulated entries and1 connected simulated tunnel; Mac2 lists26 and9. Both list zero physical and zero unknown-reality rows. The independent saved-result comparison is closed. These point-in-time observations do not establish absence outside the tool view or physical trust/unlock/execution readiness. Raw device identifiers, environment values and stdout remain private; the earlier22:34 observations remain historical.

The [two original Netbase raw-text results](netbase-raw-text-results-20261209/root-intake.json) are independently reviewed and accepted. Each original profile made one HTTP200 request, serially, for protocols/services; the exact3,144 and12,813 received bytes match the retained recipeSHA512, with strict UTF-8/no-NUL validation and no normalization, archive parsing, execution, retry or redirect. Twelve prior baselayout files plus these two new aliases cover14 literal checksum rows; no prior row or separate Node template is recounted. The named v6.4 ref remains unauthenticated as an immutable upstream commit, and no signature is claimed. The13-file safe result and eight-file independent peer retain exact payloads and explicit projections; raw headers, markers, PID/arguments/environment/jobs and reader records remain private. Historical source-time201 and pending labels are unchanged; root's separate acceptance advances202 to204, leaving62 unresolved.

The [original Alpine key18 source and outer preparation](alpine-key18-source-20261209/root-intake.json) are independently reviewed and canonically retained. The fixed18-entry architecture table, sole exact source-append loop, whole checksum universe and installed alpine-keys2.6-r0/aarch64 identity are bound without shell evaluation. The operative validator requires ordered-list equality, which the retained ledger satisfies; an additive peer erratum corrects two weaker metadata descriptions without changing frozen source or guards. This is source preparation only: no key body, key import, trust-store mutation, signature operation or new custody is accepted. A separate fresh root authorization must precede the original bounded18-request operation.

## Historical execution checkpoint — R5 cohort (00:43 UTC)

The current0804 Simulator campaign remains **unaccepted**. [R5 and its independent result review](simulator-0804-attempt-r5-20261209/REVIEW-CLOSED.md) admitted the three original Git caches, resolved the exact package with the original SwiftPM sandbox enabled, generated the lock and admitted both original Simulator slices. It then reached its readiness deadline after **240.131416583 seconds**, before target build or XCTest. Wrapper exit0 carried controller exit1. The30 unchanged input records,18 command-stream pairs,3+185 resource rows,39 device-allocation observations and owned shutdown are retained. Its observer closed with no reason/error row; this does not establish Simulator acceptance.

The [saved R3/R4/R5 diagnosis](simulator-r3-r5-readiness-diagnosis-20261209/README.md) distinguishes R3's120-second and R5's240-second readiness deadlines from R4's earlier device-measurement callback error. R3 and R5 last reported nonterminal Data Migration/AddressBookLegacy.migrator; that label and a Booted device state do not prove readiness or the underlying cause. R4's earlier recovered process-observation timeout is retained separately from its stopping callback exception. No further attempt, timeout increase or causal repair is inferred. Historical raw failures and initial intake statuses remain unchanged.

The [four original archive collections](ordinary-gzip-source-results-20261209/README.md) for libidn2, mpdecimal, bzip2 and ncurses each made one HTTP200 request, with no retry, and passed original recipeSHA512 and bounded gzip/member checks. Their7,190,247 archive bytes contain3,189 logical members and3,191 physical headers;17 retained notice files total110,374 bytes. Independent review closes result consistency within that scope. Additive custody is now **97 of266 lexical checksum rows**, leaving169 without referenced custody; the original76-row snapshot remains unchanged. Seven other recipe inputs in this four-package batch remain excluded. Nine initial local recipe inputs for bzip2(6), ncurses(1) and readline(2) are source-only prepared elsewhere and under review; no new collection is claimed, and three appended readline patch rows remain excluded. Source was not compiled and patches were not applied by these collection units.

One [fresh original inventory and unchanged independent Git-parity verifier](r5-cohort-original-inventory-20261209/README.md) passed at82b485c3: **1,934 manifests plus the native lock**, including genuine R1-R5 package/lock paths, zero working-tree overrides and1,884 sparse Git blob reads. Historical1,932 and1,925 reports remain intact. The earlier hosted183 passing controls are reused only for their [39 unchanged consumed files](r5-cohort-publication-20261209/ci183-scoped-reuse.json); they do not establish R3/R4/R5 native coverage.

[Source ownership observed at00:33 UTC](freshness-publication-r5-20261209/README.md) found MiniApps7b71827e, Apple leaf4ddb6e7d and release integrationa1fd228f unchanged since the prior checkpoint. Eight maintained contracts and five protected root product scopes remain equal; no exact ownership overlap was found. Three owned candidate-0804 dispatcher paths changed in this root increment, so no documentation-only or whole-runtime-tree equality is claimed. The known four NodeHost differences remain explicit. [Official metadata captured at00:19:42 UTC](current-candidate-gates-r5-20261209/README.md) confirms unchanged Kit0804 package, producer and assets. The separate repository secret-name observation returned14 of14 names and found the protection-read and Renovate credential names absent. No secret values, inherited credentials or effective workflow permission were inferred.

**Twenty-three distinct source/evidence objects** have verified private copies on both Macs, totaling2,306,591,021 payload bytes per full replica set. The [four new transfers](archive-four-source-replicas-20261209/README.md) each bound source identity before and after transfer to the destination hash. Cloud quota403 remains unresolved. Latest physical-device observations remain the [22:34 listings](device-readiness-late-20261208/README.md): zero physical/unknown-reality rows; trust/unlock readiness was not observed. G0/G1/G6 and downstream product/distribution gates remain open.

## Historical source and ownership checkpoint — 20:26–20:35 UTC

The [20:26–20:35 UTC source and ownership checkpoint](freshness-publication-20261208/README.md) revalidated App160 at
`b597867b63772a6bf8e691348466bafaf7fbe5b6`, MiniApps at
`289b78e94283d254d5403b5d3ed9c2db8f4f4010`, the Apple leaf at
`4ddb6e7da458f265681043c8bdaeb6c837de94fd` and the other release integration at
`a1fd228fa409348940cc2ce3d6c700127e7c2f4a`. Official Kit0804 and its source producer remain unchanged.

At that historical checkpoint, the MiniApps delta added19 evidence files with no product source change or exact overlap with this lane. All eight inspected original contract objects agree across the maintained owner heads. Our integration intentionally changes three POC/tooling contract objects and preserves five original contracts and all five protected product scopes; the additions assessed at that historical checkpoint were documentation only. The current cohort also contains the owned candidate0804 source described above. Four already known MiniApps NodeHost differences remain explicitly outside a whole-host equivalence claim. Earlier source-identity checkpoints remain historical records.

The active application release belongs to
`conv-8c41bf36fbf9486abf72060e38d617e3`. This work uses isolated Mac1
worktrees; it does not move its release branches, modify its caches, select
its simulator, rebuild its original runtimes or replace its signing inputs.

| Execution owner | Scope |
| --- | --- |
| `/root/upstream_gate` | Official source, artifact/rootfs provenance, standalone native POC |
| `/root/quality_upstream` | Original inventory/maintenance, Node coexistence and independent source-continuation review |
| `/root/mac2_inventory` | Original benchmark intake, license evidence and candidate-receipt compatibility |
| `/root` | Source reconciliation, acceptance record, integration and handoff |

## Executed results and remaining acceptance

The following table preserves the historical execution and source observations through 2026-12-08 at20:35 UTC; the current R4 cohort is described above. It remains an internal admission tranche: G0/G1 have not passed and neither shipping application has a Linux provider registered.

| Work | Observed result | Evidence and limit |
| --- | --- | --- |
| Original 0801 native R5 | Eleven functional checks plus completion PASS | [Original summary](../../../Scripts/Runtime/linux-poc/evidence/20261208/native/native-poc-summary.json); JIT disabled, eight ready-barrier workers, PTY/exit7, files, controlled mounts, loopback, cancellation and lifecycle |
| Original 0801 Simulator | One actual XCTest PASS, zero failures, eleven functional rows | [Simulator report](simulator-poc-20261208.md); real IOSSIMULATOR binary/ad-hoc signature; earlier failures retained |
| Original 0801 source chain | CI2 guest/kernel/native BUILT; rebuilt consumer twelve records PASS | [Source comparison](source-build-20261208.md); three kernel outputs byte-identical; non-DWARF framework sections and relocations match, whole Apple archives differ |
| Source-input closure continuation | Original0801 local native producer and rebuilt consumer twelve checks PASS; actual executable and source/tool inputs retained | [Local execution](upstream-gate-source-native-20261208.md); CI3 hosted job remains failed with zero steps. LocalXcode27 output has non-DWARF differences and a LIMITED comparison, not binary equivalence |
| Actual 0801 bounded soak | 1,800.021897 seconds, 590 cycles, 1,375 workers and 590 ready-before-kill cancellations; no failed result rows | [Soak report](upstream-gate-native-soak-20261208.md); all 1,182 native RSS observations and 330 host samples retained; RSS increased 66.5 MiB, so no leak-free claim |
| Exact 0802 native candidate | Twelve passed records, actual executable and all 45 consumed files/symlinks qualified | [Candidate execution](upstream-gate-candidate-0802-20261208.md); exact package9b6bfa2/producer7a52, disabled/unprepared JIT, no borrowed 0801 receipt |
| Exact published0804 candidate | Twelve actual canonical checks PASS; all45 consumed files/symlinks qualified | [Canonical receipt and rehearsal](rollback-20261208/README.md); package12384d7, producer3e36254, original manifests, JIT disabled |
| Original update and rollback APIs | Nineteen fixture rows PASS across0801→0804→0801; four total boots including the canonical check | [Exact data proof](rollback-20261208/README.md); UTF-8/binary bytes, modes, ownership, symlink, one update and separate offline prior-snapshot restore; no arbitrary app-data/crash-recovery acceptance |
| Exact0804 source campaign | Both original Linux producers SUCCESS; one explicit local original producer and rebuilt consumer12/12 PASS | [Local execution and retained binary](source-native-0804-20261208/README.md); hosted [run48077466209](https://github.com/davidpovarsky/hanlin-ai/actions/runs/48077466209) remains FAILURE/zero Apple steps. Local comparison LIMITED with non-DWARF changes; no byte or semantic equivalence |
| Original Node + 0802 in one Simulator process | Fourteen passed checks, four signal observations and one input identity row, same PID43324 | [Coexistence report](coexistence-20261208/README.md); unchanged NodeMobile24.5.0/NodeRunner/original Host, bidirectional cancellation and continuing peers; CPython/full products not accepted |
| Original0804 pairing inspector | One actual test binary execution:12 groups and82 subtests PASS; all six consumed module trees match authenticated ZIPs and original go.sum | [Scoped behavior and provenance](inspector-0804-20261208/README.md); raw wrapper and two offline module-verifier failures remain FAILED; no handler-port/Swift-option/network-device/full-security acceptance |
| Same-Mac2 paired reference | Seventy unique invocations, five warmups and thirty timed samples per engine; output checks PASS | [Paired report](benchmark-host-paired.md); contested host and outlier preserved; no general performance or automatic-routing admission |
| Original iSH CLI reference | Seven of eight functional checks PASS; nonzero guest-exit propagation FAILED | [Comparator report](benchmark-ish-comparator.md); does not establish embedded iSH API behavior |
| Source licenses | Root24 inventories and four additional exact source versions authenticated and reviewed within documented scope | [Root review](go-license-review-20261208.md), [additional review](go-additional-license-review-20261208/README.md); complete ZIPs stay private, combined distribution obligations remain open |
| Go security | Earlier binary0804 scan:16 IDs/11 symbol-level. Separate original-source scan:17 IDs,11 with conservative Go library call traces | [Binary scan](security-candidate-0804-20261208/README.md), [source analysis](security-source-0804-20261208/README.md);383 function-trace events,2 package-only and4 module-only IDs; no full-product reachability, exploit or security clearance |
| Original source monitor | Earlier120 controls PASS; one current loader execution verifies actual0804 release/producer/assets and12 checks | [Current0804 binding](monitor-candidate-binding-0804-20261208/README.md); previous0802 manifest preserved byte-for-byte, immutable summaries unchanged, all full-admission flags false |
| Existing benchmark and inventory tools | Fifty-seven unique benchmark controls, ten inventory controls and fifteen original-dispatcher controls PASS | Required empty/malformed samples fail; unrelated unselected performance reports remain non-accepting and do not block releases |
| Original complete inventory | Actual1,925 manifests plus native lock; independent Git parity PASS | [Exact execution and report](final-original-inventory-20261208/README.md), source c164f23c; historical1,888 count retained separately |
| Actual R6 APK inventory | 56 installed packages,16 rootfs/40 downloaded;22 verbatim license expressions and137 dependency declarations | [Independent reviewed projection](apk-runtime-sbom-20261208/README.md); complete corresponding-source and distribution acceptance remain open |
| Original Renovate extraction | Actual extraction discovered all five sources | Protected activation credentials remain absent; scoped internal data rehearsal passed, full product update-PR/regression/migration acceptance remains open |
| Physical iPhone/iPad | No physical device execution; last inventories found zero attached physical devices | Simulator devices are excluded; no device or TestFlight acceptance |

The new 0802 tag was observed at two distinct commit objects with different binary checksums. Its current package and downloaded artifacts were independently authenticated. The original monitor rejects old-release evidence and now explicitly understands the actual candidate receipt schema. The successful native observation does not satisfy the candidate's source-to-binary, complete security, physical-device or distribution gates. [Refresh audit](upstream-gate-refresh-20261208.md).

Node initialization changed the observed handlers for six signals. Those registrations then remained unchanged through guest boot and shutdown. The experiment did not test process-global signal delivery or handler chaining, and its initial snapshot is after framework load. It therefore demonstrates scoped functional coexistence, not complete signal compatibility. The original CPython Apple callback requires the original Swift runtime/application graph; no substitute callback was invented. [Exact feasibility evidence](coexistence-20261208/FEASIBILITY.md).

CI2 did not retain the original Arm AARCHMRS input, all distinct bootstrap source versions or the successful executable bytes. Corrective controls address those gaps, but CI3's hosted Apple job ran no native steps because no runner was acquired. Its authenticated Linux containers and outputs are preserved for an explicit local continuation of the same immutable 0801 producer. That local continuation completed74.169 seconds, including the original44.094-second producer and2.951-second twelve-check functional run. It retained all24root and4bootstrap source entries, all6Arm tables and the exact successful executable. Independent byte checks bind installed tools and source ZIPs to the earlier license inventory. The localXcode27 comparison has actual text/relocation differences and an incomplete section-layout comparison; it is not equivalent to the CI2 comparison. See [actual source/license binding](go-local-ci3-license-binding-20261208/README.md). The closed summary has one human-readable tag-format typo, corrected in an [additive erratum](source-native-20261208-erratum/README.md) without changing its original bytes.

The paired host medians/p95 were 748.747/944.040 ms for iSH and 1004.475/1188.846 ms for SwiptermKit. An 11.154580-second Swipterm sample remains included. Host load ranged 11.53–28.30, and energy/thermal data were unavailable for that campaign. The measurements include different original startup paths and cannot justify general engine selection. Five later shared-Mac1 CPU-power/thermal samples are retained separately; they are neither engine-attributed energy nor physical-device measurements. The 1,052-obligation device matrix remains incomplete.

The [Alpine assessment](rootfs-security-20261208.md) and [BusyBox source disposition](busybox-disposition-20261208/README.md) retain three exact-package potential tracker records. CVE-2026-38754 has authenticated backport evidence. The referenced CVE-2026-38753 AWK repair is absent from the reconstructed package source; a referenced recursion repair is also absent, while its mapping to CVE-2026-38755 remains unresolved. No binary exploit/reproduction or rootfs security clearance is claimed. The [Wintun review](wintun-scope-20261208/README.md) distinguishes Windows-only source selection from all-slice binary proof and complete-ZIP redistribution rights.

Canonical native, Simulator, CI1 and CI2 closed archives were encrypted/offloaded and explicitly restored with matching hashes. The new root-owned sequential batch also verified offload and explicit restore of the0801 soak and published0802 candidate. Its third copy, the Node coexistence archive, returned the same shared-OAuth API quota403, so the batch stopped before attempting local-source and0804-rollback archives. All five source hashes remain intact and local; neither an incomplete upload nor local closure is counted as remote retention. The quota does not establish available storage. [Exact batch receipts and retained failures](archive-coordination-20261208/README.md).


## Original VMM and archive recovery checkpoint

The original published0804 VMM path now has one real Release build and one JIT-disabled execution with **12/12 functional checks passed**. Its signed Alpine kernel/rootfs inputs, actual executable and original SDK builder path are bound to raw receipts. Actual link-map/nm/otool evidence excludes the separate native-kernel product and accessor for this consumer; common native-support code and all licensing obligations remain explicitly outside that absence claim. The single1.29057-second boot is a feasibility observation, not a comparison. [Executed result and exact limits](vmm-0804-20261208/RESULT.md).

The source-reviewed original pairing option fixture executed once as job214f584e0309 at16:06–16:07UTC: one consumer build, two fresh option processes and all eight endpoint checks passed. The two blocked boundary-port cases recorded explicit read-reset diagnostics; positive lower-port/unrelated controls transferred exact bytes. Timeout cannot qualify as a block. The executed binary, source/input identities, endpoint captures and cleanup are closed with an independent result review; full security, device and product acceptance remain open. [Actual result and limits](pairing-integration-0804-20261208/README.md).

The exact0804 native/VMM campaign executed once at16:50–16:53UTC: **70 independent invocations passed**, five warmups and30timed observations per route with alternating pair order and a fresh root each time. The original collector accepted descriptive host measurements only. Median external lifetime was1042.42ms native and2119.28ms VMM; median kernel-reported peakRSS was171.66/842.40MiB. The original kernels differ (6.12.120-swipterm versus7.3.8-0-virt); energy/thermal are unavailable, comparisons remain empty and routing eligibility false. The reused native binary's historical harness label remains raw and is externally bound to the actual0804 inputs. Summary SHA256 d63104abb76b059592f42932668240229c74ae38296287ac5fd2b6fc4c9df294. All806 result text/raw files and both actual binaries are closed, and the private ZIP now has a verified second-Mac replica. [Independent actual-result review](benchmark-vmm-native-0804-20261208/REVIEW.md) found no actionable inconsistencies; [complete measured results and scope](benchmark-vmm-native-0804-20261208/RESULT.md).

Archive recovery through the existing Mac2 helper verified one new inspector offload and explicit restore. The subsequent five-object batch hit shared quota403 on its first copy and stopped with zero new accepted uploads/restores. All five archives and the new VMM closure were replicated and SHA-verified across both Macs; this is not remote archive acceptance. The earlier failures remain immutable and no credentials/backend were changed. [Exact recovery and post-failure closure](archive-recovery-mac2-20261208/README.md).

## Latest release checkpoint

Official release0.2.2026120804 was published at13:08:39UTC. Its package commit is12384d711b95fce50da5ec43acba78e3be45c0b6, directly parented by producer3e36254af48c34214e739f5b5a0c09ae220a49ca. The exact published archives, member payloads and direct0802→0804 source delta are now authenticated. The direct producer diff changes only the optional pairing-inspector implementation and its handler; Go/module/kernel/API/build-recipe/license bytes are unchanged. This does not establish behavioral or binary equivalence. [Immutable audit and independent profile review](upstream-refresh-0804-20261208/README.md).

The new published package independently passed its canonical twelve-check workload. The same compiled candidate then participated in a real original-API data rehearsal:0801 seed/export,0804 import/verify/update-once/export,0801 import/read updated data, and a separate offline restoration of the prior snapshot. Nineteen fixture rows passed with no retries or replay. There were four total boots, including the canonical run. Both snapshots, both executables and all four original package archives are closed and pinned. These are bounded internal fixture results, not general product data migration or crash-recovery acceptance. [Execution and limits](rollback-20261208/README.md).

An exact0804 source profile is implemented in the existing original helper/workflow. Default0801 behavior remains explicit. Its95 focused controls include the corrected staged-producer guard; the independent reviewer performed source inspection without duplicate test/build execution. Root dispatched one hosted source campaign from the combined reviewed head08eb5e7c245fa31dfc2050c16def565f97a31599. Both Linux jobs succeeded and their exact containers, source trees and payloads are authenticated. The hosted Apple job acquired no runner, executed zero steps and was cancelled after15 minutes with a capacity annotation; the overall GitHub run remains FAILURE. One independently reviewed local continuation of those same0804/run/attempt inputs completed once at14:48–14:49UTC: the original producer took44.434 seconds and its newly rebuilt consumer passed12 checks in3.211 seconds. The exact successful executable, source/module/tool inputs and actual generated-table bytes are retained in a551,542,117-byte closed archive. The post-execution generated-byte supplement addresses a discovered retention gap without changing the executed helper or raw receipt. Comparison with the exact published0804 archives is LIMITED: kernel machine-code/unwind/relocation differences remain, and LibSwipterm reaches an incomplete section-layout comparison. Neither byte reproducibility nor semantic equivalence is claimed. The local executor is separate and does not relabel the GitHub failure. [Full current0804 source proof](source-native-0804-20261208/README.md).

The unchanged original optional pairing inspector was compiled once and executed once under a measured one-worker budget while another owner's build continued. All12 groups and82 subtests passed. Two later offline module-verifier commands failed because cached transitive metadata/Go-generated ZIP-hash markers were incomplete; those commands and the outer FAILED receipt are immutable. A separate non-executing closeout compared every file of the six actually consumed module trees with authenticated ZIP members and recomputed their original go.sum h1 identities. That establishes bounded behavior/consumed-source evidence, not full module-verifier success, handler-port wiring, Swift-option propagation or network-device/security acceptance. [Exact proof](inspector-0804-20261208/README.md).

The exact original0804 Go source also completed one bounded govulncheck source analysis using the originalGo1.26.8,CGO,macos tag and original SDK/compiler flags. It loaded successfully without a standalone libvmm archive. Of17 matched advisory IDs,11 have conservative source call traces ending at the selected library exports/init roots;2 are imported-package-only and4 module-only. These results do not establish Swift/C/VMM/kernel or full application reachability, exploitation or security clearance. No native build, stub or scan retry supplied this evidence. [Raw source-call evidence and limits](security-source-0804-20261208/README.md).

Fresh source/ownership reconciliation also retained another owner's174/186 comparative warm Simulator rows, including12 Wasm failures. Its standalone package pins0804, but the native Hanlin binary lacks whole-app source provenance, versions differ and consumed framework members were not independently qualified in that lane. These are supplemental observed findings, not accepted physical/device/product/routing measurements. All18 referenced raw files matched their retained hashes; no workload was rerun. [Attribution, failed rows and limits](freshness-ownership-20261208/README.md).

The [official0804 producer audit](official-producer-0804-20261208/README.md) binds the exact package and asset digests to upstream run48064828297. That run reused existing guest/kernel releases and restored an earlier native-object cache. Its image documentation identifies the default Xcode26.6; the build log does not explicitly measure every object's compiler. Exact-digest attestation queries returned404 and no verifiable bundle. This does not prove global attestation absence or explain the local comparison differences.

The discovered generated-table byte-retention gap is fixed in the existing helper for future runs. Eight directly affected controls and a retention-only copy of the actual six closed0804 files passed. The actual source build remains bound to its original helper and verified supplement. [Change, focused controls and independent review](source-retention-fix-20261208/README.md).

A later root-owned archive attempt at15:06UTC stopped on its first copy with the same shared-project API quota403. Zero new uploads/restores are accepted; all four current source archives remain intact locally. [Retained failure and source rehash](archive-current0804-20261208/README.md).

The newest MiniApps RequestFile host was checked against authenticated source/link-map records and still lacks the original CPython callback/full runtime graph. Four MiniApp-authoring/native-value Host source files also differ from the previously executed App160-based Host archive. The prior Node coexistence result remains bound to its actual inputs. [Scoped current-host assessment](latest-host-assessment-20261208/README.md).

The16:13 source-ref and16:15 official-release refreshes retained the same reviewed source objects and0804 candidate; [raw refresh receipts](freshness-1613-20261208/README.md) are preserved. A later archive read-readiness check succeeded, but the one16:40 write attempt stopped on its first object with API quota403 and zero accepted new offloads/restores. The pairing closure now also has a verified second-Mac replica. All seven pending closed objects remain pinned on both Macs; [exact failure, transfer and local-retention evidence](archive-post-readiness-20261208/README.md).

At17:00–17:03, both Macs still had zero physical devices. The release owner's reviewed9fa65d7 integration has21 changes with zero overlap and eight identical runtime contracts. [Fresh source/device/ownership proof](freshness-1700-20261208/README.md). The closed benchmark was copied once to Mac2 with matching source/destination hashes; [private replica custody](archive-benchmark-replica-20261208/README.md), with no new archive write attempt.

The separate supplemental0804 artifact analysis now compared all340 archive members across six slices without parser limitations. All six whole archives differ, and non-DWARF code, data, Objective-C/LLVM metadata and raw relocation differences remain explicit. COMPLETE describes comparison coverage only; no causal, binary/semantic-equivalence or reproducibility claim is made. The original LIMITED report and executed producer are unchanged. [Full supplemental result and retained raw report](source-comparison-0804-20261208/RESULT.md).

A subsequent bounded inspection read compiler metadata from exactly three macOS object pairs. The two C pairs record Apple Clang build2100.1.1.101 with SDK26.5 in the published artifacts and build2100.3.34.2 with SDK27.0 locally. The third pair has no producer attribute in the selected query; its literal LLVM command line separately records the same SDK-version difference. These object-specific observations do not establish the cause of any code differences or equivalence. [Exact six inspections and unchanged-input evidence](source-comparison-0804-20261208/object-provenance/RESULT.md). The [17:31:50 official metadata refresh](freshness-1735-20261208/README.md) still reports SwiptermKit0804 as latest; the release is not marked immutable.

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

## Compatibility and CI checkpoint — R6 and hosted controls closed

The first ordinary compatibility attempt built and booted the original0804 native consumer, then failed on an incorrect harness assumption about `apk --help`: the original CLI intentionally returns1. Its unchanged failure and independent review are retained in [R1 evidence](functional-compatibility-run-r1-20261208/README.md). The corrected source permits1 only for five exact read-only help ID/argv pairs; every normal command still requires0.

The [separately authorized second attempt](functional-compatibility-run-r2-20261208/README.md), now closed with independent result review and all15 owned PIDs absent, built once, booted with JIT disabled, passed actual CLI qualification and completed original `apk update` in2.031seconds. It then stopped on the intended index-drift gate: community changed from the frozen release-88 index to release-89. The watchdog's explicit cancellation explains exit-9; this is not an observed engine crash. No solver, package payload, install or seven-tool fixture ran. The retained signed metadata has now passed separate metadata and source reviews. A [new exact23-file snapshot](functional-compatibility-source-20261208/snapshot-r3/README.md) was selected for one separately authorized R3 operation, job64eb9a873634. Its [closed actual result](functional-compatibility-run-r3-20261208/README.md) passed CLI/index admission, then rejected original discovery exit1. The exact original source explains that status is an installed-only field requested across16 installed and40 new records. Strict add simulation, payload, install and tools remained unexecuted; all15 owned PIDs are absent. A [narrow discovery/status-query correction](functional-compatibility-source-20261208/query-r4/README.md) passed independent source review, with10 affected pure controls passed and36 methods in the compatibility suite. One separately authorized R4 native/package operation was dispatched as job17784d866bba after retained preflight; the [independently closed actual result](functional-compatibility-run-r4-20261208/README.md) records a terminal pre-boot harness count failure. The frozen Swift guard required16 commands while the new phase contains17; no original runtime or APK command executed. All13 observed owned PIDs are absent and original inputs match. The [R5 source-only count/protocol correction](functional-compatibility-source-20261208/command-count-r5/README.md) is frozen with two affected pure controls passed and37 module methods; its independent source review is closed. One operation was separately authorized after exact review retention and final live input/resource checks and dispatched as job171699475ee9. The [independently closed R5 result](functional-compatibility-run-r5-20261208/README.md) confirms original guest boot, CLI/index admission, installed16-query, discovery56 and strict add simulation passed. Original fetch then exited40 after40-package admission. Its retained source supports a name=version versus bare-name selector mismatch; no engine or network failure is inferred. Verification/install/tools did not run; all10 observed owned PIDs are absent and original inputs remain unchanged. The separately reviewed R6 guard bound that complete28,524-record snapshot, the unique direct record for each40 names, actual solver selection and immediate repository/configuration bytes before the unchanged original fetch. The [closed actual R6 result](functional-compatibility-run-r6-20261208/README.md) passed all6 gates, downloaded and originally verified40 packages, installed the exact56-package set and passed all7 deterministic sh/git/bash/Python/Node/npm/pip cases. It completed once in116.990 seconds, including22.874 seconds build and92.189 seconds native runtime. Independent review found no inconsistency; all14 observed owned PIDs are absent and original source/framework inputs are unchanged. This is the finite ordinary-package fixture, not complete product or physical acceptance. Further index drift remains a stop, with no automatic retry or pin substitution.

The existing upstream workflow's scoped `linux-poc-controls` operation [actually passed183 controls](upstream-poc-controls-ci-20261208/hosted183/README.md):24 dispatcher,91 POC,24 artifact-comparator and44 compatibility controls, with zero skipped tests. Run48150539677 attempt1 tested d5a4d784; six unrelated workflow jobs were intentionally skipped. All39 required source inputs, three Git objects, authenticated artifact and raw outputs passed independent receipt review. Later documentation heads are not represented as that run's executed HEAD. This does not replace native, product or physical acceptance.

The [R1 private replica](archive-compatibility-r1-replica-20261208/README.md) was copied and SHA-256 verified on both Macs. Sixteen listed pending bundles, including the [R2 replica](archive-compatibility-r2-replica-20261208/README.md), [R3 replica](archive-compatibility-r3-replica-20261208/README.md), [R4 replica](archive-compatibility-r4-replica-20261208/README.md), [R5 replica](archive-compatibility-r5-replica-20261208/README.md) [R6 replica](archive-compatibility-r6-replica-20261208/README.md) [original CI183 artifact replica](archive-ci183-replica-20261208/README.md) and [original apk-tools source replica](archive-apk-tools-source-replica-20261208/README.md), total2,293,391,493bytes; the original encrypted-archive write403 remains unresolved. Native binaries and third-party package payloads are not published to this public repository.

At18:09UTC, the latest official SwiptermKit release remained0804. At18:10UTC, the other release owner's integration branch advanced to `a1fd228fa409348940cc2ce3d6c700127e7c2f4a`; its24 changed paths have no overlap with this lane and all8 inspected original contracts match current App160. See [fresh source and release observations](freshness-1810-20261208/README.md). G0/G1 and downstream product/distribution gates remain open.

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
The [app-specific engineering evidence map](apple-admission-20261208.md) records
actual entitlement-source observations and the missing signed/device/API proof.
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

The original Renovate matcher initially selected four frozen manifests from this tranche. The two new Linux evidence prefixes are now excluded from update proposals, while active consumers and the source registry retain their original selection. This is verified using the actual pinned matcher; it does not change the complete source inventory. [Exact before/after evidence](maintenance-immutable-evidence-20261208/README.md).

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

The [18:51 source refresh](freshness-1851-20261208/README.md) confirms official Kit0804 and current App160. MiniApps advanced to28191faf with61 incremental evidence/map changes and zero overlap; all eight inspected original contracts remain identical to App160. This branch does not alter the separate release owner branches.

The [fresh19:02 device listings](device-readiness-1902-20261208/README.md) observed12/25 devices on the two Macs, all explicitly simulated and zero physical or unknown-reality entries. No physical connected/trusted/unlocked execution availability was observed; raw device identifiers remain private.

The [pre-R6 source refresh](freshness-before-r6-20261208/README.md) observed MiniApps at3da0e66a and original Kit0804 still latest. All eight inspected original contracts and current App160 are unchanged; the newer MiniApps paths have no overlap with this lane.

The [19:44 repository-name check](upstream-activation-readiness-current-20261208/README.md) confirms that the two original upstream activation credential names remain absent from the complete14-name repository inventory. This does not inspect organization/environment inheritance or alter credentials.

The [frozen R6 source](functional-compatibility-source-20261208/fetch-binding-r6/README.md) passed11 affected pure controls and is bound to12 consumed source files. Its complete metadata fixture and immediate repository/config captures passed independent source review. One read-only original-input/resource preflight passed. Root separately authorized and dispatched one original R6 operation as jobc81fb48d6e58 with the unchanged finite budgets; its actual scoped pass and independent outcome review are now [closed and retained](functional-compatibility-run-r6-20261208/README.md). The [20:09 publication readback](publication-2009-20261208/README.md) binds the exact draft PR48 head and body without changing any release owner branch.

## Historical original inventory execution — 20:30–20:31 UTC

The [actual original inventory and independent Git parity](final-original-inventory-20261208/README.md) passed on c164f23c at20:30–20:31 UTC:1925 manifests plus the native lock,1884 sparse Git-blob fallbacks and zero working-tree overrides. The existing monitor loader verified the canonical0804 receipt and exact asset/release/producer bindings, while retaining monitor-only status and all shipping/promotion flags false. The verifier did not rerun the inventory, loader or native tests. Later evidence-only commits require unchanged selected-input proof; the historical1888 count is not the current report.

## Exact APK source and license evidence

The [56-package evidence projection](apk-runtime-sbom-20261208/README.md) passed independent text/Git review. Forty downloaded whole-APK hashes are linked to the later successful runtime receipt; the16 embedded packages retain rootfs custody and null per-APK hashes. Earlier NOT_DOWNLOADED metadata remains immutable. The report preserves22 declared license expressions,137 dependency tokens and40 origin/commit groups without introducing another resolver or inferring legal approval.

The frozen projection originally referenced two exact recipe origins/five installed packages. The [subsequent actual recipe recovery](apk-recipe-recovery-20261208/result/README.md) authenticated all38 missing recipes in38 first-candidate requests, with independent result review and no retry. The additive coverage is now40 origin groups/all56 installed packages; the original projection remains unchanged. The [complete original apk-tools source archive](apk-tools-source-unit3-20261208/execution/README.md) also passed its exact recipe SHA512, PAX commit and21 retained-source identity checks, with445 regular member hashes retained. Other complete archives, support inputs, notices and build/toolchain closure remain separate obligations. The subsequent30-input BusyBox operation is closed below with its exact first-execution evidence.

The [publication freshness record](freshness-publication-20261208/README.md) also preserves the original inbox and bounded active-owner observations. Mini13 build success remains an attributed report from its release owner; live unrelated VReader build processes were left untouched. These observations transfer no test, device, signing or TestFlight acceptance to this lane.

The latest source-custody results do not grant G0 or product acceptance. Root is also preparing a distinct continuation of the original Simulator fixture for current0804; the historical0801 Simulator run remains its own unchanged execution. No new0804 Simulator test has run at this checkpoint.

## Closed ordinary BusyBox support and corresponding-source ledger

The single UNIT2 operation completed21:16:55-21:17:08UTC: all30official exact-commit API requests and original recipe SHA512 checks passed, retaining53,429decoded source bytes. Independent review and root Git-blob intake preserve original raw captures, terminal events, cleanup, and the separate documentation-staging timeout without replay. No fetched source was executed. [Actual evidence and limits](busybox-support-unit2-20261208/execution/README.md).

The [additive original source ledger](apk-runtime-sbom-20261208/source-recovery-ledger/README.md) maps40origins/all56installed packages. It records266literal checksum rows:76with referenced custody and190without. Those rows include conditional/unselected declarations; they do not prove a complete source graph, notices, reproduction or legal clearance. The subsequent zlib and musl archive operations are closed in the current checkpoint above; this frozen ledger remains unchanged. The original APK projection remains unchanged.

[Official21:26-21:27metadata](current-candidate-2127-20261208/README.md) still binds latest0804 to the same exact package, producer and original artifact IDs/digests; ownPR48 remains published202fb until a separately verified later publication.
