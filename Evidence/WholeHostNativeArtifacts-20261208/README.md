# Original artifact S2: observed install and verification completed

Frozen consumer source: 85f65dcc13da3810dc8bd59d1b9fc8ecc9afd005. Original product/test baseline remains 4a3496a4. This packet records artifact preparation only; it does not establish package resolution, compilation, signing, host support, device execution, or product test acceptance.

## Actual execution

One original sequence ran on Mac1 at 13:53:15–13:53:39 UTC on 2026-12-08 (job_e62c92994cb5). The original installer, verify-source, and inventory commands returned 0 in 13.617442, 0.316856, and 0.070676 seconds. The entire guarded task took 20.163642 seconds; controller elapsed time was 20.849831 seconds. The unchanged deadline was 600 seconds, soft deadline 597 seconds, with the original 8-second finally drain and 640-second Sentinel envelope.

RESULT.json is 190dae5147d641d159e62a4809d7a50bf046b2d5708f4b3feb1c243ac9bb6208. ARTIFACT-CUSTODY.json is 72ca4854148eaa0d9d747aed450de7527a36c9c8a6dcb1e2719409cdd637bfa7. The independent closure receipt is 46e320fa6524f05be00cb81056b9e1a30902a8ddedf8f9e3e1b42b0828443558.

## Original commands and source custody

The 11 worker commands were: before HEAD, before tree, before index, before status, original install --without-host-support, original verify-source --without-host-support, original inventory, after index, tracked diff, after HEAD, and after status. All returned 0. Exact argv, elapsed time, process identity, stdout/stderr paths and hashes are in the immutable custody.

The executed worker verified all 23,846 tracked source files, 741,727,678 logical blob bytes, the Git index and modes, and the unchanged frozen HEAD. The only allowed unignored addition is the original installer receipt. All eight accepted S1 proofs and 15 retained failed-source proofs stayed exact. The prior source01 allocation failure, retained partial pack and accepted source02 remain separate historical evidence.

Original installer SHA 2e608da621da4205e738d75bd9143ef1164183db85acf4220bdd099603cd6570 and catalog SHA c43be9d4b0558cac48e460243a696d06edd60c26a6ba427188528ecaa2ea591b were unchanged. The original receipt SHA is 1d49e28e33af5fab38706ae82064e4f8a99f30eb3a45365d9b291d1b80f6c1d2.

## Artifact coverage

The 15 records are ReactNativeHeaders, React, ReactNativeDependencies, hermesvm, ExpoModulesJSI, ExpoModulesCore, ExpoModulesWorklets, ExpoUI, ExpoAsset, ExpoBrownfield, Libffi, TNSWidgets, NSCWinterTC, NodeMobile, and Python. Original inventory found all 15 available and none missing. Original verification bound 16 preparation inputs and 36 catalog slice identities. All 15 cached ZIPs have their published byte lengths and SHA-256 values, totaling 189,196,813 bytes. Five host-support groups were excluded as requested.

The source-bound Libffi completion used the reviewed original installer fix, not a second installation mechanism. There was no npm operation, resolver, product compiler, signing invocation, or device action.

## Resource and lifecycle evidence

The fresh whole-owned allocation baseline was 1,411,977,216 bytes. The sampled peak was 2,322,456,576 bytes, an increment of 910,479,360 bytes below the 1,342,177,280-byte cap. This is sampled allocation evidence, not a live filesystem quota or unsampled peak guarantee. Minimum observed available-RAM estimate was 6,181,158,912 bytes; minimum observed free disk was 23,914,065,920 bytes. Pressure stayed 1 and swapouts stayed 51,074,441. The original time tool recorded maximum RSS 81,575,936 bytes.

Fresh peer reserve was 7,549,747,200 bytes: Pinkha 544 MiB, protected unresolved2085 2 GiB, newly committed GSD sequential resolve/build counted once at 4 GiB, and 512 MiB planning headroom. The ended VReader archive and Mac2 allocations were excluded. Own 1.25 GiB future allowance was released after closure in msg-3ca9f5c97d3f43578e566e47f8c25e33.

All 15 recorded execution PIDs and three PGIDs were independently observed ABSENT_ESRCH, with normal guardian exit 0 and no signals, termination reason or errors. The later collection also observed independent observer8528 PID/PGID absent. No historical timing or timeout property is inferred from this successful run.

## Transfer scope

Native files in this packet are exact bytes with original modes. The complete RESULT, artifact custody, independent closure, original CLI outputs, installer receipt, controls, stage and activation proof are included. Two 3,743,503-byte NUL-delimited index stdout files remain on Mac. Both have SHA c36605b37811eb83eec7b4eda2e3bd6aa912236597ff111f461b0ee4bd65eccb; their full paths and metadata are in TRANSFER-SELECTION.json. This packet does not claim those two full files were transferred.

The earlier source02 full-archive cross-account transfer failure remains preserved; no retry was performed. Nothing here changes a prior failure or claims full remote source-archive custody.
