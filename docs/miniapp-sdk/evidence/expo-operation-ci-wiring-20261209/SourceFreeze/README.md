# Original Expo operation audit CI wiring

The exact base 41f0a8c45c9256f29550197670ad12e991b9827d routes Scripts/Audit/** to ci_router but has no workflow, composite action, or CI-command reference that invokes the existing seven Expo operation contract methods. The bounded exact filename and wildcard/command searches are retained in READSET.json. The full original test is retained there, without execution.

## Change

One original workflow file is modified in the separately owned hanlin/expo-audit-ci-wiring-20261209-3be487f3 worktree. The Ubuntu plan-affected-validation job gains actions/setup-node@v7.1.0 with the phase1 pin24.5.0, then the exact existing test-file command. Both use the existing run_ci_router || run_full_validation condition. The Bash block keeps set -euo pipefail, merges stderr into the tee log, and adds that single log to the existing always() artifact. There is no added npm install/cache, workflow, runner or broad Audit discovery.

Two literal reversals restore all228084 original workflow bytes. Full YAML normalization also restores every original job/field/step exactly. The original Python step, planner outputs,15-minute job limit, permissions/triggers, cache22 regression policy and all cache/native gates remain unchanged. The full25169 index path/mode/blob tuples still equal the exact base; Git reports only the intended unstaged workflow edit. This is not a whole-worktree physical-byte attestation.

## Validation actually performed

One directly affected original method, CICacheAndOptimizationTests.test_scenario_v_workflow_yaml_syntax_and_structure_intact, passed once. PyYAML6.0.1 source comparison and bash -n passed. The exact new run block was executed in three controlled shell fixtures with a recording node stub and real tee: success0, command failure23, and log write failure1. The stub proves exact two command arguments and output/log/failure propagation without invoking Node. The fixture uses explicit Bash -e -o pipefail as well as the unchanged candidate block's own set -euo pipefail; it is a controlled shell check, not a GitHub runner execution. The condition table is a source-derived interpretation, not a GitHub expression-engine test. actionlint/yamllint are not installed and were not downloaded.

The seven Node methods and their six source fixtures plus original auditor are byte-identical to the base and were not replayed. The original22 cache-policy suite, broad Python acceptance, actual GitHub Actions and Apple/native execution are NOT_RUN for this change. No old PASS is relabeled as current execution. See CASE-LEDGER.json for separate counts. Process evidence is bounded synchronous returns and normal own temporary-fixture cleanup, without independent PID/PGID observation.

## Preservation and limitations

Compose a678/578c, root WCI, standalone WI and public refs were not edited. This branch has no commit or push. Physical workflow mode0664 is retained; Git mode remains100644. Frozen evidence copies are0644. A prior oversized read response was unparsable and was replaced by bounded source reads; a local JavaScript source-construction error occurred before any remote call or tests and is retained. Neither incident changed source/test bytes.

The actual GitHub checkout/setup-node/network/artifact service behavior and CI outcome remain unexecuted. Root owns source review, integration and any later dispatch. The uploaded log is best-effort under the unchanged always()/warn policy if a prior step prevents test execution.
