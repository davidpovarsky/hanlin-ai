#!/usr/bin/env python3
"""Reproduce the bounded, offline Alpine vendor coverage assessment.

This consumes retained public data. It does not fetch, execute a guest, compare
arbitrary APK versions, grant a security exception, or approve distribution.
"""
from collections import defaultdict
from pathlib import Path
import hashlib
import html
import json
import re

ROOT = Path(__file__).resolve().parent
SBOM_SHA = "d63ee8d2c48a0c4e730c87ec439b7d45a876cd9386903733f4f77852d985a42b"
ROOTFS_SHA = "d5b86450b26f7c28fd3a9384615e5b7054d1fb16addcabd8444478598dfb7672"
APORTS_COMMIT = "670c4c332e98ff2e88db95867c088c82161d1cf5"


def digest(data):
    return hashlib.sha256(data).hexdigest()


def read_bytes(path, bound=2 * 1024 * 1024):
    resolved = (ROOT / path).resolve()
    if ROOT not in resolved.parents or not resolved.is_file():
        raise ValueError("invalid retained evidence path: " + path)
    if resolved.stat().st_size > bound:
        raise ValueError("retained evidence exceeds size bound: " + path)
    return resolved.read_bytes()


def read_json(path):
    return json.loads(read_bytes(path), parse_constant=lambda value: (_ for _ in ()).throw(ValueError(value)))


def write_json(path, value):
    (ROOT / path).write_text(json.dumps(value, indent=2, sort_keys=True) + "\n")


def normalized_diff(text):
    lines = text[text.index("diff --git "):].splitlines()
    result = []
    for line in lines:
        if line.rstrip() == "--":
            break  # Mail signature, not the --- filename header.
        if line.startswith("index "):
            continue  # Same Git blob IDs, printed at different abbreviation lengths.
        result.append(line.rstrip())
    return "\n".join(result).strip() + "\n"


def main():
    receipts = []
    for path in sorted((ROOT / "http").glob("*.receipt.json")):
        receipt = read_json(str(path.relative_to(ROOT)))
        if "body_path" in receipt:
            body = read_bytes(receipt["body_path"])
            if len(body) != receipt["body_bytes"] or digest(body) != receipt["body_sha256"]:
                raise ValueError("HTTP body hash mismatch: " + str(path))
        receipts.append(receipt)
    sbom_bytes = read_bytes("alpine-rootfs-sbom.json")
    if digest(sbom_bytes) != SBOM_SHA:
        raise ValueError("SBOM identity mismatch")
    sbom = json.loads(sbom_bytes)
    if len(sbom) != 16 or len({p["P"] for p in sbom}) != 16 or any(p["A"] != "aarch64" for p in sbom):
        raise ValueError("unexpected SBOM package set")
    origins = defaultdict(list)
    for package in sbom:
        origins[package["o"]].append(package)
    if len(origins) != 10:
        raise ValueError("unexpected source-origin count")
    feeds = {}
    for repo in ("main", "community"):
        feed = read_json("http/v3.25-" + repo + ".body")
        if feed["distroversion"] != "v3.25" or feed["reponame"] != repo or "aarch64" not in feed["archs"]:
            raise ValueError("wrong vendor branch/repository/architecture")
        packages = {row["pkg"]["name"]: row["pkg"] for row in feed["packages"]}
        if len(packages) != len(feed["packages"]):
            raise ValueError("duplicate secdb origin")
        feeds[repo] = packages
    tracker = read_json("http/tracker-main-jsonld.body")
    if tracker["id"] != "https://security.alpinelinux.org/branch/3.25-main" or tracker["type"] != "Collection":
        raise ValueError("wrong tracker collection")
    targets = {"secdb": {repo: [data[name] for name in sorted(origins) if name in data] for repo, data in feeds.items()}, "tracker": []}
    rows = []
    matched_tracker_ids = set()
    for name, packages in sorted(origins.items()):
        versions = sorted({p["V"] for p in packages})
        exact_urls = {"https://security.alpinelinux.org/srcpkg/" + name + "/" + v for v in versions}
        tracker_rows = []
        for item in tracker["items"]:
            states = [s for s in item.get("state", []) if s.get("repo") == "3.25-main" and s.get("packageVersion") in exact_urls]
            if not states:
                continue
            if item["id"] not in matched_tracker_ids:
                matched_tracker_ids.add(item["id"])
                targets["tracker"].append(item)
            identifier = item["id"].rsplit("/", 1)[-1]
            tracker_rows.append({
                "id": identifier, "url": item["id"], "description": item.get("description"),
                "exact_package_states": states, "vendor_cvss3": item.get("cvss3"),
                "severity_interpretation": "UNKNOWN_WHEN_VECTOR_ABSENT",
                "disposition": "VENDOR_RECORD_WITH_SOURCE_BACKPORT_EVIDENCE_REQUIRES_DISPOSITION" if identifier == "CVE-2026-38754" else "VENDOR_POTENTIAL_VULNERABILITY_REQUIRES_DISPOSITION",
                "exploit_verification": "NOT_PERFORMED",
            })
        secfixes = {}
        for repo, entries in feeds.items():
            if name not in entries:
                secfixes[repo] = {"record_present": False, "status": "NO_RECORD_NOT_A_CLEAN_RESULT"}
                continue
            fixes = entries[name].get("secfixes", {})
            ids = sorted({identifier for items in fixes.values() for identifier in items})
            secfixes[repo] = {
                "record_present": True, "fix_version_entries": len(fixes),
                "unique_advisory_ids": ids, "unique_cve_count": sum(i.startswith("CVE-") for i in ids),
                "zero_version_ids": fixes.get("0", []),
                "zero_version_interpretation": "VENDOR_NOT_AFFECTED_CONVENTION_FOR_ONLY_THE_LISTED_IDS",
                "exact_installed_version_fix_entries": {v: fixes[v] for v in versions if v in fixes},
                "historical_version_comparison": "NOT_PERFORMED_NO_APK_EXECUTION_OR_GENERAL_VERSION_COMPARATOR",
            }
        rows.append({
            "origin": name, "installed_versions": versions,
            "binary_packages": [p["P"] for p in packages], "aports_commits": sorted({p["c"] for p in packages}),
            "secdb": secfixes, "exact_pinned_version_tracker_records": tracker_rows,
            "security_accepted": False,
            "absence_interpretation": "No entry in a fixed-vulnerability feed or potential-vulnerability collection does not establish absence of vulnerabilities.",
        })
    patch_bytes = read_bytes("http/busybox-pinned-ifsbreakup-patch.body")
    patch_name = "0040-ash-fix-out-of-bounds-read-in-ifsbreakup.patch"
    apkbuild = read_bytes("http/busybox-pinned-apkbuild.body").decode()
    expected_line = hashlib.sha512(patch_bytes).hexdigest() + "  " + patch_name
    if [line for line in apkbuild.splitlines() if line.endswith("  " + patch_name)] != [expected_line]:
        raise ValueError("pinned APKBUILD patch checksum mismatch")
    mail = read_bytes("http/busybox-38754-followup.body").decode()
    pre = re.search(r"<PRE>(.*?)</PRE>", mail, re.S | re.I)
    if not pre:
        raise ValueError("missing upstream patch text")
    mail_text = html.unescape(re.sub(r"<[^>]*>", "", pre.group(1)))
    packaged_diff = normalized_diff(patch_bytes.decode())
    referenced_diff = normalized_diff(mail_text)
    if packaged_diff != referenced_diff:
        raise ValueError("advisory reference / packaged patch hunks differ")
    for filename, data in (("busybox-pinned-patch.normalized.diff", packaged_diff), ("busybox-advisory-reference.normalized.diff", referenced_diff)):
        (ROOT / filename).write_text(data)
    backport = {
        "apkbuild_commit": APORTS_COMMIT, "patch_file": patch_name,
        "patch_sha512": hashlib.sha512(patch_bytes).hexdigest(), "apkbuild_checksum_matches": True,
        "normalized_patch_hunks_sha256": digest(packaged_diff.encode()),
        "normalized_advisory_reference_hunks_sha256": digest(referenced_diff.encode()), "patch_hunks_equal": True,
        "normalization": "Decode HTML PRE text, select complete unified diff, omit index abbreviation metadata and mail signature, trim trailing whitespace and final blank lines. Filename headers and every hunk retained.",
        "scope": "CVE-2026-38754 source backport evidence only. Vendor fixed=false retained. No binary reconstruction, exploit execution, or security exception.",
    }
    config = read_bytes("http/busybox-pinned-config.body").decode().splitlines()
    if "CONFIG_ASH=y" not in config or "CONFIG_AWK=y" not in config:
        raise ValueError("unexpected pinned BusyBox config")
    summary = {
        "status": "VENDOR_BRANCH_DATA_PRESENT_WITH_UNRESOLVED_BUSYBOX_DISPOSITIONS",
        "scope": "Exact retained Alpine 3.25.0 aarch64 minirootfs SBOM; public vendor data snapshot, not runtime or distribution approval",
        "conversation_id": "conv-ff770f81be75451e8b0afb40f1d7e7da",
        "sbom_sha256": SBOM_SHA, "rootfs_sha256": ROOTFS_SHA,
        "binary_package_count": len(sbom), "source_origin_count": len(origins),
        "main_secdb_records": len(feeds["main"]), "community_secdb_records": len(feeds["community"]),
        "target_origins_with_main_secdb_records": len(targets["secdb"]["main"]),
        "target_origins_with_community_secdb_records": len(targets["secdb"]["community"]),
        "exact_pinned_version_tracker_record_count": sum(len(row["exact_pinned_version_tracker_records"]) for row in rows),
        "security_accepted": False, "distribution_accepted": False,
        "network_query_to_osv": False, "guest_or_native_execution": False,
        "community_tracker": {"status": "UNAVAILABLE_BOUNDED_BODY_FETCH", "retention_bound_bytes": 2097152, "head_reported_content_length": 32506020, "receipt": "http/tracker-community-head.receipt.json", "caveat": "The failed GET receipt retains a nonspecific AssertionError; the later HEAD independently confirms the response size exceeds the bound. No community potential-vulnerability assessment is claimed."},
        "release_support": {"branch": "v3.25", "released": "2026-12-03", "listed_end_of_main_support": "2028-11-01", "community_caveat": "Community support normally lasts until the next stable release; the main EOL date is not a blanket community support promise."},
        "upstream_packaging": {"commit": APORTS_COMMIT, "version": "1.38.0-r9", "CONFIG_ASH": "y", "CONFIG_AWK": "y", "binary_feature_reconstruction": "NOT_PERFORMED"},
        "backport_evidence": backport,
        "source_origins": rows,
        "limits": [
            "Secdb records fixes and not-affected exceptions, not a complete list of currently vulnerable packages.",
            "No vendor secdb entry exists for 5 of the 10 source origins; absence is recorded, not accepted as clean.",
            "Main tracker exact-version records are potential vulnerabilities and may require backport or false-positive disposition.",
            "Tracker CVSS score 0 with a missing vector is treated as unknown, not a zero-risk finding.",
            "Older fix-version ordering was not evaluated; exact version equalities are reported only.",
            "No exploit, binary package rebuild, image update, package installation, or runtime test was performed.",
            "Kernel, producer/toolchain, Apple sandbox, app runtime authorization, and physical-device behavior are outside this vendor rootfs coverage assessment.",
        ],
    }
    write_json("target-records.json", targets)
    write_json("busybox-backport-check.json", backport)
    write_json("assessment.json", summary)
    print(json.dumps({key: summary[key] for key in ("status", "binary_package_count", "source_origin_count", "target_origins_with_main_secdb_records", "exact_pinned_version_tracker_record_count", "security_accepted")}, sort_keys=True))


if __name__ == "__main__":
    main()
