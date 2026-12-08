# Original0804 optional pairing integration — actual local result

**Eight of eight synthetic TCP cases passed in one bounded operation.** The test exercised the original public Swift `blocksDevicePairing` option, original network bridge and original TCP handler with unchanged source-built0804 native frameworks. No original Go/VMM/kernel framework producer was rerun. SwiftPM normally compiled the unchanged original Swift wrapper while building the standalone consumer.

The frozen controller was `32d65fb4ca3ddd1893a9b5b59af616e1819285d6`; producer source was `3e36254af48c34214e739f5b5a0c09ae220a49ca`. The operation ran on Mac1 from **2026-12-08 16:06:35.724 through 16:07:00.091 UTC**, with Sentinel job `job_214f584e0309`, exit0 and no retry. The consumer build took19.889s; the two fresh native JITless processes took1.403s and1.279s. These are operation durations, not a performance comparison.

## Observed matrix

Each case uses its own exact nonce and completion marker. The raw host and guest byte strings, hashes, greeting barrier and original verbose netcat diagnostics are retained.

| Option | TCP destination | Case | Host received | Host sent | Guest received | Observed result |
|---|---:|---|---:|---:|---:|---|
| false | 49151 | Forward signature | 58B | 88B | 88B | Exact full transfer; EOF |
| false | 49152 | Forward signature | 58B | 88B | 88B | Exact full transfer; EOF |
| false | 49152 | Reverse signature | 41B | 107B | 107B | Exact full transfer; EOF |
| false | 49152 | Unrelated bytes | 43B | 56B | 56B | Exact full transfer; EOF |
| true | 49151 | Forward signature | 57B | 86B | 86B | Exact full transfer below the boundary; EOF |
| true | 49152 | Forward signature | 0B | 38B greeting | 38B greeting | Exact greeting barrier, complete57B guest write, explicit read reset; signature and marker blocked |
| true | 49152 | Reverse signature | 40B | 106B | 0B | Exact request and host response, explicit read reset; signature and marker blocked |
| true | 49152 | Unrelated bytes | 42B | 55B | 55B | Exact full transfer; EOF |

The zero-byte observations in the two blocked directions are specific to these runs. The original inspector can forward a proper partial signature prefix. The acceptance logic permits and retains such prefixes; it does not promise zero-byte leakage in every segmentation pattern.

## Evidence and input identity

- [Raw summary](raw/pairing-summary.json), SHA256 `3aede564537ed09ccf2aaf01b6d2c690de0ca4ca5b679a8c739f3db675e6e096`.
- [Assessment](assessment.json), SHA256 `95489f2bf7c6df0286a98a69733f9ab35eec653dbaea0a1fdabbec6b6c6e099d`.
- [Frozen specification](frozen-spec.json), SHA256 `93a4107d117397e1c787811f73d77d6c0ecc9b10a4da6c13d989d1cb2341c60e`.
- Executed Mach-O:35,208,984B; SHA256 `8cadc067f31bda78af3772df5ebba8660b2c34cfd9db37943cc5e44f1a9f5754`. The actual binary is in the closed private evidence ZIP, not Git.
- Original local producer receipt: SHA256 `630e275875626bf2ed1e96b0e260419ee98acc29e1ed9b232746f3c40fbcdb09`.
- Original local framework archive hashes: LibSwipterm `9d53363bfda7854f364ee03a6d8666e3bd60ab841321a84d64ea6a01331c8757`; LibSwiptermKernel `dca7b3abf07bc22df218976b7f4623b1af37b6cd521e7b89c0af0639dbe4369b`.

The before/after original-input inventories are byte-identical. All24 original compiled source files, both archive-backed framework trees and the authenticated Alpine rootfs were checked by the frozen driver. Postprocessing also compared all12+9 selected macOS framework file/symlink entries in the **actual consumer build products** with the original closed source-built slices; all match.

The host compiler reports Xcode27.0 build27A266a and Apple Swift6.4. The executed binary has a valid ad hoc linker signature and no TeamIdentifier. This is local execution provenance; no distribution signing or published-binary equivalence is asserted.

## Why a timeout cannot masquerade as a block

The retained original BusyBox `nc_bloaty.c` can return0 on inactivity timeout. The fixture invokes the original `nc -n -vv -w 2`, fixes its diagnostic locale and requires the exact successful-open line, exact sent/received counters, exit0, and only a normal EOF or the exact read-reset diagnostic. Timeout, absent diagnostics, unknown transport errors and incomplete writes fail. Both actual blocked cases produced **`Connection reset by peer`**; neither relied on a timeout.

Forward cases use a FIFO and a bounded exact greeting barrier before sending the signature. Original inspector source shows that this unrelated reverse greeting excludes only the reverse stream and leaves forward matching active. Host receipt persistence completes before records are admitted. SIGTERM unwinds the single reviewed shared watchdog and socket context. The final independent source review and19 focused pure controls are retained separately from these eight actual runtime cases.

## Resource and cleanup scope

The operation used nice19 and `swift build -j2`, a180s build deadline and two60s process deadlines, with a480s outer bound. The shared watchdog enforced sampled2GiB owned RSS,1GiB allocated workspace and6GiB host free-space limits. Build observations recorded a770,179,072B maximum aggregate RSS; maximum sampled workspace allocation was190,996,480B. Reported host memory free remained64%, and observed free disk remained above61.44GB.

Runtime phases had only one and two RSS observations. They are safety samples, not measured peak memory or a comparison of the option values. Build scheduling jobs were2; retained Swift frontend commands include `-num-threads10`, so this is not presented as a two-core CPU cap.

All14 recorded owned controller/compiler/runtime identities were absent after exit. Neither fixture port had a listener. The operation sent no cleanup signal to any unrelated process. All three watchdog summaries have `reason=null`, closed monitor threads and completed final descendant checks.

## Limits

This proves a finite host-loopback integration slice of the original optional feature with the exact local source-built0804 inputs. It does not cover all TCP ports, arbitrary segmentation, UDP, IPv6, physical devices, real device pairing, external networks, iOS, VMM behavior or Hanlin product integration. Existing licensing, vulnerability and published-binary reproduction limits remain open. Security clearance, product/device acceptance and distribution permission remain false.

[Archive receipt](archive-receipt.json) identifies the final closed package. The initial assembler captured its own still-open postprocessing log as empty; [the correction](postprocessing-correction.json) retains that first package identity and replaces only this ancillary metadata with the completed log. The eight native case logs, source/input identities and executable bytes are unchanged. No runtime or build was repeated.
