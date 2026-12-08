# Ordinary original-apk and tool compatibility — source freeze

Status: **SOURCE IMPLEMENTED, EXECUTION NOT RUN**. This change adds one explicit mode to the existing standalone original SwiptermKit POC. It does not integrate a product provider, replace a package manager, rebuild the original engine, or promote any acceptance/distribution gate.

The source worktree starts at `c389d5d65ed5646a32e09d06f3adff5afa0732b5`. The approved metadata preparation is the docs-only `af57f8123bc79a8a30bc3d3c7ec29f1a71e6b2ae`, cherry-picked here as `7faee0aa2602e6c4d00bfa0b3475799abd24bafe`. The shared `vmm_driver.py` remains byte-exact at SHA256 `69c32d2871d39ba9d1397d8da4ae8bfcf1d9cdde52eb7bb2623556a6059787b4`. Removing the single new compatibility dispatch and appended implementation recovers the original canonical main SHA256 `4054cb485374c2ba31d71fcb416f61326b894c212953e2baf14acf670f78aaf8`. The existing pairing preservation assertion now removes that one dispatch before checking its original pre-pairing body. No VMM source is changed.

## Immutable inputs

The existing source-built0804 package is producer `3e36254af48c34214e739f5b5a0c09ae220a49ca`, with native receipt SHA256 `630e275875626bf2ed1e96b0e260419ee98acc29e1ed9b232746f3c40fbcdb09`. Both complete local framework ZIPs, the consumed original source/framework trees and the local consumer manifest are checked through the existing `pairing_driver.verify_original_inputs` function. This is a consumer-only build using those closed original libraries.

The Alpine3.25.0 aarch64 rootfs is 4,043,683 bytes, SHA256 `d5b86450b26f7c28fd3a9384615e5b7054d1fb16addcabd8444478598dfb7672`. Its initial 16-package database is retained byte-exact as a small public metadata fixture, SHA256 `3f2dc44df77d221b0c2ddb47fc4df82524d27770aab1ea94074a4697eaed7792`. Its original `apk` executable is SHA256 `2e91fc38c6409730c340d7979104cde549f6171b09fc0c159487d1ada06d4bca`.

The already authenticated main/community index pair was retrieved at16:40:46UTC. Main is byte-equal to the retained14:57 snapshot; community is the newer same-release observation. This is not an atomic mirror snapshot. The original guest's one explicit metadata update must produce exactly the frozen bytes below, or execution stops before payload fetch:

| Repository | Bytes | SHA256 |
| --- | ---: | --- |
| main | 539859 | `e35bba8d209f28d517ca8b4e991c282d2d7d9c05a30a11d9203cdd039bcd6191` |
| community | 2498435 | `0942772d26bdc531f4b3d7117942736043dae2fc4899e6608f59f6aa78654948` |

The closed metadata root is `/Users/m1/builds/hanlin-linux-compatibility-inputs-ff770f81`; closure SHA256 is `e6bc35e50054bae9320ead11d1d723bd2957576d2f454c5975021950db86d5bf`. Existing index RSA signatures and their original rootfs-attested keys remain bound by that closure. All third-party APK payload SHA256 values remain **NOT_DOWNLOADED** at this freeze.

## Exact original apk semantics

The retained official apk-tools v3.0.11 source is peeled commit `06d2fcf249ff45257f695d422c00aca108c4fb23`. API content/blob identities and the original GPL-2.0 license are retained in `cli-references`. The tag's PGP text was observed; no independent PGP verification is claimed.

The installed package's aports origin is `2352a603e541c6c9f08c6099c8c101178779fb7d`. Its exact APKBUILD selects3.0.11-r0, enables help and declares one patch. That patch's SHA512 matches the recipe. It changes the repository cache-name hash and a preupgrade token; it does not change the inspected transaction/simulation paths. Actual cache filenames are enumerated; this harness does not implement their hash.

The attributed independent source oracle is `apk-simulation-source-oracle.json`, SHA256 `2684e04ed4799e5d011eb15d218fae4cc2469752f91a656a4d5c6fcd3143c7de`. It establishes:

- `query --world` invokes the original recursive solver with the current world, but sets IGNORE_CONFLICT. Its JSON is structured metadata discovery, never full transaction approval.
- Pre-payload query and strict `add --simulate` need ordinary repository availability. Applying `--no-network` here would mask uncached remote packages even in simulation.
- An existing, owned, zero-byte `APK_CONFIG` file prevents fallback configuration. Its bytes and the exact environment/repository override are captured.
- Explicit `--no-cache-predownload` wins over configuration. The original simulation path disables writes and index auto-update, skips package installation, DB/world writes, commit hooks and trigger scripts. Both signed index byte identities and unchanged initial DB/world are checked after the simulation.
- Every payload is subsequently fetched by original `apk fetch` with exact admitted name/version constraints. Its original extraction verifies the package identity against the authenticated index control digest. Its existing-file shortcut cannot apply because the new payload directory is proven empty before fetch.
- Original `apk verify` checks the full fetched set before local-file simulation and installation. Those later commands use `--no-network`; no fallback or automatic retry is provided. Final installed versions, architectures, licenses and **C:Q1 control identities** must match the admitted metadata. Whole-APK SHA256s are separately captured; they are not described as C:Q1.

## One bounded run, after review

The new mode uses one fresh root and one long-lived original native runtime with the backend JIT disabled. It has six fixed private-file admission boundaries: CLI, indexes, fetch, install, tools and complete. The unchanged shared watchdog calls the thin admission validator and retains actual owned-process/resource/cleanup evidence. Admissions bind run ID, phase-spec hash, exact request bytes and immutable raw command/file receipts. There is no arbitrary command service or dependency solver in the harness.

The original solver determines the actual set. The metadata allowlist covers16 installed plus40 potential new packages, including known conditional packages. All pins, licenses, sizes, repositories and byte budgets must match authenticated metadata. A different/unqualified choice stops before payload download. The limits remain64 new packages,100MiB APK archives,300MiB declared installed size,1GiB owned allocation,2GiB owned RSS and a6GiB host free-disk floor. One consumer build uses nice19 and two jobs with a180-second bound. Root/boot, package and tool phases are bounded at45/180/90seconds; the overall operation has540seconds including cleanup allowance. Signal cancellation uses the existing shared guard callback.

The seven ordinary fixtures test:

| Tool | Finite operation |
| --- | --- |
| sh | Arithmetic, ASCII pipeline transform preserving Hebrew UTF-8, file hash |
| git | One fresh local repository, one local commit, exact `git show` bytes, no remote |
| bash | Five-element array and sum, UTF-8 file |
| python3 | Sum1..100, JSON, UTF-8, SHA256 and file round trip |
| nodejs | Built-in fs/crypto, same arithmetic/JSON/file checks |
| npm | Pack/install a tiny owned local package, offline, lifecycle scripts disabled |
| pip | Install a tiny owned wheel with no index/dependencies into a private `--target`, import/check |

No registry download, global Python install, signature bypass or alternative manager is present. Guest language JIT settings are ordinary package defaults and are not silently changed after failure. The original backend JIT setting is a separate fact.

Proposed single command, **not executed**:

```sh
python3 /Users/m1/builds/hanlin-linux-compatibility-source-ff770f81/Scripts/Runtime/linux-poc/run_poc.py \
  --workspace /Users/m1/builds/hanlin-linux-compatibility-0804-ff770f81 \
  --compatibility-spec /Users/m1/builds/hanlin-linux-compatibility-source-ff770f81/docs/runtime/linux/functional-compatibility-source-20261208/compatibility-spec.json
```

## Verification and retained limits

The frozen source has31 focused pure compatibility controls plus one directly affected existing pairing body-preservation control:32 passed. They exercise rejected identities, stale/partial raw receipts, failed simulations, unsupported CLI, index drift, unqualified/overbudget selections, early payloads, wrong final DBs, output corruption and signal admission cancellation. They use the Python standard library and public/owned fixture data only. No Swift compile, third-party APK download, installation or guest invocation has occurred.

Two source-authoring metadata qualification failures are retained: the initial parser bound was too small for the authenticated10.3MB community plaintext, and the next parser incorrectly prohibited unrelated multiple-version package names in that index. The corrected metadata parser has a16MiB closed-index bound and exact `(name,version)` lookup, while installed DBs retain unique-name and8MiB bounds. It implements no version choice. The corrected qualification passed against the actual retained signed input closure. The failed `COPYING` source-name lookup is retained separately; the official file is `LICENSE`.

This source freeze is not an execution result, security clearance, legal approval, physical-device result, product integration acceptance or distribution authorization. Any future failure, timeout, unsupported CLI or drift must be retained and reported before a separately reviewed correction.
