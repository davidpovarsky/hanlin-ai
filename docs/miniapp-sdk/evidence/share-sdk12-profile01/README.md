# SDK12 Share preparation profile — portable acceptance

The original Share system fixture adapter now accepts the complete iTorahShortcutsKit SDK12 source profile `66117e5e356ac779e4c1259d94018c2496947c23` while retaining the complete prior `1f1d8c` and `580beb` profiles.

The SDK12 path binds the existing QA host and App Group identifiers. It derives a QA plist and a copy of the canonical UI tests with exactly three bundle-identifier literals rebound. The eleven canonical UI test methods, original Swift fixture bodies, four producer commands, source cleanliness checks, exclusive output creation, and `SystemShareQA/3be487f3` namespace remain intact. This change does not update the application SDK pin or claim a new package lock.

## Actual portable validation

The unchanged bounded controller `370688fb3489245c76f7ced3c391de7913e817c3` ran the same final nine-method `OptionalSystemSharePreparationTests` suite against both sources, using Python3.12.3 and Git2.43.0. Actual job `job_7e72a546127a` finished naturally at 2026-12-11 11:59:49 UTC.

- Baseline adapter: eight methods passed; the SDK12 complete-profile method alone raised the expected `Unsupported or incomplete original SDK input profile` error.
- Candidate adapter: all nine methods passed, with no timeout.
- All thirteen inputs in each arm remained byte-identical. Both temporary directories were empty.
- Independent readback checked the actual complete result and all twenty-six source rows. PIDs/process groups1231983 and1233433 were absent twice at12:03:55 and12:03:57UTC.
- The original first attempt refused the512MiB free-space gate before directory creation, input fetch, or tests. Its refusal is retained; the successful retry preserved the same controller and guard.

`RESULT.json` is14,571 bytes, SHA256 `9b8d2517c603ad3d1a194f788dc7cf415df46fadbed4de8eb64e4171a3e788ce`. `INDEPENDENT-READBACK.json` is1,432 bytes, SHA256 `3019e11424d869443aced63d4afef691be8c464b9fd1c7557a7a3409664ea539`. Both were published and fetched back in full.

## Scope

This is acceptance of the original portable preparation route only. The eleven Share UI methods, real Shortcuts Share input/output, interactive Snippet, SDK27+1 native tests, separate System2 cases, physical devices and distribution remain independent open gates.

The original SDK580 consumer pin remains unchanged. The standalone iTorahShortcutsKit SDK remains independent of Hanlin.

Source review: `SOURCE-RECEIPT.json` and `SOURCE-PEER.json`.
The checked-in execution controller is the original portable controller with only its authenticated data, owned root, and receipt metadata bound to this candidate; no execution or resource guard was relaxed.
