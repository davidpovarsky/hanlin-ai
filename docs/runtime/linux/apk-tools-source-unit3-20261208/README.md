# Original apk-tools source custody — UNIT3

This is a frozen collector proposal for one original source archive. No network request, archive download, signature verification, package operation, test, build or guest execution has occurred in this unit.

## Exact source binding

The retained original aports APKBUILD at commit `2352a603e541c6c9f08c6099c8c101178779fb7d` has SHA-256 `eff4d1ad46df74b6a87d7c89b597535f01141b41801ebd1487dcfc526b439054`. Its official API bytes, decoded recipe and Git blob agree. The version is 3.0.11 and its source expression resolves directly to:

`https://gitlab.alpinelinux.org/alpine/apk-tools/-/archive/v3.0.11/apk-tools-v3.0.11.tar.gz`

The recipe declares the exact SHA-512 in `plan.json`. The retained original tag API maps v3.0.11 to `06d2fcf249ff45257f695d422c00aca108c4fb23`. The tag body contains signature text; this unit does not verify that signature or claim a signed source attestation.

The frozen proposal and references are bound to commit `fe523a7b137c0f84faa3c6e42e0fc3b23a4220a4`. `reference-bindings.json` records their canonical paths, Git blob IDs, sizes and SHA-256 values, plus 21 retained original source/LICENSE member identities. References are read from immutable Git objects without changing their worktree.

## Single authorized operation, pending review

Root must review the collector and plan before authorizing the network operation. Dispatch must supply this proposal's exact frozen commit and plan SHA-256:

```text
/Applications/Xcode.app/Contents/Developer/usr/bin/python3   /Users/m1/builds/hanlin-linux-ci-controls-ff770f81/docs/runtime/linux/apk-tools-source-unit3-20261208/collect_apk_tools_source.py   --execute-authorized-once   --expected-commit <reviewed-frozen-commit>   --expected-plan-sha256 <reviewed-plan-sha256>
```

The outer operation has a 600-second deadline. Internal work stops by 570 seconds, reserving at most 30 seconds for bounded receipt closeout; the one HTTP request has a separate 120-second ceiling. No new native process or build is involved.

The private output path must be absent. A created marker prevents reuse after success or failure. The collector verifies a clean exact controller commit and byte equality of its three frozen inputs before the network call. It makes one direct TLS-verified request, does not follow redirects, and does not retry. HTTP errors retain a bounded received body prefix and identify whether it is incomplete.

## Archive and custody limits

The compressed response is limited to 32 MiB, total gzip expansion including tar/PAX headers and padding to 128 MiB, and both physical headers and logical members to 20,000. The private storage envelope is 192 MiB. Inventory and retained notice text have separate 8 MiB and 4 MiB caps.

Only after the recipe SHA-512 matches does the collector qualify the new whole SHA-256 and inspect the archive. A temporary decompressed tar is read as a container and then closed; no member is extracted into the filesystem. The physical pass checks headers, sizes, format and end markers. Logical inspection rejects duplicate or unsafe names and sparse formats. Safe links are recorded without following them; paths nested beneath links are refused. Regular members are hashed, and all 21 previously retained original source/LICENSE files must match. A present global archive commit comment must equal the retained original revision.

License/NOTICE/COPYING text, if present and within the explicit caps, is retained under generated private filenames with its original archive path and digest. This is source custody; it does not clear redistribution, prove a deterministic build, or establish complete downstream source/toolchain closure.

The archive and any failure bytes stay private. Root alone owns archival and publication. This unit does not overlap the 38-recipe collector, BusyBox support inputs, or the stopped AWK lane, and it changes no runtime, package manager, lock, workflow or product source.
