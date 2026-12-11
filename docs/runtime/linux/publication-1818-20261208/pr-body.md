## Why
The Hanlin Linux MASTER requires original SwiptermKit provenance, licensing/security admission, measured behavior, and integration through the existing RuntimeCore/Broker/Registry/SDK. This draft implements the internal admission work and extends the existing upstream updater and evidence tools. Product integration remains gated by G0/G1 and distribution by G6.

MASTER: https://app.asana.com/0/0/1221274717260888
Execution conversation: `conv-ff770f81be75451e8b0afb40f1d7e7da`
This published checkpoint: `78c02c977cd34a7534c4a750001648684dc178f5`

## Changes
- Bind the original Kit0804 package, producer, framework/rootfs artifacts, kernel paths and exact source inputs. Preserve original0801/0802 evidence and first failures.
- Extend the original standalone POC with bounded VMM, loopback pairing and ordinary package/tool qualification, using the shared watchdog and cancellation behavior.
- Extend the existing upstream workflow with `linux-poc-controls`: 24 dispatcher +91 POC +24 comparator +34 compatibility controls, minimum173. Hosted execution is **NOT_RUN** at this checkpoint.
- Keep original update/rollback fixtures, frozen-evidence protection, monitor-only candidate binding, and existing benchmark intake; admission does not enable automatic promotion or routing.
- Retain raw text receipts, independent reviews and precise scope limits. Native binaries and third-party package payloads remain in closed private bundles.

## Actual validation
| Scope | Observed result |
| --- | --- |
| Published0804 native POC | 12/12 checks passed |
| Separate local original0804 source producer and consumer | Built once; 12/12 checks passed; source-to-published equivalence remains unproven |
| Original0804 VMM | 12/12 checks passed |
| Owned loopback pairing | 8/8 fixed TCP cases passed across two fresh native processes |
| Native/VMM host campaign | 70 independent invocations passed, 5 warmups +30 timed per route; descriptive host measurements only |
| Artifact comparison | All340 members across6 slices compared; real non-DWARF differences retained, no equivalence claim |
| Ordinary compatibility R1 | Failed on harness assumption about original help exit1; no packages installed |
| Ordinary compatibility R2 | Corrected CLI and original apk update passed; changed community index was rejected before solver, payload, install or seven-tool execution |
| R2 cleanup/review | All15 distinct owned PIDs absent; independent review confirms retained first-failure evidence |
| Original updater controls | Focused changed-controller controls passed; full173 hosted run is pending |

The native/VMM campaign uses different original kernel/harness stacks on macOS. Its results do not establish iOS rankings, energy behavior, complete all-engine compatibility or automatic-routing eligibility.

## Gates still open
- G0: accepted combined-work licensing/distribution model and complete corresponding-source obligations.
- G1: complete source equivalence/security acceptance, ordinary package/tool qualification and physical-device proof. The two Macs last reported zero attached physical devices.
- G2/G3: production provider/environment and both-app consumers depend on G0/G1.
- G4/G5: full product/device/energy comparison and accepted continuous update/migration/crash-recovery pipeline.
- G6: licensed signed builds and TestFlight after prior acceptance.

Existing runtime engines and shipping registrations remain preserved. Fresh18:10UTC source reconciliation found zero path overlap with the separately owned integration branch and eight identical inspected original contracts.

## Review entry points
- [Admission record](https://github.com/davidpovarsky/hanlin-ai/blob/78c02c977cd34a7534c4a750001648684dc178f5/docs/runtime/linux/README.md)
- [Explicit gate ledger](https://github.com/davidpovarsky/hanlin-ai/blob/78c02c977cd34a7534c4a750001648684dc178f5/docs/runtime/linux/admission-status.json)
- [R2 actual failure and closure](https://github.com/davidpovarsky/hanlin-ai/blob/78c02c977cd34a7534c4a750001648684dc178f5/docs/runtime/linux/functional-compatibility-run-r2-20261208/README.md)
- [Native/VMM measured result](https://github.com/davidpovarsky/hanlin-ai/blob/78c02c977cd34a7534c4a750001648684dc178f5/docs/runtime/linux/benchmark-vmm-native-0804-20261208/RESULT.md)
- [Artifact comparison](https://github.com/davidpovarsky/hanlin-ai/blob/78c02c977cd34a7534c4a750001648684dc178f5/docs/runtime/linux/source-comparison-0804-20261208/RESULT.md)
- [Existing CI173 preparation](https://github.com/davidpovarsky/hanlin-ai/blob/78c02c977cd34a7534c4a750001648684dc178f5/docs/runtime/linux/upstream-poc-controls-ci-20261208/compatibility34/README.md)
