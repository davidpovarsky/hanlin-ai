# R6 installed APK inventory and declared-license projection

This report projects the **56 APK identities actually installed** by the closed original0804 R6 compatibility operation: **16 embedded in the authenticated Alpine rootfs and 40 downloaded by the original guest apk client**. The 40 captured APK archives total **65,581,656 bytes**. It does not rerun the guest, package manager, signature verification, dependency solver, full indexes or binary hashing.

The custom JSON is an evidence projection, not a standardized SPDX/CycloneDX attestation or distribution approval. All license expressions and dependency declarations are retained exactly as recorded. G0, legal, security, device, product and distribution acceptance remain false.

## Evidence basis

- Closed source evidence: `e059cdf1c69c176b98938e343053ac49380461c9`.
- Actual operation: `job_c81fb48d6e58`, controller `a57e71263429906c7dd95b1124313a82b0833cab`.
- Actual final database: `../functional-compatibility-run-r6-20261208/raw/final-db`.
- Actual final original query: `../functional-compatibility-run-r6-20261208/raw/apk-installed.stdout`; all 56 records retain `status: ["installed"]`.
- The later `authenticated-package-payloads.json` supplies the 40 whole-APK SHA256 values. Each is cross-linked to the actual install gate and closed private-payload manifest by filename, size and hash, without reading the APKs again.
- The earlier `original-solver-admission.json` and frozen catalog still say `NOT_DOWNLOADED`. Those historical records are unchanged.
- The 16 embedded identities match the existing rootfs SBOM, initial installed DB and actual before/after source-custody receipt. Separate APK archives and whole-APK hashes were not captured for those 16.

The original pure `compatibility_contract.parse_database` reads the installed database. Its other runtime/admission functions are not called. The existing `verify-swiftpm-update.py` CycloneDX generator emits a Yams/CYaml-specific component set and is not used for this APK projection. `projection.py` performs only bounded text reads and equality assertions against the closed Git snapshot. `input-manifest.json` records every text input and its Git/SHA identity.

## Inventory

| Package | Version | Acquisition | Declared license, verbatim | Origin |
|---|---|---|---|---|
| ada-libs | 4.1.1-r0 | R6 download | ( Apache-2.0 OR MIT ) AND CC0-1.0 | ada |
| alpine-baselayout | 3.8.0-r0 | rootfs | GPL-2.0-only | alpine-baselayout |
| alpine-baselayout-data | 3.8.0-r0 | rootfs | GPL-2.0-only | alpine-baselayout |
| alpine-keys | 2.6-r0 | rootfs | MIT | alpine-keys |
| alpine-release | 3.25.0-r0 | rootfs | MIT | alpine-base |
| apk-tools | 3.0.11-r0 | rootfs | GPL-2.0-only | apk-tools |
| bash | 5.3.9-r2 | R6 download | GPL-3.0-or-later | bash |
| brotli-libs | 1.2.1-r0 | R6 download | MIT | brotli |
| busybox | 1.38.0-r9 | rootfs | GPL-2.0-only | busybox |
| busybox-binsh | 1.38.0-r9 | rootfs | GPL-2.0-only | busybox |
| c-ares | 1.34.9-r0 | R6 download | MIT | c-ares |
| ca-certificates | 20261020-r0 | R6 download | MPL-2.0 AND MIT | ca-certificates |
| ca-certificates-bundle | 20261020-r0 | rootfs | MPL-2.0 AND MIT | ca-certificates |
| git | 2.56.1-r0 | R6 download | GPL-2.0-only | git |
| git-init-template | 2.56.1-r0 | R6 download | GPL-2.0-only | git |
| hdrhistogram-c | 0.12.1-r0 | R6 download | BSD-2-Clause | hdrhistogram-c |
| icu-data-full | 78.3-r0 | R6 download | ICU | icu |
| icu-libs | 78.3-r0 | R6 download | ICU | icu |
| libapk | 3.0.11-r0 | rootfs | GPL-2.0-only | apk-tools |
| libbz2 | 1.0.8-r6 | R6 download | bzip2-1.0.6 | bzip2 |
| libcrypto3 | 3.5.10-r0 | rootfs | Apache-2.0 | openssl |
| libcurl | 8.23.0-r0 | R6 download | curl | curl |
| libexpat | 2.11.0-r0 | R6 download | MIT | expat |
| libffi | 3.8.2-r1 | R6 download | MIT | libffi |
| libgcc | 15.2.0-r9 | R6 download | GPL-2.0-or-later AND LGPL-2.1-or-later | gcc |
| libidn2 | 2.3.8-r0 | R6 download | GPL-2.0-or-later OR LGPL-3.0-or-later | libidn2 |
| libncursesw | 6.6_p20261114-r0 | R6 download | X11 | ncurses |
| libpanelw | 6.6_p20261114-r0 | R6 download | X11 | ncurses |
| libpsl | 0.21.5-r3 | R6 download | MIT | libpsl |
| libssl3 | 3.5.10-r0 | rootfs | Apache-2.0 | openssl |
| libstdc++ | 15.2.0-r9 | R6 download | GPL-2.0-or-later AND LGPL-2.1-or-later | gcc |
| libunistring | 1.4.2-r0 | R6 download | GPL-2.0-or-later OR LGPL-3.0-or-later | libunistring |
| llhttp | 9.4.4-r0 | R6 download | MIT | llhttp |
| mpdecimal | 4.0.1-r0 | R6 download | BSD-2-Clause | mpdecimal |
| musl | 1.2.6-r7 | rootfs | MIT | musl |
| musl-utils | 1.2.6-r7 | rootfs | MIT AND BSD-2-Clause AND GPL-2.0-or-later | musl |
| ncurses-terminfo-base | 6.6_p20261114-r0 | R6 download | X11 | ncurses |
| nghttp2-libs | 1.71.0-r0 | R6 download | MIT | nghttp2 |
| nodejs | 26.13.1-r1 | R6 download | MIT | nodejs |
| npm | 12.2.3-r0 | R6 download | Artistic-2.0 | npm |
| pcre2 | 10.49-r0 | R6 download | BSD-3-Clause | pcre2 |
| py3-pip | 26.2.1-r1 | R6 download | MIT | py3-pip |
| py3-pip-pyc | 26.2.1-r1 | R6 download | MIT | py3-pip |
| pyc | 3.14.10-r1 | R6 download | PSF-2.0 | python3 |
| python3 | 3.14.10-r1 | R6 download | PSF-2.0 | python3 |
| python3-pyc | 3.14.10-r1 | R6 download | PSF-2.0 | python3 |
| python3-pycache-pyc0 | 3.14.10-r1 | R6 download | PSF-2.0 | python3 |
| readline | 8.3.3-r1 | R6 download | GPL-3.0-or-later | readline |
| scanelf | 1.3.11-r0 | rootfs | GPL-2.0-only | pax-utils |
| simdjson | 5.2.0-r0 | R6 download | Apache-2.0 OR MIT | simdjson |
| simdutf | 9.4.0-r0 | R6 download | Apache-2.0 OR MIT | simdutf |
| sqlite-libs | 3.54.1-r0 | R6 download | blessing | sqlite |
| ssl_client | 1.38.0-r9 | rootfs | GPL-2.0-only | busybox |
| xz-libs | 5.8.5-r0 | R6 download | GPL-2.0-or-later AND 0BSD AND Public-Domain AND LGPL-2.1-or-later | xz |
| zlib | 1.4-r0 | rootfs | Zlib | zlib |
| zstd-libs | 1.6.0-r1 | R6 download | BSD-3-Clause OR GPL-2.0-or-later | zstd |

All architectures are `aarch64`. The JSON additionally preserves exact origin commits, descriptions, homepage and maintainer declarations, build epochs, original header fields, declared sizes, control checksums and all 40 later whole-archive identities.

## Declared licenses

The 56 records contain **22 distinct verbatim expressions**. Parentheses and `AND`/`OR` are preserved; no expression is rewritten or interpreted as a legal clearance.

| Verbatim expression | Packages |
|---|---:|
| ( Apache-2.0 OR MIT ) AND CC0-1.0 | 1 |
| Apache-2.0 | 2 |
| Apache-2.0 OR MIT | 2 |
| Artistic-2.0 | 1 |
| BSD-2-Clause | 2 |
| BSD-3-Clause | 1 |
| BSD-3-Clause OR GPL-2.0-or-later | 1 |
| GPL-2.0-only | 10 |
| GPL-2.0-or-later AND 0BSD AND Public-Domain AND LGPL-2.1-or-later | 1 |
| GPL-2.0-or-later AND LGPL-2.1-or-later | 2 |
| GPL-2.0-or-later OR LGPL-3.0-or-later | 2 |
| GPL-3.0-or-later | 2 |
| ICU | 2 |
| MIT | 13 |
| MIT AND BSD-2-Clause AND GPL-2.0-or-later | 1 |
| MPL-2.0 AND MIT | 2 |
| PSF-2.0 | 4 |
| X11 | 3 |
| Zlib | 1 |
| blessing | 1 |
| bzip2-1.0.6 | 1 |
| curl | 1 |

## Dependency and artifact meaning

The projection retains **137 declared dependency tokens**, plus `provides`, `install-if`, replacement and provider-priority fields. Raw strings and split tokens are both present. It does not resolve these to new edges or select providers. The actual original apk transaction remains the execution evidence; this report is not another solver.

`C:Q1` is the APK control identity. It is explicitly separate from each downloaded file’s whole-archive SHA256. The 16 embedded packages have `archiveSHA256: null` and rootfs/database provenance. The actual installed query omits numeric zero for `pyc` and `python3-pyc`; the original DB/catalog zero remains explicit and the field-presence flag records that omission. Declared installed sizes are metadata, not a fresh disk measurement.

## Exact retained source coverage and remaining gaps

The 56 binaries form **40 origin+aports-commit groups**. Referenced exact recipes are retained for **2 origins / 5 binaries**; **38 origins / 51 binaries** have their origin and aports commit recorded but no exact retained recipe/source closure established by the evidence used here. An origin commit is a lookup identity, not proof that its complete source has been retained.

| Origin | Installed packages covered | Retained evidence | Remaining gap |
|---|---|---|---|
| busybox | busybox, busybox-binsh, ssl_client | Exact APKBUILD, existing source-archive authentication receipt, declared input checksums and existing manifest | 74 declared input names; 44 represented in that manifest, 30 not represented. Complete subpackage-relevant input/toolchain/notices closure and APK reproduction remain unestablished. |
| apk-tools | apk-tools, libapk | Exact APKBUILD, checksum-bound vendor patch, selected original source and LICENSE receipt |The recipe’s complete original source archive is not retained in this lane; selected source files do not replace it. Build dependency/toolchain and notice closure remain unestablished. |

BusyBox’s existing receipt binds the 2,695,723-byte `busybox-1.38.0.tar.bz2` to SHA256 `34f9ea6ff8636f2c9241153b9114eefa9e65674a45318ae1ef95bb5f31c53bb2` and reports the APKBUILD SHA512 comparison. This projection inherits that result and does not open or rehash the archive. Counts of represented inputs come only from the existing ordinary-source manifest; no patch contents or vulnerability fixtures were read.

The 30 declared BusyBox filenames not represented in that manifest are:

- `acpid-poweroff.sh`
- `acpid.initd`
- `acpid.logrotate`
- `bbsuid.c`
- `busyboxconfig-extras`
- `crond.confd`
- `crond.initd`
- `dad.if-up`
- `default.script`
- `dnsd.initd`
- `httpd.confd`
- `httpd.initd`
- `inetd.initd`
- `klogd.confd`
- `klogd.initd`
- `loadkmap.confd`
- `loadkmap.initd`
- `mdev.initd`
- `ntpd.confd`
- `ntpd.initd`
- `rdate.confd`
- `rdate.initd`
- `securetty`
- `ssl_client.c`
- `syslog.confd`
- `syslog.initd`
- `udhcpc.conf`
- `udhcpd.initd`
- `watchdog.confd`
- `watchdog.initd`

Some of these inputs may apply only to sibling subpackages. This projection does not claim that every missing filename is required by each of the three installed subpackages, or that every declared license has identical source obligations. It records the incomplete evidence precisely; a distribution-specific source/notice review is still required.

For every other origin, `originGroups` retains the exact origin+commit and affected package names. Exact recipe contents, complete source archive hashes and patches, license texts/notices, build dependencies and build environment are not established in the referenced evidence. Bundled language/runtime components are not expanded from APK-level metadata. No external source download was attempted.

## Owned workload inputs outside the 56 APKs

The local npm package and Python wheel are two authored compatibility inputs named `hanlin-compat-fixture` version 1.0.0, with MIT declared by their authoring metadata. They are listed separately and excluded from the 56 APK count. Their source/fixture-manifest identities and actual successful tool results are inherited from R6. npm used an offline local pack/install/import; pip used `--no-index --no-deps` into a private target. No registry package or global host installation is added by this projection.

The wheel SHA256 comes from the already-closed fixture manifest; its binary is not opened again. The locally generated npm tarball has no newly invented whole-file SHA256. Neither fixture closes the third-party source/license graph of the npm or Python APK itself.

## Files and reproducibility

- `runtime-apk-sbom.json`:56 components, 40 origin groups, 22 license-expression groups, declaration records, provenance and explicit limitations.
- `projection.py`:one-off stdlib reader using the original pure DB parser.
- `schema.md`:field and null/status meanings.
- `input-manifest.json`:exact text inputs against the closed source snapshot.
- `execution.json`:this projection’s own execution, script identity and checked counts; no native/test execution.
- `manifest.json`:identities of authored projection artifacts.

To reproduce in a checkout containing the closed base Git object, invoke the script with an explicit repository and a new output directory. It refuses to overwrite existing projection output and fails on changed consumed metadata. There is no network, package-management or runtime path.

```sh
python3 projection.py --repository /absolute/hanlin-checkout --output /absolute/new-projection-output
```

This report changes no upstream source, product dependency, shipping pin or policy. No legal/security approval or broader functional acceptance follows from the inventory.
