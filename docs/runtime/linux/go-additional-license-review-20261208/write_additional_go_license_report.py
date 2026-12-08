#!/usr/bin/env python3
"""Write the bounded source-license inventory report, preserving raw collector outputs."""
import argparse
import collections
import datetime
import hashlib
import json
import pathlib


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("review_root", type=pathlib.Path)
    args = parser.parse_args()
    root = args.review_root
    audit = json.loads((root / "archive-review.json").read_text())
    delta = json.loads((root / "delta-comparison.json").read_text())
    notices = json.loads((root / "inline-notices.json").read_text())
    binaries = json.loads((root / "embedded-content-inventory.json").read_text())
    if (root / "review.json").exists() or (root / "README.md").exists():
        raise ValueError("refuse to replace an existing reviewed report")
    modules = audit["modules"]
    if len(modules) != 4 or not all(all(m["verified"].values()) for m in modules):
        raise ValueError("the four required authenticated source records are incomplete")
    if not all(r["same_bytes"] for m in delta["modules"] for r in m["named_legal_candidates"]):
        raise ValueError("report requires explicit review of a changed named legal document")
    if not notices["all_retained_notice_bytes_match_previous"]:
        raise ValueError("report requires explicit review of a changed inline notice")
    old_root = root.parent / "go-license-review-20261208"
    reference = old_root / "tools/original-xmod-dirhash.go.txt"
    reference_bytes = reference.read_bytes()
    (root / "tools/original-xmod-dirhash.go.txt").write_bytes(reference_bytes)
    module_reviews = []
    for m in modules:
        if m["module"] == "github.com/sagernet/sing-tun":
            findings = [
                "The 674-byte root LICENSE and duplicate README notice explicitly state GPL version 3 or any later version; the LICENSE is a notice, not the complete GPL text.",
                "The 35 explicit SPDX-tagged source files and their retained notice prefixes are byte-identical to the baseline: 33 MIT and two BSD-3-Clause file headers. These headers are not assigned as a module-wide license.",
                "The four embedded Wintun DLLs are byte-identical to baseline. Their inclusion in a full source archive remains a separate redistribution/provenance question; no new target-selection or binary-absence claim is made.",
            ]
        else:
            findings = [
                "The root LICENSE contains the same three-condition Go Authors BSD-style text, including source/binary notice retention and the Google LLC non-endorsement condition, as the previously reviewed newer root requirement.",
                "The separate PATENTS file contains the same Google patent grant and patent-litigation termination provision as that counterpart; it is retained separately from LICENSE.",
            ]
            if m["module"] == "golang.org/x/tools":
                findings += [
                    "cmd/goyacc/yacc.go has a distinct retained Lucent/Inferno directory-level copyright and permissive grant prefix; its 2,122-byte notice is identical to the prior review, although the full source file differs.",
                    "internal/mcp/create-repo.sh contains a license template for a different generated repository. It was retained and compared as source text; it was not executed or classified as the license of x/tools.",
                    "copyright/copyright.go and copyright/copyright_test.go are unchanged Go source files caught by the filename matcher, not independent license documents.",
                    "Four archive-member candidates ending in .a are unchanged test data; the review does not assert their absence from every distributed source bundle or their presence in a linked target.",
                ]
        counterpart = next(d for d in delta["modules"] if d["module"] == m["module"])
        module_reviews.append({
            "module": m["module"], "version": m["version"], "scope": m["scope"],
            "status": "PROSPECTIVE_SOURCE_INVENTORIED_LICENSE_NOTICES_COMPARED",
            "authentication": m["verified"], "zip_sha256": m["zip_sha256"], "zip_bytes": m["zip_bytes"],
            "module_h1": m["recomputed_go_h1"], "go_mod_h1": m["archive_go_mod_h1"],
            "comparison_version": counterpart["previous_version"], "findings": findings,
            "normalized_module_spdx_expression": None,
            "actual_ci_tool_installation_or_execution": "NOT_ESTABLISHED_BY_THIS_REVIEW",
            "legal_clearance": "NOT_ESTABLISHED",
        })
    review = {
        "schema_version": 1, "reviewed_at": datetime.datetime.now(datetime.timezone.utc).isoformat(),
        "conversation_id": "conv-ff770f81be75451e8b0afb40f1d7e7da",
        "scope": "Prospective exact source inventory: one candidate 0802 changed root requirement plus three original bootstrap requirements. No repeat audit of the original 24.",
        "candidate_producer_commit": "7a52d5dc55677c5a41e33265e63a30bd2bd986d6",
        "candidate_pin_evidence_git_commit": "b83ef7ca56b283392faeae9a4919e9c8eaf4a524",
        "bootstrap_requirement_anchor": "authenticated github.com/sagernet/gomobile@v0.1.13 go.mod and go.sum",
        "prior_review_git_commit": "2fd54ff72c0ceaa7d16f6497416f0f3a7a76c374",
        "modules": module_reviews,
        "summary": {
            "authenticated_modules": 4, "archive_bytes": sum(m["zip_bytes"] for m in modules),
            "archive_members": sum(m["archive_files"] for m in modules),
            "named_legal_filename_candidates": sum(len(m["license_files"]) for m in modules),
            "actual_named_license_and_patents_documents": 7, "filename_false_positive_go_sources": 2,
            "retained_inline_notices": notices["files_retained"],
            "all_compared_named_candidate_bytes_unchanged": True,
            "all_compared_inline_notice_bytes_unchanged": notices["all_retained_notice_bytes_match_previous"],
            "explicit_source_spdx_expression_counts": dict(collections.Counter(e for m in modules for r in m["source_spdx_headers"] for e in r["expressions_verbatim"])),
            "extension_selected_binary_candidates": len(binaries["rows"]),
            "all_binary_candidate_bytes_unchanged": all(r["same_bytes_as_previously_reviewed"] for r in binaries["rows"]),
        },
        "method": {
            "source": "Exact HTTPS Go module proxy ZIP, .mod and .info responses; per-response time, HTTP metadata, size and SHA256 retained.",
            "content_authentication": "Independently recomputed sorted Go ZIP h1 and go.mod h1 using the unchanged previously verified Python helper, then compared with the exact anchored go.sum values. Separate proxy .mod equals the ZIP member byte-for-byte.",
            "helper_sha256": audit["helper_sha256"],
            "hash_algorithm_reference": {"retained_path": "tools/original-xmod-dirhash.go.txt", "bytes": len(reference_bytes), "sha256": sha(reference_bytes), "origin": "previously authenticated golang.org/x/mod@v0.31.0 sumdb/dirhash/hash.go"},
            "source_comparison": "New four module inventories compared with the prior four counterparts; old retained ZIPs are size/SHA256 checked. Compared legal candidates and selected exact source prefixes are checked against authenticated member inventories.",
            "notice_scan": "Case-insensitive listed phrases and SPDX markers in first 65,536 bytes per member; complete named legal files retained. Not an exhaustive legal-text or executable-content detector.",
            "resource_bounds": "ZIP HTTP body at most 8 MiB; .mod/.info at most 256 KiB; HTTPS request timeout 20 seconds; four concurrent fetch workers. No Go compiler, guest, or original source script was invoked.",
            "checksum_database_lookup": "NOT_PERFORMED; no independent checksum-database signature or transparency-log verification claim",
        },
        "acceptance": {"source_inventory_complete_for_four_assigned_versions": True,
                       "ci3_installed_or_executed_tools_proven": False,
                       "all_build_or_linked_module_graphs_proven": False,
                       "security_accepted": False, "distribution_accepted": False,
                       "combined_work_license_clearance": "NOT_ESTABLISHED",
                       "physical_device_or_product_integration_evidence": False},
        "remaining_evidence": [
            "Bind any future actual CI3 retained bootstrap ZIPs, module paths/versions/h1 and actual gomobile/gobind binary build metadata to these reviewed source hashes; do not infer execution from download or a tool's own go.mod alone.",
            "Determine target-selected source and linked code separately for each shipped slice and producer revision; this source inventory does not close all target package or native-dependency graphs.",
            "Resolve the GPL combined-product distribution model or alternate permission, required complete license/notices/source delivery, and full-archive embedded Wintun binary rights/provenance through the existing legal gate.",
            "Retain separate security disposition, integration, physical-device and signing/TestFlight gates; this license inventory grants none of those acceptances.",
        ],
    }
    (root / "review.json").write_text(json.dumps(review, indent=2, sort_keys=True) + "\n")
    lines = [
        "# Additional Go source and license inventory — 8 December 2026", "",
        "The four assigned source versions are authenticated against their exact `go.sum` anchors, and their retained license/notice text has been compared with the existing review. This is a **prospective source inventory**. It does not establish that CI3 installed or executed the bootstrap tools, that every archived module is linked, or that Hanlin may distribute the combined product.", "",
        "## Scope and anchors", "",
        "The candidate `sing-tun` requirement comes from original Swipterm producer `7a52d5dc55677c5a41e33265e63a30bd2bd986d6`. Its committed `go.mod`, `go.sum`, and captured producer-commit response were copied from Hanlin evidence commit `b83ef7ca56b283392faeae9a4919e9c8eaf4a524`; their exact identities are in [input-identities.json](input-identities.json). The captured GitHub response reports a verified commit; this audit did not independently reverify that commit's signature.", "",
        "The three bootstrap versions come from the `go.mod` and `go.sum` inside the already authenticated `github.com/sagernet/gomobile@v0.1.13` archive retained by source CI2 (`48047989349`). They differ from the newer versions in the producer's root requirement set. This distinction is preserved throughout the report. The previous 24-module review remains at commit `2fd54ff72c0ceaa7d16f6497416f0f3a7a76c374`; only four corresponding archives were used for comparison here.", "",
        "| Source module | Exact reviewed version | Pin anchor | Observed legal files and comparison |", "|---|---|---|---|",
    ]
    for m in modules:
        legal = "GPL v3-or-later notice; unchanged root LICENSE and 35 tagged source headers" if m["index"] == 0 else "Unchanged Go Authors BSD-style LICENSE and separate PATENTS grant"
        if m["module"] == "golang.org/x/tools":
            legal += "; distinct goyacc notice retained"
        lines.append("| `" + m["module"] + "` | `" + m["version"] + "` | " + ("Candidate 0802 producer" if m["index"] == 0 else "Original gomobile v0.1.13") + " | " + legal + " |")
    lines += ["", "## What was verified", "",
        "Twelve bounded HTTPS responses from the official [Go module proxy](https://proxy.golang.org/) supplied four ZIPs, four `.mod` files and four `.info` records. The ZIPs total **5,127,373 bytes**. The unchanged collector helper independently recomputed the module content `h1` and embedded `go.mod` `h1`; both match the proper anchored `go.sum` for every version. Each separately fetched `.mod` also matches the archive's `go.mod` byte-for-byte and has the expected `h1`. HTTP timestamps, headers, final source URLs, byte lengths and SHA256 values are retained in [http/](http/) and [fetch-summary.json](fetch-summary.json).", "",
        "The algorithm follows the retained original Go directory-hash implementation and the official [Go module reference](https://go.dev/ref/mod#authenticating). This run did not query or independently verify the checksum database. Its authentication claim is content equality with the committed producer pins and authenticated gomobile pins. No Go build, guest execution, or execution of a script from the downloaded source occurred.", "",
        "| Module | ZIP SHA256 | Recomputed module h1 | Recomputed go.mod h1 |", "|---|---|---|---|",
    ]
    for m in modules:
        lines.append("| `" + m["module"] + "` | `" + m["zip_sha256"] + "` | `" + m["recomputed_go_h1"] + "` | `" + m["archive_go_mod_h1"] + "` |")
    lines += ["", "## License and notice findings", "",
        "All nine filename-selected legal candidates have the same bytes as their previous counterparts. Seven are actual named LICENSE/PATENTS documents; two are x/tools Go files whose `copyright` names matched the detector. All **38 retained inline notice prefixes** also match the previous review. These include the sing-tun README notice and 35 SPDX-tagged file headers, the goyacc/Lucent notice, and the MCP repository license template. The bounded phrase scan is documented in [source-notice-scan.json](source-notice-scan.json); it is not a claim that every legal provision anywhere in every source file was discovered.", "",
        "For sing-tun, the 674-byte root LICENSE explicitly states GPL version 3 or a later version, and is a notice rather than the complete GPL text. The 33 MIT and two BSD-3-Clause SPDX headers identify those source files; they are not promoted to a module-wide SPDX expression. The report leaves normalized module license fields unset instead of assigning an unproven combined expression.", "",
        "Each of x/mod, x/sync and x/tools has the same 1,453-byte Go Authors LICENSE and 1,303-byte PATENTS text as its previously reviewed newer root counterpart. The license text includes source and binary notice-retention terms and a Google LLC non-endorsement condition. The separate patent document includes a patent-litigation termination provision. Both documents are retained without treating their presence as distribution approval.", "",
        "The 2,122-byte opening notice in `x/tools/cmd/goyacc/yacc.go` includes Lucent/Inferno attribution and a permissive grant that applies to its stated directory scope unless another notice appears. That notice is unchanged, although the full Go file differs. `internal/mcp/create-repo.sh` embeds a license template for a different repository; it was read and retained as text, never executed or treated as the license of all x/tools. The two `copyright/*.go` filename matches remain classified as source code. Contribution guidance is retained separately in [contributing-notes/](contributing-notes/).", "",
        "All four Wintun DLL members in sing-tun and four `.a` test-data members in x/tools are byte-identical to the previously reviewed counterparts. Their hashes are in [embedded-content-inventory.json](embedded-content-inventory.json). Filename-extension detection is only an inventory aid. It proves neither which source files were selected for a target nor whether a linked binary contains particular code. The earlier Wintun source-selection assessment and the separate full-archive redistribution question remain distinct.", "",
        "## Source delta, with comparison direction preserved", "",
        "The candidate sing-tun version adds `drop_counter.go` and `stack_go_inspect.go`, changes 30 existing members, and removes none. Its named legal files, 35 tagged source files, selected notice prefixes and four Wintun DLLs are unchanged. This is a source and notice comparison, not a behavioral or security regression result.", "",
        "| Reviewed version versus earlier inventory | Added paths | Removed paths | Changed existing members |", "|---|---:|---:|---:|",
    ]
    for d in delta["modules"]:
        lines.append("| `" + d["module"] + "@" + d["version"] + "` versus `" + d["previous_version"] + "` | " + str(len(d["added"])) + " | " + str(len(d["removed"])) + " | " + str(len(d["changed"])) + " |")
    lines += ["", "For the three bootstrap rows, the newly reviewed version is **older** than the earlier root-requirement counterpart. Added/removed paths describe that comparison direction; they are not described as an upstream upgrade. The exact path inventories and old/new hashes are retained in [delta-comparison.json](delta-comparison.json).", "",
        "## Remaining gates and CI handoff", "",
        "This closes the requested bounded source-license inventory for these four exact versions. The report's security, product integration, physical-device and distribution acceptance flags remain false. It does not resolve the GPL combined-product distribution model, alternate permission, delivery of complete required license/source materials, native dependencies outside these archives, or rights/provenance for redistributing the embedded Wintun binaries in a complete source ZIP.", "",
        "When the corrected CI archive is available, compare its actual retained bootstrap ZIP bytes/SHA256, version and `h1` against the three reviewed bootstrap records. Bind those records to the actual gomobile/gobind executable hashes and `go version -m` metadata from that run. Downloaded source and a tool's own `go.mod` do not prove installed or executed tooling. The same distinction applies to the new producer: this source audit is separate from any peer's native probe or binary-security review.", "",
        "## Evidence and reproducibility", "",
        "- [review.json](review.json) records the reviewed findings, explicit acceptance flags and unresolved evidence.",
        "- [archive-review.json](archive-review.json) preserves the original authentication collector output; its pre-review status is intentionally not rewritten.",
        "- [downloads/](downloads/) retains every exact source ZIP, `.mod` and `.info`; [members/](members/) records every archive member's size and SHA256.",
        "- [licenses/](licenses/), [inline-notices/](inline-notices/) and [contributing-notes/](contributing-notes/) retain exact selected legal/attribution bytes.",
        "- [collection-execution.json](collection-execution.json) and [notice-review-execution.json](notice-review-execution.json), with adjacent stdout/stderr, retain the successful finite Python analysis commands and script hashes.",
        "- [manifest.json](manifest.json) lists the size and SHA256 of every payload in this directory except the manifest itself. The commit handoff separately states the manifest hash and verifies every listed payload against its committed Git blob.", "",
        "Only this evidence directory was changed. No production provider, execution queue, permission system, native engine, updater, or release configuration was modified.", "",
    ]
    (root / "README.md").write_text("\n".join(lines))
    print(json.dumps({"status": "PROSPECTIVE_SOURCE_INVENTORY_REVIEWED", **review["summary"],
                      "security_accepted": False, "distribution_accepted": False,
                      "ci3_installed_or_executed_tools_proven": False,
                      "review_sha256": sha((root / "review.json").read_bytes())}))


if __name__ == "__main__":
    main()
