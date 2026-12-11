# Actual local CI3 source and bootstrap license identity binding

All 24 retained root-module archives and four bootstrap-module archives from local original 0801 run `hanlin-local-ci3-ff770f81-20261208-r2` match the already authenticated and reviewed source bytes. The three previously prospective bootstrap versions are now bound to this actual local build's installed-tool metadata. This closes that source-identity gap without claiming complete license clearance or a hosted Apple job.

## Exact execution and evidence

The producer is `05619decd1b7af167232d589cbd9081931d2ad51`; the local controller is `3bea92bb8144bb08c603c5c5d6186ec94e2b2cc9`, helper SHA256 `3d579fd6f0d1b08356af45d8ee81871509504eb1e8c58c538e2efa291a71a879`. The recorded executor is SentinelX Mac1, with Go 1.26.8 and darwin/arm64 tool binaries. The local native receipt says `BUILT` and producer outcome `success`. It separately identifies originating GitHub run `48054994062`, attempt 1, workflow source `8b216ed048007724a4cb7e9acf5a9ac0a92b2c70`; those origin fields do not turn the local Apple execution into a hosted GitHub job.

The source artifact root is `/Users/m1/builds/hanlin-linux-native-ci3-ff770f81/evidence/native-r2`. Its native receipt embeds the exact retained bootstrap manifest and binds the root retention manifest, which in turn binds the 24-module inventory. Execution/source identities agree across these records. The retained receipts are copied exactly under [raw/](raw/), with source-to-retained mappings in [retained-inputs.json](retained-inputs.json).

| Bound receipt | SHA256 |
|---|---|
| Native receipt | `9caaeab35b7fb24c986e2ed5b73010ff27026bc421c61ca641d20687a02a4b13` |
| Bootstrap tools/modules | `987c04a0b4532f90e8ac0d4af98ac48a22a73a67b2112188df0b628eaba1c73f` |
| Root module array | `d2bde7c86e4acc245cf90406c4f372e9d50038bfb73b35f64cfaadc5f67afe95` |
| Root retention manifest | `3911d41539394c08229ac12f29427df0adcded9ff9e17d87760bc52a9c5094db` |

## What was checked

The audit independently read and SHA256-hashed 28 retained ZIP files, totaling **16,506,995 bytes**. There are **27 distinct module versions**, because gomobile appears in both root and bootstrap inventories. Every size/SHA256/version pair matches either the original 24 review at `2fd54ff72c0ceaa7d16f6497416f0f3a7a76c374` or the publication-safe additional review at `ffc2674f0ee22cb409804097a3a9e7e9361ecd05`.

This is **reuse of the previous independently authenticated ZIP-content h1 through exact ZIP byte identity**. The audit did not recompute every module ZIP h1 or repeat the license-text scan. It did separately read all 28 `.mod` files, verify their recorded digests, compare them byte-for-byte with the corresponding authenticated ZIP member, and recompute the small go.mod h1 against its existing pin.

Both actual installed tool binaries were also hashed, totaling **19,848,596 bytes**. Their current bytes match the collector's records. The retained `go version -m` text was hash-verified and parsed; the Go tool was not invoked again. Both tools identify these exact four modules:

| Module | Actual bootstrap version |
|---|---|
| `github.com/sagernet/gomobile` | `v0.1.13` |
| `golang.org/x/mod` | `v0.27.0` |
| `golang.org/x/sync` | `v0.16.0` |
| `golang.org/x/tools` | `v0.36.0` |

`gobind` is 8,122,354 bytes, SHA256 `2a55f4a370400c0deedc59c8f3735d5debcdfa51d89d12961e8c4a495c00d618`. `gomobile` is 11,726,242 bytes, SHA256 `78fa31d06c3b897c01413297bf6d13634cb271a05097d4366ceef22208722301`. Their retained build information records Go 1.26.8, darwin/arm64 and the expected original command packages.

## Candidate separation and remaining limits

This is the original 0801 producer. Its actual sing-tun version is `v0.9.7-0.20261204115249-8b7d7d5de8e8`. It does not consume the separately reviewed 0802 version `v0.9.7-0.20261208115507-8bea429fe24d`. No candidate 0802 source-build, tool-use or license-admission result is transferred from this run.

The audit binds source license identities and installed-tool metadata. It does not prove every target-selected package, complete native/standard-library license closure, distribution rights, security clearance, functional smoke, physical-device or product acceptance. Functional execution has a separate owner and receipts. No producer, Go tool, engine, build, test or download was executed by this audit, and none of the producer's files was changed.

All complete module ZIPs, native framework ZIPs and tool binaries remain in the original private artifact/workspace. This evidence commit contains text only; their filenames/hashes in the records are references, not embedded archive bytes.

## Reproduce the read-only binding

[bind_local_go_license_sources.py](bind_local_go_license_sources.py) is the exact auditor executed for [go-local-ci3-license-binding.json](go-local-ci3-license-binding.json). Its constants identify the verified native artifact directory and immutable prior-review Git objects. Run it with Python3 in the retained Mac1 environment where those private inputs and Git objects are available. It performs bounded reads, SHA256 comparisons, ZIP-member reads and parsing only; it never downloads or invokes the Go tools. Public text records alone do not supply the private archives needed to repeat those byte checks.

[audit-execution.json](audit-execution.json) records the transport, source/result hashes and audit times. The exact retained result SHA256 is `c91cac64cc3cfab2cdb3e19743c4170a51f6febd6e648fa22f00082dd1ee2c80`. [manifest.json](manifest.json) authenticates all text payloads in this directory except itself.
