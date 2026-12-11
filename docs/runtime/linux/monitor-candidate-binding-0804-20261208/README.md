# Canonical monitor binding for original 0804

The existing SwiptermKit monitor now tracks the audited original release `0.2.2026120804`. One actual call to the existing `loadUpstreamSourceMonitors()` implementation returned `CONTENT_HASH_RELEASE_PRODUCER_AND_ASSETS_VERIFIED` for the canonical 12-check native receipt. This updates metadata only; the monitor remains `MONITOR_ONLY` and does not add a product dependency.

## Preserved predecessor and exact new identity

The previous 0802 candidate was copied byte-for-byte to [candidate-0802-before.json](candidate-0802-before.json) before modification: 5,007 bytes, SHA256 `fd597ff2166b8caa257e4663176e43f2ed3671a4a043203bdb5d98a07142c20e`. [upstream-sources-before.json](upstream-sources-before.json) preserves the previous source registry. The registry change is only the SwiptermKit entry's observed `main` revision; other sources and fields are unchanged.

| Identity | Exact value |
|---|---|
| Package release | `0.2.2026120804` |
| Package commit | `12384d711b95fce50da5ec43acba78e3be45c0b6` |
| Producer / retained observed main | `3e36254af48c34214e739f5b5a0c09ae220a49ca` |
| Binary tag | `binary.b5c4478e10b3` |
| Original Package.swift SHA256 | `442ebf1c2d2fc5efd9f59ae919dc83bc42a55a7ecca902e125aee6d71557b3bf` |
| Runtime archive | 24,422,555 bytes; `696058db22d4052f45a321d1fd4cdb937f4539b414ef519f2e9b09d4167a61e8` |
| Kernel archive | 30,842,714 bytes; `b257c5e38fc9f3b4650fcdaede7ef918ab527837d01e2dd4d1153e166cec104b` |

The recorded main ref is the exact observation retained in the source audit, not a claim that a later live ref has been queried. The package/source audit, qualified asset receipt and actual canonical native summary agree on these identities. [binding-report.json](binding-report.json) binds their exact repository paths, byte lengths and hashes.

## Actual loader result and acceptance limits

[loader.stdout.json](loader.stdout.json) is the unmodified output of the single existing-loader invocation, with raw stderr and [loader-execution.json](loader-execution.json). The loader read the actual new manifest/registry and `docs/runtime/linux/rollback-20261208/candidate-0804-poc-summary.json`, SHA256 `cdfdfbb083da172a4c1b927e59732f39ec031c4e5e8542f6d808a2e51270e554`. It validated all 12 required passed checks, exact package/producer/archive identities, disabled and unprepared JIT, native macOS boot and the eight-process readiness barrier. The result retains false product, distribution, automatic-promotion and full-native-acceptance flags.

| Canonical gate | Recorded state | Scope |
|---|---|---|
| License | BLOCKED | Combined licensing and distribution obligations remain open. |
| Source to binary | IN_PROGRESS | Campaign run `48077466209`; no completed or accepted 0804 chain transferred from earlier releases. |
| Native POC | EXECUTED_PASS | The actual retained 12-check standalone macOS-host result only. |
| Guest boundaries | NOT_RUN | Full security admission remains open despite scoped boundary fixtures. |
| Physical device | NOT_RUN | No retained 0804 or either-consumer device acceptance. |
| Update and rollback | NOT_RUN | The 19-row original fixture proof does not accept full application-data/schema migration or production recovery. |

The scoped `0801 -> 0804 -> 0801` fixture receipt is retained at `docs/runtime/linux/rollback-20261208/raw/phases/rehearsal-summary.json`, SHA256 `ef1459a7d7e6b48098d4039c9e8b4906a41a4f6f97b77a9c8f5b947446bb719a`. It is referenced without promoting the full updateRollback gate.

No monitor loader, runtime code, schema, native receipt or original default 0801 POC pin changed. No test suite, native build, guest execution, source build, archive upload or full inventory ran in this lane. Root owns the single combined full-inventory pass after integration. The unchanged code and receipt identities are recorded in the binding report.

[manifest.json](manifest.json) binds all payloads in this evidence directory except itself.
