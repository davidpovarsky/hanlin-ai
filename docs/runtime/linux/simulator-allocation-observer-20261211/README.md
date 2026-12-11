# Bounded allocation observation for the original simulator POC

**Status: independent source and saved-result reviews closed; root-accepted focused local regression PASS.** This is a correction to the existing POC resource observer. It does not activate a simulator run or establish native acceptance.

## Problem and maintained source

The original shared guard measured workspace allocation with synchronous `os.walk` and `lstat` calls. A blocked filesystem operation could prevent the monitor from reaching its next cancellation or resource check. The same walk also ran during final reserve checks and final reporting. In the simulator dispatcher, it preceded summary persistence and restoration of signal handlers. A timed thread join did not interrupt that walk.

The runtime correction changes these two maintained files:

- `Scripts/Runtime/linux-poc/vmm_driver.py`
- `Scripts/Runtime/linux-poc/simulator/candidate-0804/dispatch.py`

The exact baseline is S10 commit `97173cf51d35d1e5f417b59659f0cb4e812590db`. Historical source bodies and the first candidate remain preserved; R2 is the reviewed successor.

| File | S10 bytes / SHA256 | R2 bytes / SHA256 |
| --- | --- | --- |
| `vmm_driver.py` | 35,819 / `69c32d2871d39ba9d1397d8da4ae8bfcf1d9cdde52eb7bb2623556a6059787b4` | 48,665 / `91e331310e850cfc8be3a8859f37af8fb52aa135962c25b3b7480937bc697a03` |
| `simulator/candidate-0804/dispatch.py` | 48,500 / `a6ec6c697a9733f89ea80639d4e0ebaddc857e5c20528ac7ce60f7b1951155cc` | 48,873 / `595b6595a51e4d26a0a17be64be2f2addfd99b90ad7051f60f6a19125ed5955f` |

## Observation and ownership policy

The shared guard starts a disposable worker from the same maintained file and interpreter, using `-I -S -B`. Its standard-library-only worker entry precedes project imports. The parent uses `os.posix_spawn`, nonblocking pipe reads, and nonblocking child-status polling. It performs no filesystem inspection of the observed root before handing that work to the child.

The new policy provides a **one-second observation budget, one-second bounded reap budget, and 4,096-byte response cap**. These are newly selected source-policy values, not historical or Mac/APFS-calibrated measurements. The complete worker error prefix is limited to 256 characters; even worst-case ASCII escaping produces at most 3,111 response bytes.

Integer success requires a complete valid response, natural exit zero, and confirmed direct-child reap. Terminal exit or signal status is validated before a reaped claim. Timeout, cancellation, protocol errors, and unavailable observations remain explicit failures. Only the still-owned, unreaped worker PID may be signalled. Lost or unresolved reap remains sticky and prevents a replacement observation in that controller context. Cancellation inside this observer uses only the stopped event; it does not call the dispatcher's potentially slower cancellation callback.

## Preserved accounting and final failure behavior

Successful accounting remains the original pathwise regular-file `st_blocks * 512` sum: `os.walk(..., followlinks=False)`, `lstat`, regular files only, and skips for files that disappear. Hard links are counted per encountered pathname. Directory and symlink allocation is excluded; logical file size and `du` are not substituted. Root-directory validation and propagation of walk errors are explicit fail-closed tightening, so incomplete traversal is unavailable rather than an invented zero.

Original module assignments, source-pin checks, guest cleanup, resource limits, higher-level deadlines, and the 16-second thread join remain unchanged. This includes the existing workspace, owned-group RSS, host-reserve, and raw-log limits. The independent comparison retained 15 original shared-guard definitions and 28 dispatcher definitions exactly.

Final telemetry errors are stored separately from the original body error. Unknown allocation or free-space values remain `null`, with failed status; they cannot satisfy a reserve check. A VMM operation that otherwise completed returns nonzero if final telemetry fails. The simulator dispatcher retains its cleanup outcome and restores signal handlers even if summary writing raises. Final timestamps now follow storage observation; they do not certify completion of the subsequent summary write.

The consolidated R2 review resolved four issues: worker startup isolation, bounded error encoding, terminal-status validation before reap, and final timestamp placement. Six textual correction operations invert exactly to R1, and the complete source comparison inverts to S10. The compact independent review is 5,972 bytes, SHA256 `08060f23af31bc414f81c51a8427b2858a1e54855f26a2fcfaa36a969a36795c`.

## Observed local functional validation

One root-owned invocation ran on **2026-12-11, 03:35:42.103784–03:35:43.731067 UTC**, on local Linux x86_64 with Python 3.12.16 and `-I -S -B`. Selector: `test_vmm.AllocationObservationControls`. All **seven methods passed**, with zero failures, errors or skips; the runner exited zero without an outer timeout or supervisor signal. The inner suite took `1.455053781006427` seconds; the separately measured outer invocation took `1.6286764809992746` seconds.

The result retains **24 observations** and seven actual worker children, each directly reaped. It distinguishes real local accounting/protocol/timeout/cancellation checks from mocked nonterminal-reap and finalization cases. Both exact finalization tails were exercised without either controller entry. All six staged source inputs remained unchanged. The 40 pre-existing suite methods and historical 70-native/19-desktop campaigns were not replayed.

The timeout-and-reap observation measured `1.0109387880002032` seconds; in-flight cancellation measured `0.05135006100317696` seconds. These are single local observations, **not benchmarks, worst-case guarantees or Mac/APFS calibration**.

The tested `test_vmm.py` is 44,713 bytes, SHA256 `490d8676a0a7d9ac38b32d027c74a6ca90514f3beb24b309f396757271a2bcda`; the two controller identities are in the R2 table above. Its independent source review is 6,858 bytes, SHA256 `915ec3e84fe2937ce441d11728d942afb0117ae4d1fbea6ed3cc20a57a7781b0`.

Exact retained execution records, distinct from publication payloads:

| Record | Bytes | SHA256 |
| --- | ---: | --- |
| `invocation.json` | 2,351 | `836743ffa9f57fe3f8074ae2339f15807c36842962dded5dd3063b1cfbf04217` |
| `execution.json` | 2,169 | `6d013a7944b3673fe8a2cda664ccd2cee158321ca63e10d1191f831eeed94a59` |
| `result.json` | 26,365 | `814e5f83514357ad885bab6e88a4190bf2171e3f167f44453c06efeb309038ef` |
| `stdout.txt` | 182 | `8f90af4b11405da22cf399ad8b4081d986d4035f9c83bfccbf6c30f2de6e35cd` |
| `stderr.txt` | 1,288 | `04a8420687aea50f8eae7019230f474418a381f6a2fe58c92f234251335b1760` |

Independent [saved-result review](actual-result-review.json) closed without blocking findings; root accepted the exact local result. Its SHA256 is `15a791ffbafecc3c6db1b1ddb0bbba7996b962798e7684c4938c3759b7a03a9d`. The seven workers comprise three same-file measurement workers and four controlled synthetic workers. Timeout and cancellation used sleeping children; they do not reproduce a hung APFS syscall. The observed local PASS does not establish native, simulator, engine or product acceptance.

## Limits and future runtime binding

This correction does not prove a 16-second whole-monitor or controller deadline. Process startup, other filesystem operations, existing probes and callbacks, guest cleanup, and summary writes retain their separate limitations. Sending a signal does not prove termination, and a blocked or broken filesystem may prevent receipt persistence.

The historical runtime specification does not authenticate the edited bytes. Future runtime binding remains **UNBOUND**, requiring separate exact source authentication and root-owned admission. **G0/G1/G6 remain OPEN.** Mac/APFS calibration, native/simulator/guest execution and product acceptance remain unestablished by this local regression.
