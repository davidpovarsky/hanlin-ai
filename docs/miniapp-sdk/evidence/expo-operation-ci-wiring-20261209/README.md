# Expo operation contract checks in the original CI job

The existing ci_router mapping covered Scripts/Audit, but the original workflow did not invoke the seven tests in Scripts/Audit/Tests/expo-operation-contract.test.mjs. This change adds two conditional steps to the existing Ubuntu plan-affected-validation job: the same Node24.5.0 / actions/setup-node@v7.1.0 already used by phase1, and the exact existing Node test command. Its combined output is retained in the existing always-uploaded ci-validation-plan artifact.

The steps use the original ci_router or full-validation condition. They follow the original Python test step. The command retains set -euo pipefail so test or log-write failures remain failures. All existing29 jobs, step objects, outputs, triggers, permissions, timeout15, cache behavior and native job selections remain unchanged after removing these two steps and the one added artifact-log path.

## Actual validation and independent review

Frozen author source manifest e75fe7b8 binds37 files /873801 bytes. The sole workflow changes from76521531 to e4ecf612. Root independently verified every payload, all25169 original index tuples, two exact byte reversals, full parsed-YAML normalization and the preserved15 input identities. Root source review9e5ed34f records the scope.

One existing method, test_scenario_v_workflow_yaml_syntax_and_structure_intact, ran and passed in0.263s unittest /0.533842s wall. Three controlled Bash cases used the exact new run block, a recording node stub and real tee: command success0, command failure23, and log-write failure1. These establish shell wiring behavior, not execution of the Node tests or GitHub Actions. The complete validator, stdout/stderr and raw fixtures are retained without modification.

The seven Node tests, original22 cache tests and broad suite were not rerun or relabeled as new results. GitHub Actions and all Apple/native gates are NOT_RUN for this workflow cut. Root performed only source/custody and original-planner reads during integration.

## Integration and reuse

The original planner already treats this existing docs/miniapp-sdk/evidence location as no-impact evidence. All new proof paths use that existing rule; no new no-impact pattern, map mutation or duplicate routing policy is needed. The exact workflow path selects ci_router through the original mapping. Planning does not dispatch the selected job.

All104 current source-inventory inputs remain byte-exact; the workflow and proof paths are outside that input set. They are also outside the837 A2UI generation inputs. Existing source-scope evidence is retained without rerunning those audits or rebuilding an identical packet.

No runtime, package pin, SDK lock, generated catalog, original test body, main branch or release changes. The two unrelated existing file-mode deltas in the integration worktree remain untouched.
