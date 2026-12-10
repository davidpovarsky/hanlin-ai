# Canonical SDK test selection: original installer regression

The original full installer suite passed all **18 unique methods** on candidate `f271a27f702837f5e2f0f3ea831f8c7431495fd2`. These are the 14 existing methods plus four new regression methods. The negative control ran only the four new methods against the unchanged original installer and retained its genuine **exit 1 with 17 failed assertions or subtests**. Root independently read the raw outcomes and closed both recorded process scopes before accepting the candidate.

This directory is an evidence packet prepared as unreferenced Git blobs for Root integration onto `8214c0eae5f3f82c0a78a915c2b45595b4202462`. It changes no product body, test assertion, branch or integration ref. The five reviewed product files and the earlier graph proof remain unchanged.

## Actual results

| Phase | Original entrypoint | Actual result | Independent classification |
| --- | --- | --- | --- |
| Baseline | Four explicitly named methods in `test_install.SDKInstallTests` | 4 methods, 17 failures, 5.443 s; exit 1 | `EXPECTED_FEATURE_ABSENCE` |
| Candidate | `/usr/bin/python3 -B -m unittest -v test_install` | 18 methods, 14.677 s; exit 0, no failures, errors or skips | `PASS_EXACT_ORIGINAL_FULL_INSTALLER_18` |

The baseline job was `job_fddd493c9aad`; the candidate job was `job_3ee89b778640`. Exact argv, working directories, actual controller and child PID/PGID observations, provider envelopes, stdout, stderr, source identities and independent closures are preserved under [baseline01](baseline01/) and [candidate01](candidate01/). Both stdout files are authentically empty; the unittest output is in stderr.

The baseline demonstrates the missing explicit test-target behavior: selected test files were not materialized, a changed test selection was ignored, invalid values reached the existing mocked process boundary instead of early validation, and the original generator did not reject four unsupported combinations. It remains a failed execution after its cause was classified. No failed run was relabeled as a pass.

The candidate's 18 exact qualified names are recorded in [INDEX.json](INDEX.json) and [candidate01/ROOT-CLOSURE.json](candidate01/ROOT-CLOSURE.json). The original real-Git fixtures, Swift package-manifest route and existing fixture mocks were used without changing the test bodies. The selected native-product method uses its original fixture/mock boundary; it is not an Apple runtime result.

## Scope of acceptance

This is portable installer regression evidence for the canonical optional test-target selection. It does not establish production seven-product generation, an Xcode project, an Apple build, simulator behavior, the system Share UI, a following Shortcut action, or execution of the 19 GetInvocationResult cases. Those native and system acceptances remain NOT_RUN here. The previously accepted graph suite contains 15 distinct methods and remains a separate unchanged proof at the prior branch cut; the installer result is 18 methods, not an additional 18 beyond a rerun of the four new methods.

The tested candidate bodies are the same five reviewed blobs committed at `f271a27f702837f5e2f0f3ea831f8c7431495fd2`. Their selection/renderer/receipt changes are exercised through the original module. No fixture or test target became a public SDK product, and the evidence does not advance the fixed e959 prepared Share profile or standalone SDK1f1 native controls.

## Original controls and current physical custody

The actual successor retains the original 600-second child deadline, TERM grace of 10 seconds, KILL grace of 5 seconds and 650-second provider envelope. It keeps the original 0.25-second process-RSS sampler, 2-second allocation sampler, 512 MiB sampled process-group RSS ceiling, 16 MiB per-output ceiling, default HOME `/root`, known cache paths and absence of an address-space limit for Swift.

The own namespace plus positive observed growth in the known caches had a 64 MiB limit; the declared aggregate RAM forecast was 640 MiB. This is not a claim of global cache containment. Admission compared both the tmpfs and root-cache filesystems with 3,408 MiB free and MemAvailable with 6,656 MiB; the original during-run comparisons remained unchanged. The raw controls and exact resource samples are retained, rather than replacing them with retrospective estimates.

Observed baseline peaks were 85,131,264 B aggregate RSS and 1,458,176 B own-plus-known-cache growth. Candidate peaks were 90,394,624 B and 2,215,936 B respectively. Root independently matched all nine source files, six tools, three symlinks and 16 protected physical rows, and observed the known controller/child processes and groups absent twice for each phase. The accepted candidate closure covers 29 known PIDs and three groups.

Fixture directories were empty at closure; temporary directories were not empty and remain retained. Root's later release records 716,800 B for the whole namespace. This packet performs no cleanup and claims no reclaimed bytes. Canonical release `msg-c58d37ae493e428589b9a1dd105b555c` ended only the finite 64 MiB/640 MiB phase and returned this lane to its existing 16 MiB/128 MiB source/evidence scope.

## Preserved failures and exact integer correction

[original-source01](original-source01/) is the frozen pre-execution packet. Its historical disabled authority and NOT_RUN fields are preserved. The first staging attempt failed before creating the execution namespace or launching a test because JavaScript number serialization had rounded nanosecond integers. That failure, actual staging source, provider envelope and absent-namespace observation are retained in [integer-precision-source02/failure01](integer-precision-source02/failure01/).

[integer-precision-source02](integer-precision-source02/) contains the complete successor packet. Exactly 20 nanosecond integer literals were restored from the retained original raw qualification: three symlink rows, 16 protected rows and one historical cache row. These are original exact integers, not newly accepted physical identities. The runner changes only its input-vector digest; all eight function bodies, full-equality predicates, control limits, test bodies and cache paths are unchanged. The plan and disabled authority contain only the declared dependent binding changes. Complete textual inverses, old/new patches and original raw qualification/provider records remain available.

All operational JSON and source files in this packet are byte-exact copies or already verified immutable blobs. In particular, operational nanoseconds were never parsed and reserialized through JavaScript while making the packet. Decimal-string metadata in the new copy map describes provenance only; it does not replace the runtime JSON schema.

Two post-test metadata mistakes remain separately visible. The candidate recorder first compared short test names with qualified `SDKInstallTests.test_...` names and stopped before writing its three receipts. The correction changed only that name projection. Root's first closure metadata script then failed on regex/string escaping before its physical probes or closure write; its source and connector-normalized provider are retained. Neither event reran a test. A later packet-only hashing request also failed on string quoting before executing any metadata hash or writing a file; its normalized provider is retained and safe raw-string transport was used for the same hash operation.

## Precision of the inherited staging field

The raw candidate `STAGE.json` contains `before.namespaceAbsent: true`. The executed candidate predicate checked that **candidate01 was absent within the already existing shared execution root**. The shared root and baseline receipts already existed; their 20 physical rows were preserved before and after candidate staging. The inherited generic field name does not assert that the entire shared root was absent. The original raw receipt has not been amended.

## File and provenance index

[INDEX.json](INDEX.json) maps phase outcomes, exact source bindings, preserved diagnostics and limits. [COPY-MAP.json](COPY-MAP.json) maps all 63 raw payload paths to their immutable original Git blobs or physically read GCP sources, including byte counts, SHA-256 hashes and Git blob identities. Connector-normalized provider envelopes are identified as such and carry no wire-byte claim.

[MANIFEST.json](MANIFEST.json) covers those 63 raw payloads plus this README, INDEX and COPY-MAP. READBACK verifies that manifest and all 66 payload bodies against actual unreferenced Git blob readback. No historical archive, prior graph payload or changed product file is duplicated into this packet.
