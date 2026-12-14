# Corresponding-source custody supplement — 2026-12-08

This additive report maps all 40 exact aports origin/commit groups for the 56 packages actually observed in the closed R6 runtime. It preserves the original runtime-apk-sbom.json and projection.py unchanged. The original report remains a historical snapshot; its missing-recipe fields are superseded only by the specific later custody evidence below.

## Observed recovery

All 40 exact APKBUILD identities are now retained: the original two plus the 38 official API captures from UNIT1. The read-only projection binds their bytes, SHA-256, Git blob IDs and exact aports revisions to the original installed package origin map. It consumes the 38 already-retained lexical observations and applies the same original lexical function to the two older recipes. No shell recipe is sourced, evaluated or executed.

The recipes expose 266 literal SHA-512/filename rows. Of these, 76 have referenced custody: the 74 BusyBox declared inputs (44 inherited historical manifest entries plus 30 new UNIT2 support captures), and the two apk-tools inputs (the inherited vendor patch receipt plus the UNIT3 original archive receipt). The remaining 190 rows lack custody in these referenced recovery closures: 39 archive filename hints, 93 patch filename hints and 58 other filename hints. These are lexical classifications, not selected build dependencies. Files such as extensionless upstream patch names can be in the other category.

UNIT3 authenticates the original apk-tools v3.0.11 archive against the recipe SHA-512 and its 21 retained source references. Its exact private archive is 406,958 bytes, SHA-256 6098fed5888a392bf5337a728a78ce1707a28cf9ec2650f078e29f21e9bc926f. UNIT2 retains all 30 ordinary support/config inputs with exact official API and recipe checksums. This supplement inherits those terminal receipts; it does not reread archives, patches, binaries, signatures or package indexes, or repeat their independent review.

## All origin groups

The count is the number of literal checksum rows captured. An absent checksum row or a zero unresolved count is not proof that build inputs are complete. Every row has full raw declaration and checksum detail in result/source-coverage.json.

| Origin | Observed installed packages | Literal checksum rows | Without referenced custody |
|---|---|---:|---:|
| ada | ada-libs 4.1.1-r0 | 2 | 2 |
| alpine-base | alpine-release 3.25.0-r0 | 0 | 0 |
| alpine-baselayout | alpine-baselayout 3.8.0-r0, alpine-baselayout-data 3.8.0-r0 | 14 | 14 |
| alpine-keys | alpine-keys 2.6-r0 | 18 | 18 |
| apk-tools | apk-tools 3.0.11-r0, libapk 3.0.11-r0 | 2 | 0 |
| bash | bash 5.3.9-r2 | 13 | 13 |
| brotli | brotli-libs 1.2.1-r0 | 3 | 3 |
| busybox | busybox 1.38.0-r9, busybox-binsh 1.38.0-r9, ssl_client 1.38.0-r9 | 74 | 0 |
| bzip2 | libbz2 1.0.8-r6 | 7 | 7 |
| c-ares | c-ares 1.34.9-r0 | 1 | 1 |
| ca-certificates | ca-certificates 20261020-r0, ca-certificates-bundle 20261020-r0 | 1 | 1 |
| curl | libcurl 8.23.0-r0 | 1 | 1 |
| expat | libexpat 2.11.0-r0 | 1 | 1 |
| gcc | libgcc 15.2.0-r9, libstdc++ 15.2.0-r9 | 46 | 46 |
| git | git 2.56.1-r0, git-init-template 2.56.1-r0 | 3 | 3 |
| hdrhistogram-c | hdrhistogram-c 0.12.1-r0 | 1 | 1 |
| icu | icu-data-full 78.3-r0, icu-libs 78.3-r0 | 8 | 8 |
| libffi | libffi 3.8.2-r1 | 4 | 4 |
| libidn2 | libidn2 2.3.8-r0 | 1 | 1 |
| libpsl | libpsl 0.21.5-r3 | 1 | 1 |
| libunistring | libunistring 1.4.2-r0 | 1 | 1 |
| llhttp | llhttp 9.4.4-r0 | 1 | 1 |
| mpdecimal | mpdecimal 4.0.1-r0 | 1 | 1 |
| musl | musl 1.2.6-r7, musl-utils 1.2.6-r7 | 15 | 15 |
| ncurses | libncursesw 6.6_p20261114-r0, libpanelw 6.6_p20261114-r0, ncurses-terminfo-base 6.6_p20261114-r0 | 2 | 2 |
| nghttp2 | nghttp2-libs 1.71.0-r0 | 1 | 1 |
| nodejs | nodejs 26.13.1-r1 | 17 | 17 |
| npm | npm 12.2.3-r0 | 3 | 3 |
| openssl | libcrypto3 3.5.10-r0, libssl3 3.5.10-r0 | 2 | 2 |
| pax-utils | scanelf 1.3.11-r0 | 1 | 1 |
| pcre2 | pcre2 10.49-r0 | 1 | 1 |
| py3-pip | py3-pip 26.2.1-r1, py3-pip-pyc 26.2.1-r1 | 2 | 2 |
| python3 | pyc 3.14.10-r1, python3 3.14.10-r1, python3-pyc 3.14.10-r1, python3-pycache-pyc0 3.14.10-r1 | 4 | 4 |
| readline | readline 8.3.3-r1 | 6 | 6 |
| simdjson | simdjson 5.2.0-r0 | 1 | 1 |
| simdutf | simdutf 9.4.0-r0 | 1 | 1 |
| sqlite | sqlite-libs 3.54.1-r0 | 2 | 2 |
| xz | xz-libs 5.8.5-r0 | 1 | 1 |
| zlib | zlib 1.4-r0 | 1 | 1 |
| zstd | zstd-libs 1.6.0-r1 | 2 | 2 |

## Interpretation and remaining obligations

The inherited lexer deliberately does not evaluate shell scope or expressions. It captures selected column-zero assignments, so an indented assignment or a different field name may be absent. scope-notes.json binds concrete original examples: alpine-keys constructs source in a loop; alpine-release generates files in recipe functions; gcc changes package/build behavior through BOOTSTRAP and cross-toolchain variables; openssl composes host/build dependencies through separate fields. These cases remain explicit uncertainties, not empty or accepted source sets.

The report preserves package license expressions and original raw license/build/dependency declarations without normalization. Complete license/notice texts, component attribution, exact compiler/linker/abuild versions, generated inputs, flags and transitive build-tool sources remain unestablished. A recipe checksum binds declared bytes; it does not prove that all corresponding-source obligations are covered, that the source reproduced the installed package, or that distribution is cleared. The original SBOM keeps the actual package/installed/runtime evidence; this supplement does not reconstruct an alternate package solver or manager.

The 40-origin map includes filename metadata for existing recipe patches only. It performs no vulnerability analysis, patch retrieval, patch execution or reproducer work. Every legal, security, product, G0 and distribution acceptance flag remains false.

## Proposed next unit: original zlib 1.4 source

The installed zlib 1.4-r0 maps to exact aports b2950bb0ed4be3c96c018350a4d1848316bf211c. Its 989-byte APKBUILD has SHA-256 f03e134596ecd53717a25715fd7b7616a0ad42a151246ee9c2a06242370ec51b and Git blob 0a564069962027b16ec48ec2efd4747623be2642. There is one source assignment, one literal pkgver=1.4 and one checksum row. A documented direct substitution yields the original URL https://zlib.net/fossils/zlib-1.4.tar.gz. No shell evaluation is needed. No local patch/support filename is declared in this recipe.

The exact original SHA-512 is 13f02285da85956ff722d814695b96807aff7a511ebf4b6d98cf708c353920666093cc18b6653cd7992c8e75c103f7b4baf2de3a105c2db9dcd62bab2c940859. Archive and expanded sizes are unknown. The proposed 8 MiB compressed, 64 MiB expanded (including headers), 10,000 members, 96 MiB owned storage and 600-second limits are caps, not measured sizes.

The next source-only preparation will reuse UNIT3 single-request/hash-before-parse/non-extracting tar custody. It requires one original HTTPS URL, no redirect/retry/alternate and no execution/build. It must retain the actual original notice/license members discovered in the archive. A release tarball has no assumed Git PAX revision, and no such identity will be invented. There is no authorized network operation in this supplement. See result/next-unit-proposal.json.

## Reproduction and custody

extend_source_coverage.py reads only fixed immutable Git text snapshots: original evidence 24aa7058009ff57c1d0363cb8846a91b1dff87ae and UNIT2 result f5d14b95f455c9ce60b30e404dafee34d3447e6c. input-manifest.json binds 122 inputs with Git commit/path/blob/SHA-256/bytes. The single reader invocation at 21:28:32 UTC exited 0 with empty stderr; its stdout and execution identity are retained. No tests, native/package runs, network, archive parsing or source execution took place.

To reproduce this read-only supplement in a fresh output directory, invoke the retained reader with --repository pointing at a Git repository containing those exact commits and --output pointing at an absent path. Do not replace historical results in place.
