# Initial receipt failure: owned process cleanup

Parent: `da79fd090ddc5a953e1e7c75d55318635ead6a58` (S11), PR48.

## Product correction

The original POC launched a child before writing its initial receipt. An I/O error during that write occurred outside the existing cleanup protection in both `invoke` and `invoke_soak`, leaving the launched process uncollected. The two writes now run inside the existing protections. Receipt-before-on_start order, original process groups, signals, deadlines, acceptance semantics and engine code remain unchanged.

## Actual new evidence

- Unchanged S11: the two new mocked regressions failed because no owned group cleanup occurred (RED, two failures, zero errors).
- Fixed source: those two regressions plus the affected existing on_start failure contract passed (three methods, no failures/errors/skips).
- Two real Linux Python children: production cleanup returned SIGKILL/-9 for invoke and SIGTERM/-15 for soak. Return codes were observed before test-side polling/waiting; a direct waitpid raised ChildProcessError for each, proving production had reaped both. No fallback test cleanup was needed.
- Original SharedCancellationControls: three selected methods passed on exact S11; unaffected source and prior valid tests are reused rather than rerun.
- Independent source and raw-receipt review: Avner, recorded in independent-review.json; no duplicate execution.

## Boundaries

This is SOURCE/process-control PASS. It is not a full native soak, guest execution, app BUILD PASS, NATIVE PASS, PHYSICAL PASS or TestFlight evidence. Original R5 simulator readiness and guest expected-7/observed-0 failures remain open. G0 licensing, G1 physical/native acceptance and G6 release remain open; source custody remains 243/266 until separately authenticated new intake.

GCP results include their actual dated capacity measurements. The current 40 GiB fleet source-work floor was learned from the current mailbox afterward. New GCP source jobs were held; the actual OS-child check ran in an independently bounded local Linux executor. No retrospective fleet-floor PASS is claimed.

## Source identities

- run_poc.py SHA256: f31902c6a899044a44b84ca577600c4d165985c1ca5756f29ff74ead34bb1935
- test_vmm.py SHA256: 2c9564cc4179c5f9c25859b69c58db5d463bf898b1f61eacb8b9b04367fd6e66
- actual OS result SHA256: 3cb81f89c3db986d67b94f9843b7d40087adf6f25c69ab534116e2869967046b

Execution owner: Guy; independent reviewer: Avner; publication owner: Matan. New conversation conv-37f1ec2403794b598be924905c5d7982; original conv-ff770f81be75451e8b0afb40f1d7e7da is a recovery identity only.
