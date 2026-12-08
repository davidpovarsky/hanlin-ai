# Original 0804 pairing inspector: bounded behavioral evidence

## Result and scope

The unchanged upstream `internal/netstack/device_pairing.go` from producer `3e36254af48c34214e739f5b5a0c09ae220a49ca` was compiled once with authenticated original Go 1.26.8 and real, pinned sing-tun dependencies. Its one behavioral execution passed **12 top-level groups and 82 subtests** (94 distinct test run events, 94 corresponding passes, no failures or skips). The test binary is 7,104,338 bytes, SHA-256 `e5e4540ca3c700ee81b9af6a80d2c3487064d63508ed4aad65a6429a575bc0eb`.

The raw outer wrapper status remains **FAILED**. After the successful behavioral execution, the separate offline `go mod verify` command failed on missing historical module metadata. A metadata-only correction reused 33 existing bytes authenticated against the original go.sum; that verifier retry then reported missing Go-generated ziphash cache markers for 18 unused seeded ZIPs. Neither verifier is relabeled as passed. No behavioral test or compile was repeated.

A separate, reproducible, read-only closeout verified all 24 staged module ZIP/manifest/metadata byte identities. It compared every extracted file in all six actually materialized dependency modules against authenticated ZIP contents (21,961,197 bytes), recomputed their official Go h1 content hashes, and required equality with the unchanged upstream go.sum and actual Go-generated ziphash records. It also bound every pass event, the original source/test/module files, the frozen runner and exact executable. Its status is **BEHAVIOR_AND_CONSUMED_SOURCE_VERIFIED**, with the raw wrapper failure retained.

These component fixtures do not establish that the original TCP handler's port >=49152 condition or the Swift blocksDevicePairing option is wired correctly at runtime. There were no VMM builds, guest boots, requested network/device operations, product integrations, physical-device tests, distribution approval or security clearance. Network system calls were not instrumented; offline dependency fetching was disabled.

## Exact inputs

| Input | Identity |
| --- | --- |
| Public package | `12384d711b95fce50da5ec43acba78e3be45c0b6` / `0.2.2026120804` |
| Original producer | `3e36254af48c34214e739f5b5a0c09ae220a49ca` |
| Original inspector | SHA-256 `ac259c4a2ff4695144afdcbd17bb0a1831a224d5bca880f62469421eda33f467`, 2,202 bytes |
| Frozen execution controller | `cc9fa3d4fd4ac0d88b0cd639fe3f0299a8daae58` |
| Runner | SHA-256 `39790a6a239e8c50421ba34ab8c62176b1264e33159974c55b44f3e78b585906` |
| Behavioral fixtures | SHA-256 `29ad1d193a952461806d2ca10c269091a529d9f832737509bc24cc8ddbc543dc` |
| Go 1.26.8 Darwin arm64 archive | SHA-256 `a012b25b571bd0138a03dcd25375ceba866fe5ca822f426d2c66a4de56fd3f4b` |
| sing-tun | `v0.9.7-0.20261208115507-8bea429fe24d`; ZIP SHA-256 `cf91a37d0ba1d132f4e9671b6bd1eec1e0615afa7749e430d2a53504cca9730a` |
| Raw test events | SHA-256 `aacd9520edc4fd11bed1baafd3dc598bec085443dca78b912bc5e29b9fd37567` |
| Original failed summary | SHA-256 `0dd4329e0a40ad59fefb9e023bfda0e14918438cf1c802f6dd62f9f745d6ad89` |

Primary source: [original inspector](https://github.com/swipt-automation/SwiptermKit/blob/3e36254af48c34214e739f5b5a0c09ae220a49ca/internal/netstack/device_pairing.go), [handler](https://github.com/swipt-automation/SwiptermKit/blob/3e36254af48c34214e739f5b5a0c09ae220a49ca/internal/netstack/handler.go), [module pins](https://github.com/swipt-automation/SwiptermKit/blob/3e36254af48c34214e739f5b5a0c09ae220a49ca/go.sum).

## Behaviors exercised

The tests exercise complete and fragmented RPPairing prefixes in the forward direction, the four-byte length plus full XML declaration/DOCTYPE signature in reverse, every split boundary, byte-at-a-time and interleaved fragments, empty/partial prefixes, unrelated streams, mismatch after a matching prefix, direction/offset distinctions, finite 16 KiB chunks, and permanently excluded streams. They also establish the current implementation's behavior for generic XML prefixes, binary plist bytes and different XML content. These observations describe the actual original signatures; they do not claim comprehensive protocol recognition or resistance to all evasion strategies.

## Host capacity and timing

The first outer preflight at 14:14:46 UTC incorrectly treated any unrelated compiler as a refusal condition. It performed zero inspector compile/test executions and is preserved in the sibling preflight directory. The current Hybrid Apple Build policy requires measured capacity instead. Two later observations 38 seconds apart showed 67% free memory, unchanged 1,128.62 MiB swap use and 15.885 GB free disk.

The actual run occurred on shared Mac1 at 14:28:57–14:29:25 UTC with nice level 19, GOMAXPROCS=1 and Go -p=1, private caches, a 240-second outer command budget, 20-second test timeout, 2 GiB owned RSS cap, 1.5 GiB owned storage cap and 12 GiB live free-disk floor. No Lorvex process or other worktree was changed.

Compilation took 25.33 seconds by the wrapper; /usr/bin/time reported 25.28 real, 20.55 user and 3.51 system seconds, maximum RSS 266,747,904 bytes and zero swaps. Sampled owned RSS peaked at 264,552,448 bytes and sampled temporary owned storage at 358,350,848 bytes. All available pressure samples remained 67–68% free; post-run swap use was unchanged. The test process's own package result reported 0.243 seconds; the wrapper measured 1.058 seconds including launching/draining. These are fixture execution observations, not VMM performance measurements or per-engine energy results.

## Evidence retention

Raw source identities, toolchain checks, module inputs, process observations, stdout/stderr, test event stream, both failed module-verification commands and the additive consumed-source closeout are retained under `run/`. The closed private ZIP retains the exact test executable, original inspector and LICENSE, fixtures, module archives and all raw receipts. Its identity is recorded in `closed-bundle.json`; no archive upload was performed by this lane.

The frozen execution runner was not modified during or after the measured run. The source-verification script is a separate read-only closeout and does not invoke Go, replay tests, rewrite source pins or alter original receipts.
