# Bounded APK source-recovery proposal

This proposal follows the immutable 56-package projection at `1b53c301e43987c110c260b2e9bf6f62df1d5130`. It performs **no network, native, signature, package, test or full-index operation**. It identifies concrete next evidence-recovery units that the root can assign to a single owner.

## First unit: 38 exact-revision recipes

The 51 installed binaries without referenced exact recipes belong to 38 origin+commit groups. The original metadata already fixes every aports commit. 31 groups also have a recorded main/community binary repository; their matching source path is a candidate pending authentication. Seven embedded-only groups have no source-repository field, so the JSON lists at most two fixed main/community candidates. Those candidates are not relabeled as known recipe locations.

Use the official Alpine GitLab file API at each full immutable commit. The exact request URLs are in `proposal.json`. At most 45 requests can yield 38 recipes, one request at a time, with a 600-second campaign cap and 24 MiB total response cap. Capture source bytes, origin/status/headers/timestamp, API content SHA256 and Git blob; fail on mismatched identity, permission/rate-limit errors, oversize or ambiguous content. No shell evaluation and no upstream source-archive download belong to this unit.

| Origin | Installed packages | Exact aports revision | Source path basis |
|---|---|---|---|
| ada | ada-libs | `77a44f3806414a82f5ade93b4541a61572c4dccb` | main candidate |
| alpine-base | alpine-release | `9ab452d70bdd82da9bb573e02c95d5ef0ba45892` | installed-rootfs candidate |
| alpine-baselayout | alpine-baselayout, alpine-baselayout-data | `5b1304f9d08f9bd7f8780f7d0cf47f99518b6a65` | installed-rootfs candidate |
| alpine-keys | alpine-keys | `b9f23becced4d7b3ccc0fa0f28530243ccd314a0` | installed-rootfs candidate |
| bash | bash | `052899da729dfcd14a202ddd63e5d5cc5e2fb533` | main candidate |
| brotli | brotli-libs | `e3aa9d35acbcb4c1f595629ed44299f586ccca59` | main candidate |
| bzip2 | libbz2 | `33283848034c9885d984c8e8697c645c57324938` | main candidate |
| c-ares | c-ares | `863067b6a03960f8a8c52f4b8f668f71601ea706` | main candidate |
| ca-certificates | ca-certificates, ca-certificates-bundle | `1c5642bff0a86736a8ae3a78f13977867add64ff` | installed-rootfs/main candidate |
| curl | libcurl | `b92ab102bb2a752ea3f69911889ebd462b801121` | main candidate |
| expat | libexpat | `17a850105cb64f89503b8f0735b3330a65830387` | main candidate |
| gcc | libgcc, libstdc++ | `21530a8b7b00b34c648a6b3744d461f32203a885` | main candidate |
| git | git, git-init-template | `f2a107417b574d025cbde2a6631fbc54017d6a85` | main candidate |
| hdrhistogram-c | hdrhistogram-c | `c10cb478eb9b04cdf5162fc9c2f8fa548b6c620f` | main candidate |
| icu | icu-data-full, icu-libs | `272562d96b1c5b44645b90b79985b1e9530fa1e3` | main candidate |
| libffi | libffi | `aa6e8637fb04989a94a2584544a9a161b17d42a0` | main candidate |
| libidn2 | libidn2 | `8240e09aa2fdd8f9979b2016be082273965aff0c` | main candidate |
| libpsl | libpsl | `6bd45b53fb316dc01bda59f5feaf1e127eb64f22` | main candidate |
| libunistring | libunistring | `30d9f19340385b2cd16eaf1cc6a9a8b30c4afe1c` | main candidate |
| llhttp | llhttp | `f8ea0625b480eb7768758762207fdd658f902bb2` | main candidate |
| mpdecimal | mpdecimal | `c0519b85456e9b838e3142e1d233aab0b433b476` | main candidate |
| musl | musl, musl-utils | `68e3a21a1aa6cc7d2b493f6dcf2e3489d85bccac` | installed-rootfs candidate |
| ncurses | libncursesw, libpanelw, ncurses-terminfo-base | `ab3642382454a22a21319ef99ee271d18233b069` | main candidate |
| nghttp2 | nghttp2-libs | `f1de02360edd4c640f0661262a930f4cad6c2c2f` | main candidate |
| nodejs | nodejs | `6bdcbceabf866c50d9253a5294be9cbe946b4288` | main candidate |
| npm | npm | `1f81e150c97ef27dfe07a8739fc128dc3bdab4c9` | community candidate |
| openssl | libcrypto3, libssl3 | `50ad5d792191f346db948d0ca6614c561e3d3b4b` | installed-rootfs candidate |
| pax-utils | scanelf | `b52be3442ea62ff9338745ccac4792fd4c57ab46` | installed-rootfs candidate |
| pcre2 | pcre2 | `da48785f59e5dda94cfe8e5017f13499dbde6e8d` | main candidate |
| py3-pip | py3-pip, py3-pip-pyc | `f9fb1b13f5dc2c04ee1f4659ca2600393581a6f0` | main candidate |
| python3 | pyc, python3, python3-pyc, python3-pycache-pyc0 | `576bdecb74452b7f9dbc0b7086d746880bf1afc6` | main candidate |
| readline | readline | `a854c03acdac188901fb012f7acbee70a36e8041` | main candidate |
| simdjson | simdjson | `b7fade88b70c4cc7f5df2803455a4e8a077b8a90` | main candidate |
| simdutf | simdutf | `0d437aedc7bf648482e2e693e5e93a4c280bd537` | main candidate |
| sqlite | sqlite-libs | `f8081b25590214e2695a4faa77c7892bd902a4e8` | main candidate |
| xz | xz-libs | `9d880e4d52b41141cc81ecd3e4ad39d7eb607923` | main candidate |
| zlib | zlib | `b2950bb0ed4be3c96c018350a4d1848316bf211c` | installed-rootfs candidate |
| zstd | zstd-libs | `feb6f46f38c5a25cb9b9cebb594733e9edea6be1` | main candidate |

Expected APKBUILD hashes and source-payload sizes are **unknown until the exact files are retrieved**. Binary APK byte counts are deliberately not used as source-size estimates. The Git commit supplies the requested revision; it does not by itself prove a successful source retrieval or a signed source attestation.

## Second unit: 30 already-enumerated BusyBox support inputs

The exact retained BusyBox APKBUILD and checksum metadata already identify 30 support/config filenames absent from the referenced ordinary-source manifest. `proposal.json` includes all 30 exact official file API URLs at commit `670c4c332e98ff2e88db95867c088c82161d1cf5` and their expected recipe SHA512 values. A separately assigned bounded recovery can verify those bytes without redownloading the existing source archive or reading vulnerability payloads.

Source sizes are not yet captured. Proposed caps are 1 MiB decoded per file, 8 MiB decoded total and 16 MiB API responses, 30 requests / 600 seconds. These are admission bounds, not measured sizes. Some inputs may apply only to sibling subpackages; recovering them does not itself prove per-subpackage source completeness or complete toolchain/notice coverage.

## Third candidate:complete apk-tools source archive

The exact authenticated recipe declares `apk-tools-v3.0.11.tar.gz` from the official Alpine GitLab archive endpoint. Its expected SHA512 is:

`2da8d8057f88363665732ec8091bb76fc4d6f032a1b9d8931e9c9cb18ea447da5ae9be88dfc2be1654639c897b3d5578d4eabdcf4e26baf72f3146798786b99b`

The existing source revision is `06d2fcf249ff45257f695d422c00aca108c4fb23`. The compressed archive size and whole SHA256 have not been captured. A separate bounded operation could request the recipe URL, require the exact declared SHA512, then retain its new whole SHA256 and bounded member manifest. Proposed caps are 32 MiB compressed, 128 MiB expanded including headers, 20,000 members and 192 MiB owned storage. It must not compile or run anything, substitute an archive after mismatch, or claim a deterministic APK rebuild.

## Remaining archives and notices

Once the 38 recipes are authenticated, the next bounded output is their exact declared source URLs/checksums, repository-local support and patch paths, computed/conditional uncertainties and a per-payload size/resource plan. Node/npm/Python and other APK-level labels do not expand bundled third-party source/notice inventories. Recovery can improve those records; legal and security acceptance remain separate.

## Existing tooling and ownership

The original pure package-database decoder and the frozen one-off projection can consume additional source-retention references later. The existing CycloneDX producer is Yams/CYaml-specific; the original Swipterm producer helper and GitHub artifact verifiers do not offer a generic aports collector. The smallest implementation is a bounded docs evidence collector using the already-established exact-ref API/body/SHA/Git-blob receipt format, with no new runtime, resolver, manager, updater service or workflow.

The root assigns one owner, controls any future network execution and owns private archival/publication. This proposal adds no dependency-manifest basename or shipping pin and does not mutate the frozen projection. All requests and payloads in this proposal remain **NOT_REQUESTED**.
