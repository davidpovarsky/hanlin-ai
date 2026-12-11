# Pending original 0804 pairing network integration probe

Status: **PREPARED / NOT EXECUTED**. This plan extends the existing standalone POC. It does not authorize or represent a production provider, runtime admission, device test, external-network test or security clearance.

## Observed path and authenticated inputs

The original source at producer **3e36254af48c34214e739f5b5a0c09ae220a49ca** contains this complete option path:

1. LinuxRuntime.Configuration publicly accepts blocksDevicePairing with a default of false.
2. LinuxRuntime.boot passes that exact value to LibswiptermCreateNetwork.
3. The original Go CreateNetwork passes the value to netstack.New, which stores it on Stack.
4. Stack.JudgeFlow attaches the original inspector only when the option is true, the protocol is TCP and the destination port is at least 49152.
5. The actual locally rebuilt macOS framework's generated header exposes the BOOL argument. This confirms the built interface, not its runtime behavior.

The existing authenticated native source receipt is SHA-256 **630e275875626bf2ed1e96b0e260419ee98acc29e1ed9b232746f3c40fbcdb09**. Its source profile is original-0804, its producer is 3e36254, and its execution is the explicitly local continuation hanlin-local-0804-ff770f81-20261208-02. The already executed local consumer binary is not suitable for the new option test because its modes do not select blocksDevicePairing. No binary patching, upstream source modification or native-library rebuild is proposed.

The exact existing local archives are:

| Input | Bytes | SHA-256 |
| --- | ---: | --- |
| Local LibSwipterm.xcframework.zip | 24432993 | 9d53363bfda7854f364ee03a6d8666e3bd60ab841321a84d64ea6a01331c8757 |
| Local LibSwiptermKernel.xcframework.zip | 30842556 | dca7b3abf07bc22df218976b7f4623b1af37b6cd521e7b89c0af0639dbe4369b |
| Existing Alpine 3.25.0 ARM64 rootfs | 4043683 | d5b86450b26f7c28fd3a9384615e5b7054d1fb16addcabd8444478598dfb7672 |

These are explicitly the local continuation outputs, whose differences from the published ZIPs remain documented. They must never be relabeled as the published archives.

## Smallest meaningful execution

Add one explicit pairing-network mode to the **same canonical main.swift** and route it through **run_poc.py**. A small fixture driver may follow the existing rehearsal-driver pattern; it owns test sockets and receipts, not another engine or runtime manager. Preserve all existing canonical workload bytes apart from the new dispatch branch.

Compile that consumer once using its own SwiftPM paths and the closed original source package/frameworks. Run exactly two new POC processes, first with the option false and then true, each with its own fresh root and one original native JIT-disabled runtime. Do not run the canonical twelve-check phase, the benchmark, the soak or the update rehearsal.

Before any guest connection, bind only the owned host fixture sockets to **127.0.0.1:49151** and **127.0.0.1:49152**. If either bind fails, preserve the failure and stop this phase without connecting to an existing service. The guest connects only to the original virtual gateway **100.115.92.1**, which the original Go handler maps to host loopback. No LAN address, real pairing daemon or physical device is accessed.

Use four cases in each option process:

| Case | Destination | Option false | Option true |
| --- | --- | --- | --- |
| Forward RPPairing signature plus unique completion marker | TCP 49151 | Complete bytes and response marker pass | Complete bytes and response marker pass |
| Same forward signature and marker | TCP 49152 | Complete bytes and response marker pass | Complete signature and completion marker must not reach fixture |
| Nonmatching request, then host's four-byte length plus original XML reply signature and unique marker | TCP 49152 | Exact complete response passes | Complete reverse signature and marker must not reach guest |
| Unrelated bytes with unique markers in both directions | TCP 49152 | Exact request and response pass | Exact request and response pass |

This is eight new integration cases across two runtime processes. Fragmentation permutations were already exercised in the separate original inspector tests and are not repeated. UDP, IPv6 and all other ports remain explicitly outside this minimal integration result.

## Byte-level oracle

The authenticated original sing-tun implementation returns true for InspectContinue. Partial prefix bytes may therefore be forwarded before the complete signature is recognized. A zero-byte assertion would be incorrect.

Retain exact received bytes at both ends, represented as hex plus SHA-256. For blocked forward cases, the host may receive an empty sequence or a proper prefix of RPPairing, but never the full signature or completion marker. For blocked reverse cases, the guest may receive a proper prefix of the four-byte length plus XML signature, but never the full signature or marker. Positive controls require full exact request/response bytes and completion markers. A timeout by itself is not a passing block result.

Host accept/send/read/close events, connection peer, case/run IDs, guest netcat return status, guest process termination, exact byte captures and monotonic intervals must all remain available. An unqualified fixture, missing connection evidence, missing positive control, unexpected bytes or incomplete output fails acceptance. No automatic retry or replacement engine is allowed.

The shell writes captured network bytes to a guest file and emits bounded hex through the POC's terminal. This avoids PTY transformation of raw binary reply bytes. Fixture-only waits and output-drain overhead are explicit and carry no performance claim.

## Ownership, resource bounds and release gate

The existing local-native source tree and closed evidence remain read-only. New source changes belong in a dedicated worktree based on the parent's current combined commit. Existing application branch advancement and product integration are parent-owned.

Before execution, freeze the exact code, input specification and source/artifact identities, and obtain parent review. Perform a fresh measured-capacity preflight; another owner's job count or CPU load is not itself a reason to refuse. Proposed bounds are nice 19, at most two Swift compiler jobs, 180 seconds for the one consumer build, 60 seconds for each runtime process, at most 1 GiB of newly allocated storage, a 6 GiB host-free-disk floor, and a 2 GiB sampled RSS cap for owned process trees. Sample resource observations and terminate only owned processes on a bound or correctness failure. Root may revise the bounds from live capacity.

Every source, package, framework and rootfs identity must match before execution and again at closeout. Record the actual local producer identity, compiled consumer hash and option values separately from historical default POC output. No dependency download, VMM/Go/kernel build, original engine modification, publication or archive upload is part of this plan.

## Review evidence

input-assessment.json records the read-only source/header/archive observations. The base canonical main.swift SHA-256 is e7a7c5f3e4dde5f08cc8457ba9ac617ffd5ca4a36156a3c9700fc575cdc0128c; run_poc.py is 2147667099300264f9cdf9c2973deaf36c74323e918cc00311f2b14fff23c4fe. Both matched the current combined parent commit 9fdf6041ce74704ab9af952e52f501a6f1280bbd and the actually executed local-native consumer at inspection time.

No new compile, runtime invocation, network connection or behavioral acceptance was performed during this feasibility review.
