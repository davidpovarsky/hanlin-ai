# Original MiniApps Share graph-validator mapping

## Scope and source status

This isolated proposal changes only `Scripts/CI/IntegrationValidation/project_graph.py` on actual PR71 commit `430439dceea65c2007eabe7cfea0317e48185083`, tree `7b04db29ea7f367d985a97cee5dcef6147787a1a`. Its mode remains `100644`.

The current validator still expects the shared Share product name and product-reference identity. The existing `ExtensionSpec.mini_product` contract and original `wire_miniapps_extensions` generator deliberately map the standalone MiniApps Share target to `HanlinMiniAppShareUI`. The proposal adopts exactly the three original mapping groups from donor commit `48f747530cf03290b1a72fce9a4b0ecbbb940050`, as bounded by scope `197ff84e55ae187f79e94c6a54ea2f66b075d65c`.

| Body | Git identity | Logical bytes |
| --- | --- | ---: |
| Current validator | `08ab287e0d49e22c352cca925bc63a98bef42f73` | 26,057 |
| Proposed validator | `4c9f175b12098eb488ec23968073a28d89072d9c` | 26,577 |
| Original full donor | `8cf7524183075b34a82b4fd64fdf59d989474a53` | 27,514 |
| Unchanged ten-test fixture | `a1b9359d07bc299bd1100ae6eff1eb7f7aa99bc2` | 14,930 |

This is source reuse, not a report of an executed failure or a successful test run. No source imports, Python syntax execution, Swift invocation, host operation, tree creation, commit, ref change, build or native run occurred in this lane.

## Exact behavior changed

The original three groups make expected products use `spec.mini_product`, map the original product list through the existing standalone-product rule, and compare expected build-file records after applying that same mapping. Expected records are shallow copies, so validation does not mutate the original template's `PBXBuildFile` dictionaries. The complete product-list assertion runs before lookup of the replacement product.

The resulting `validate_miniapps_extension_targets` body is byte-exact to the original donor. All other current source bytes remain exact, including the parser, shipping inventory rules, graph validation and AgentSDK linkage checks. The unrelated 937-byte donor delta is excluded: 901 bytes of inventory policy and 36 bytes of AgentSDK linkage.

The complete inverse has three sequential full spans. The unified patch has two strict context hunks, nine added lines and two removed lines. Both whole forward and reverse applications pass pure data checks.

## Genuine original test closure

`ORIGINAL-TEST-INPUT-CLOSURE.json` contains the complete 811-path original file vector and the one validator override for the candidate. Baseline logical input size is 10,471,820 bytes; the candidate is 10,472,340 bytes. Logical file sizes are not a disk-allocation or process-memory forecast.

The original fixture's ten methods and 50 `self.assert*` call sites are unchanged. The two arms use the same fixture and every other input. No test assertion, selector, failure condition or timeout is reduced.

The closure includes:

- All imported original modules, the actual generated root `Package.swift`, and the actual `project.pbxproj`.
- Ten genuine Swift text inputs, thirteen entitlement-presence inputs, the three new extension Info plists and their actual Swift entrypoint files.
- The current AppIntents projector `3ee32a5a6f2fea36fe310db8f439da0916ea29fa`, canonical catalog `3358af4d0ff2b46539110482bceed05d3869a7e1`, and generated 160-key table `c71c6ff9b5fc1bd3af383b53cc251b986758d022`. The selected JSON projection is whole-equal in a pure-data check; this proposal did not execute the generator.
- All 775 real `AI_HLY` suffix paths discovered by the unchanged updater: 767 Swift, three Objective-C++, two header and three C++ header paths. Seven overlap direct body reads; the remaining 768 have authenticated complete Git metadata. They must be materialized as genuine original files, never placeholder files.
- The original source-fixture producer `748ac07572b5d0b28c157c8478aab3dc92ee9d47` and its 29-path list `628f9974d75ffd10137d54e259f44b97608e9241`. The selected updater path calls only `input_paths()` to derive output names. It does not prepare the source-fixture bundle or read/copy those 29 listed bodies.

Forty-three selected file paths have been fetched in full and hash-verified in this proposal. The remaining 768 are filename-discovery dependencies; their content availability on any host is unqualified. Every selected path is joined to complete current Git tree metadata. The `AI_HLY` tree was reconstructed through all 165 directory hashes.

## Original execution instructions

After Root admits an actual owned source and real toolchain, run the unchanged fixture from the source root:

```sh
python3 -B -m unittest discover -s Scripts/SDK/tests -p test_system_extension_targets.py -v
```

This is standard unittest selection of the existing ten-method file, not a new harness or an assertion that this exact outer command has previously run. Python optimization must remain disabled because the original validators use ordinary assertions.

The idempotence method invokes the genuine child command once, with its unchanged 120-second timeout:

```text
swift package --package-path <actual source root> dump-package
```

A real Swift toolchain supporting the aggregate manifest's `swift-tools-version: 6.2` is required. A fabricated Swift executable, cached replacement JSON, alternate manifest interpreter or reduced test selection is not valid. Root's existing qualified Swift runtime and supported cache/tmp isolation remain a separate actual admission input. This source packet does not claim fresh physical tool identity, a Git-free SwiftPM implementation, or Linux sandbox isolation.

The fixture passes the real parsed package to two original updater calls and patches only `update_project.FILE` to a temporary project. The real source root, AppIntents equality check and filename discovery stay active. Original temporary project and exported-bundle fixtures may be placed under an owned `TMPDIR`. SwiftPM's own cache/scratch/configuration and best-effort Git metadata behavior remains subject to the existing environment qualification.

The tests call only `registration_target` and `validate_system_extension_sources`; their modules' registration/network and native main routines are not entered. No Xcode build or signing operation is part of this fixture. The full test suite and a baseline/candidate outcome remain **NOT_RUN**. The 120-second child bound is not a whole-suite deadline; Root must retain a concrete outer admission and process-closure plan.

## Provenance, ownership and next step

`RECEIVING-AND-DONOR-PROOF.json` joins actual receiving and donor path/mode identities and supplies the exact four-directory forward/reverse frontier. The prospective source-only tree is `b2aed5e9448a56e0866f6860af17f649e681af23`; no such tree or commit was created by this proposal.

Root reported Main Root+B+C's current no-overlap disposition in message `msg-ab2c394324444cf285bf190842e6fbb7`. This is a writer disposition, not Main adoption or native permission. SQC's separate unanswered review is not approval; an actual conflicting writer response must stop integration and be reported. No contradictory writer response is held in this packet.

The current publisher source `ef2a06c445ea6c29ff3a0f8e56e1f4bf58b953c4` remains an exact test input. A pending publisher proposal is not silently substituted. The original source and helper contracts, not broader donor changes, define this candidate.

The sole independent source peer is pending at this author snapshot. After its final receipt, Root owns any source integration and actual original ten-test validation. Historical generator results and unrelated TS or native results provide no test credit to this candidate.
