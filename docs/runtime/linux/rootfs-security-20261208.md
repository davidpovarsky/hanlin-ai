# Alpine 3.25 rootfs vendor security coverage — 2026-12-08

Status: **vendor branch data is present; BusyBox dispositions remain unresolved; security and distribution acceptance are false.** This audit closes the question of whether official Alpine 3.25 vendor data exists. It does not turn empty OSV results into a clean security result and does not approve the rootfs for product distribution.

Conversation: `conv-ff770f81be75451e8b0afb40f1d7e7da`.

## Exact assessed input

The retained SBOM contains **16 aarch64 binary packages from 10 source origins**. It was copied byte-for-byte from `Scripts/Runtime/linux-poc/evidence/20261208/upstream/alpine-rootfs-sbom.json` at admission commit `21679cb3f5c41e98d94f080499b63420b142e787`; it is 4,365 bytes, SHA-256 `d63ee8d2c48a0c4e730c87ec439b7d45a876cd9386903733f4f77852d985a42b`. The existing upstream receipt binds it to [Alpine's official 3.25.0 aarch64 minirootfs](https://dl-cdn.alpinelinux.org/alpine/v3.25/releases/aarch64/alpine-minirootfs-3.25.0-aarch64.tar.gz), 4,043,683 bytes, SHA-256 `d5b86450b26f7c28fd3a9384615e5b7054d1fb16addcabd8444478598dfb7672`.

This assessment reused the retained SBOM and rootfs identity. It did not download the image again, repeat its signature verification, install packages, execute a guest, rebuild BusyBox, query OSV, or run another native benchmark. The fresh operations were bounded public HTTP source retrieval and offline evidence analysis.

## Official coverage and freshness

The [official secdb index](https://secdb.alpinelinux.org/) and [3.25 directory](https://secdb.alpinelinux.org/v3.25/) both include the selected branch. At 12:06:26 UTC on 2026-12-08, both [main.json](https://secdb.alpinelinux.org/v3.25/main.json) and [community.json](https://secdb.alpinelinux.org/v3.25/community.json) returned HTTP 200, described distroversion `v3.25`, and included `aarch64` in their architecture lists.

| Source | Retained bytes | Records | HTTP Last-Modified | SHA-256 |
| --- | ---: | ---: | --- | --- |
| Main secdb | 101,357 | 304 source packages | 2026-12-04 12:19:36 GMT | `ed72d46e92e142bd7f981ea0aaafbde55b0e1b98a3e334df448bc53eb03976c7` |
| Community secdb | 187,027 | 521 source packages | 2026-12-08 11:40:45 GMT | `f886db0bcbc0cd3ca5d0e1e7f94afef07be4ad7a8888871d2e5cce323e7e389b` |
| Main potential-vulnerability tracker | 1,301,810 | 98 advisory objects | Not supplied | `107a022d48a6ed26010533de92468254924fe1125311dca63ca3aca2e74808e1` |

The [Alpine security tracker](https://security.alpinelinux.org/) documents JSON-LD negotiation. The initial unqualified HTML request returned HTTP 406 and is retained. Requests using `Accept: application/ld+json` captured the tracker index and the [3.25-main collection](https://security.alpinelinux.org/branch/3.25-main) at 12:07:54–12:08:00 UTC. The tracker combines upstream vulnerability metadata with Alpine packaging and secfixes data; it reports *potential* vulnerabilities and may lag packaging changes. A fixed-version feed is not an exhaustive inventory of unresolved vulnerabilities.

The community tracker GET did not produce a retained body within the 2 MiB bound; its receipt records a nonspecific assertion failure. A subsequent HEAD returned HTTP 200 and `Content-Length: 32506020`, independently confirming that the complete JSON-LD response exceeds the bound. The community **fixed-version feed** is retained and contains none of these ten origins. Community **potential-vulnerability coverage remains unavailable** in this assessment. No inference of cleanliness is made from that gap.

The [official release support table](https://alpinelinux.org/releases/) lists v3.25 as released 2026-12-03, with the main support end 2028-11-01. Its currently supported repository column includes main and community. The site's separate policy states that community normally receives support only until the next stable release; the main end date is not a promise of equal community coverage.

## Source-origin mapping

Five of the ten source origins have records in main secdb. Five have no record in either retained fixed-version feed. The complete matching raw records are in [target-records.json](rootfs-security-20261208/target-records.json); the machine-readable mapping is in [assessment.json](rootfs-security-20261208/assessment.json).

Version equality is exact string equality. **Historical APK version ordering was not evaluated.** No general SemVer or Python package-version comparator was substituted for Alpine's version rules. A recorded fix at the installed version addresses only the listed advisory IDs; it does not clear the entire package. The vendor's special version `0` convention denotes not-affected exceptions for its listed IDs, and those entries remain separate from normal fixes. The [Alpine apk-tools discussion explaining the convention](https://lists.alpinelinux.org/~alpine/apk-tools/%3C20241116073528.75a751c2%40gmacedo.com%3E) is retained. A failed attempt to fetch an apk-tools version document returned 404 and remains evidence of that failed lookup, not a source used to assert ordering.

| Source origin | Binary packages | Installed version | Main secdb coverage | Exact-version fixes | Main tracker at the exact version |
| --- | --- | --- | --- | --- | --- |
| alpine-base | alpine-release | 3.25.0-r0 | No record; coverage absent | No exact-version fix entry | No exact-version record in retained main collection; not a clean result |
| alpine-baselayout | alpine-baselayout, alpine-baselayout-data | 3.8.0-r0 | No record; coverage absent | No exact-version fix entry | No exact-version record in retained main collection; not a clean result |
| alpine-keys | alpine-keys | 2.6-r0 | No record; coverage absent | No exact-version fix entry | No exact-version record in retained main collection; not a clean result |
| apk-tools | apk-tools, libapk | 3.0.11-r0 | 2 version entries / 2 CVE IDs | No exact-version fix entry | No exact-version record in retained main collection; not a clean result |
| busybox | busybox, busybox-binsh, ssl_client | 1.38.0-r9 | 16 version entries / 31 CVE IDs | 1.38.0-r9: CVE-2026-140044 | 3 exact-version potential records; one has source backport evidence |
| ca-certificates | ca-certificates-bundle | 20261020-r0 | No record; coverage absent | No exact-version fix entry | No exact-version record in retained main collection; not a clean result |
| musl | musl, musl-utils | 1.2.6-r7 | 7 version entries / 7 CVE IDs | No exact-version fix entry | No exact-version record in retained main collection; not a clean result |
| openssl | libcrypto3, libssl3 | 3.5.10-r0 | 47 version entries / 119 CVE IDs | 3.5.10-r0: CVE-2026-84785, CVE-2026-84786, CVE-2026-107494, CVE-2026-120666, CVE-2026-121482 | No exact-version record in retained main collection; not a clean result |
| pax-utils | scanelf | 1.3.11-r0 | No record; coverage absent | No exact-version fix entry | No exact-version record in retained main collection; not a clean result |
| zlib | zlib | 1.4-r0 | 6 version entries / 8 CVE IDs | 1.4-r0: CVE-2026-4738 | No exact-version record in retained main collection; not a clean result |

Source-origin mapping alone does not prove that a source-component flaw is reachable through every subpackage. In particular, the three BusyBox source-origin entries do not establish that standalone `ssl_client` has the shell or AWK flaw.

## BusyBox: three exact vendor records, one verified source backport

Every retained advisory below has a state for **`busybox/1.38.0-r9`, repository `3.25-main`, `fixed: false`**. Matching uses both the source origin/version URL and the repository, not a substring in a generic CPE. The tracker supplies score 0 with no CVSS vector; severity is therefore **unknown**, not zero risk.

| Advisory | Vendor-described component | Evidence disposition |
| --- | --- | --- |
| [CVE-2026-38753](https://security.alpinelinux.org/vuln/CVE-2026-38753) | `awk_sub()` in `editors/awk.c`; memory-safety issue with crafted AWK input | Vendor potential-vulnerability record retained; patched-code applicability and exploitability unverified. |
| [CVE-2026-38754](https://security.alpinelinux.org/vuln/CVE-2026-38754) | `ifsbreakup()` in `shell/ash.c` | **Affirmative source backport evidence** conflicts with the unresolved vendor record; needs explicit security disposition or vendor correction. Not labeled a confirmed vulnerability. |
| [CVE-2026-38755](https://security.alpinelinux.org/vuln/CVE-2026-38755) | `evalcommand()` in `shell/ash.c`; memory-safety issue with crafted input | Vendor potential-vulnerability record retained; patched-code applicability and exploitability unverified. |

The pinned SBOM packaging commit is `670c4c332e98ff2e88db95867c088c82161d1cf5`. The [original APKBUILD](https://github.com/alpinelinux/aports/blob/670c4c332e98ff2e88db95867c088c82161d1cf5/main/busybox/APKBUILD) declares 1.38.0-r9 and copies `busyboxconfig` into the dynamic build. That exact configuration enables `CONFIG_ASH=y` and `CONFIG_AWK=y`. This is packaging-source evidence; this audit did not independently reconstruct the installed binary's feature configuration.

The same APKBUILD includes `0040-ash-fix-out-of-bounds-read-in-ifsbreakup.patch`. Its recorded SHA-512 matches the fetched patch bytes. CVE-2026-38754's retained advisory object directly references the [upstream v3 fix](https://lists.busybox.net/pipermail/busybox/2026-June/092360.html). The complete unified diff in that reference equals the packaged patch after narrowly documented normalization: HTML decoding, removal of abbreviated `index` metadata and the mail signature, and trailing-whitespace normalization. Every filename header and hunk is retained in the two normalized diff artifacts.

The current APKBUILD records a separate `CVE-2026-140044` fix at 1.38.0-r9. That identifier is not silently merged with CVE-2026-38754. The source comparison establishes that the advisory-linked repair is present in the declared package source; it does **not** establish CVE alias identity, binary reproducibility, exploit resistance, or approval to override the tracker. See [busybox-backport-check.json](rootfs-security-20261208/busybox-backport-check.json), its original HTTP bodies, and both normalized diffs.

## Required evidence before security admission

1. Resolve the two remaining BusyBox records against the exact package source and binary, using an upstream fix, a vendor-supported update, or a justified affected/not-affected disposition. An empty OSV response is insufficient.
2. Review the CVE-2026-38754 backport evidence against the actual shipped package and record the responsible security decision. Preserve the vendor conflict and the distinct CVE-2026-140044 identifier until resolved.
3. For any changed rootfs, retain its new official origin/signature/digest, package manifest and notices; repeat the applicable functionality and security tests against the new identity. Do not silently substitute an unmeasured image.
4. Preserve missing-origin and community-tracker coverage limits. Broader kernel, producer, toolchain, Apple sandbox, product authorization and physical-device gates remain separate.

No security acceptance, distribution acceptance, production adapter enablement or TestFlight release follows from this report.

## Reproduction and raw evidence

[analyze_rootfs_vendor.py](rootfs-security-20261208/analyze_rootfs_vendor.py) runs offline against these retained bytes. It checks HTTP body sizes and hashes, the exact SBOM identity, branch/repository/architecture metadata, all 16 package mappings, exact tracker states, the APKBUILD patch SHA-512, and the complete normalized patch comparison. Its original command, exit status, script hash, stdout and stderr are retained. It does not replace a general vulnerability scanner or APK version evaluator.

```sh
python3 docs/runtime/linux/rootfs-security-20261208/analyze_rootfs_vendor.py
```

Every HTTP response includes its original body, source URL, request time, HTTP status and available headers in a paired receipt. Failed attempts remain retained. `manifest.json` binds the report and all evidence files; the final closeout verifies the committed Git blobs against that manifest. The original secdb snapshots are attributed to the Alpine Linux project under its [CC BY-SA 4.0 database license](https://secdb.alpinelinux.org/license.txt), retained as `http/secdb-license.body`. Separately sourced BusyBox/Alpine packaging pages retain their own source attribution; this data-license statement is not a legal clearance for the product or every source file.
