# Original XcodeGen generation budget

This source-only successor gives the existing packaging03 generation phase an explicit 16 MiB allocation-growth cap. The original packaging03 proposal remains immutable in commit f64a793. No Mac staging, generation, build, signing, simulator, installation or XCTest action was performed. Both native authorization flags remain false. The original 15 Swift methods / 19 expanded runtime cases remain NOT_RUN.

## Evidence and budget

The original successful packaging02 generation produced three files totaling 42,355 bytes in 0.138722 seconds. The first admission sample recorded 673,910,784 allocated bytes in the owned namespace; the maximum observed and postflight sample recorded 673,988,608 bytes, a 77,824-byte increase. This is observed sampled growth, not a continuous peak measurement or a fresh capacity reading.

The previous generation guard reserved all remaining space under the original absolute 2 GiB own-workspace cap. The successor reuses the existing Share d86 generation arithmetic: record the first sample as the phase baseline, reserve the unused part of the 16 MiB increment, and reject growth above that increment. The second admission sample, every original monitor sample and the final postflight sample enforce this new cap. The three generated project files must also fit within it. Reclaimed namespace bytes do not increase the phase budget.

The original absolute 2 GiB cap is enforced independently. The generation formula conservatively reserves the full remaining phase increment even when the absolute cap would allow less; it does not weaken the absolute guard. The build branch continues to reserve its original full remaining own-workspace envelope and receives no generation-only cap or reduced forecast.

OS 4 GiB, available-page estimate 2.5 GiB, own RSS 2 GiB, pressure, 64 MiB swap limit, original paired checks, observer/probe deadlines, guardian ownership, generation 30 seconds, build 180 seconds, jobs 2 and all original source/product assertions are unchanged. Peer allocations still require fresh reconciliation before any phase admission. This source package does not assert that current capacity is sufficient.

## Exact source boundary

The full ten transformations are recorded and independently reversible to runner 4946d472. The generation arithmetic and rejection statement are byte-identical to the existing Share d86 source. Five helper files remain byte-exact. The configuration changes only the generation policy, purpose and runner identity. The original fixture, source manifest, binding, whole test source and original products are unchanged.

The source-only staging packet has 184 payloads; 182 are identical to the immutable packaging03 packet. Only controller/run_phase.py and its RUN_CONFIG.json differ. This packet is not an admission packet: both phase flags are false and the accepted-generation fields are empty. Any later native build still requires the actual successful generation RESULT, strict closure and all three generated project files.

## Focused checks actually executed

Five Python test methods passed, with zero failures, errors or skips. They extract and execute the actual new budget functions and the actual guard blocks from this exact runner source; they do not import or run the controller, probe or guardian.

The checks establish that the exact 16 MiB boundary passes and one byte above it fails at second admission, monitor and postflight. They compare the build admission boundary against the original runner, confirm that reclaimed allocation cannot enlarge the generation allowance, and verify that the original absolute cap still rejects even when phase growth is small. Raw output, test source and result hashes are retained. No former observer or generation-admission suite was replayed.

These source tests do not qualify native timing, cleanup, allocation monitoring, Xcode packaging, signing or any of the 19 original runtime cases. REVERSE-REVIEW.json preserves its earlier TESTS_PENDING status; SOURCE-ACCEPTANCE.json records the later actual five-method result without rewriting that historical receipt.

## Review and custody

BASE-PACKAGING03-PEER-REVIEW.json is the independent source review of the unchanged original packaging03 delta and Apple Swift Build mechanism. It is not a review of this later budget delta; that focused review was requested separately. Actual installed Xcode support-copy behavior, nested signatures and hosted XCTest readiness remain open.

The first GCP source-file creation call returned a connector error. A bounded read verified that the target directory was absent and the immutable source unchanged before one successful source creation. This is recorded separately and is not a failed native attempt. No Mac products or prior failure evidence were altered.
