#!/usr/bin/env python3
"""Repository source-hygiene guard for Hanlin AI.

Enforces two invariants across the repository:
1. Zero case-insensitive path collisions across all tracked files (`git ls-files`),
   preventing checkout corruption and dirty-worktree drift on macOS/Windows.
2. Zero private `davidpovarsky/*` repository dependencies in public manifests
   (`Package.swift`, `Packages/**/Package.swift`, `AI_HLY.xcodeproj/project.pbxproj`,
   `.gitmodules`) unless `--allow-private-deps` is explicitly passed (for private repos).
"""

from __future__ import annotations

import argparse
import json
import os
import re
import subprocess
import sys
from collections import defaultdict
from pathlib import Path
from typing import Any

KNOWN_PRIVATE_REPOS: dict[str, str] = {
    "task-visualization-kit": "task-visualization-kit",
    "zmanim-ios": "Zmanim-iOS",
    "itorahshortcutskit": "iTorahShortcutsKit",
    "hanlin-ai-private": "hanlin-ai-private",
    "lorvex-private": "lorvex-private",
    "israel-transit-mcp": "israel-transit-mcp",
    "itorahpush": "iTorahPush",
}

ALLOWED_PUBLIC_DAVIDPOVARSKY_REPOS: set[str] = {
    "hanlin-ai",
    "hanlin-streaming-markdown",
    "swift-ai-sdk",
    "torahinspectorkit",
}

DAVIDPOVARSKY_URL_RE = re.compile(
    r"(?:https?://github\.com/|git@github\.com:|ssh://git@github\.com/|github\.com/)"
    r"davidpovarsky/([A-Za-z0-9._-]+?)(?:\.git)?(?=[\s\"',;)\]}]|$)",
    re.IGNORECASE,
)

KNOWN_PRIVATE_TOKEN_RE = re.compile(
    r"(?<![A-Za-z0-9_-])("
    + "|".join(re.escape(name) for name in KNOWN_PRIVATE_REPOS.values())
    + r")(?![A-Za-z0-9_-])",
    re.IGNORECASE,
)


def git_ls_files(repo_root: Path) -> list[str]:
    out = subprocess.check_output(
        ["git", "ls-files", "-z"],
        cwd=str(repo_root),
    )
    if not out:
        return []
    return [entry for entry in out.decode("utf-8", errors="surrogateescape").split("\0") if entry]


def find_case_collisions(files: list[str]) -> tuple[list[dict[str, Any]], list[dict[str, Any]]]:
    """Return (directory_collisions, file_collisions).

    A directory collision is reported whenever the same lowercased directory path
    contains more than one distinct casing of its final path segment (so child
    directories do not cascade duplicate noise from an already-colliding parent).
    """
    # Map (parent_lower, seg_lower) -> {exact_seg -> set of exact_full_dir_prefixes}
    dir_segment_casings: dict[tuple[str, str], dict[str, set[str]]] = defaultdict(lambda: defaultdict(set))
    dir_file_counts: dict[str, int] = defaultdict(int)
    file_variants: dict[str, set[str]] = defaultdict(set)

    for path in files:
        file_variants[path.lower()].add(path)
        parts = path.split("/")
        for depth in range(1, len(parts)):
            exact_prefix = "/".join(parts[:depth])
            parent_lower = "/".join(parts[: depth - 1]).lower()
            seg = parts[depth - 1]
            dir_segment_casings[(parent_lower, seg.lower())][seg].add(exact_prefix)
            dir_file_counts[exact_prefix] += 1

    dir_collisions: list[dict[str, Any]] = []
    for (parent_lower, seg_lower), seg_map in sorted(dir_segment_casings.items()):
        if len(seg_map) > 1:
            canonical_key = f"{parent_lower}/{seg_lower}" if parent_lower else seg_lower
            variants: dict[str, int] = {}
            for exact_prefixes in seg_map.values():
                for prefix in sorted(exact_prefixes):
                    variants[prefix] = dir_file_counts[prefix]
            dir_collisions.append(
                {
                    "normalized_path": canonical_key,
                    "variants": dict(sorted(variants.items())),
                }
            )

    file_collisions: list[dict[str, Any]] = []
    for lowered, exact_paths in sorted(file_variants.items()):
        if len(exact_paths) > 1:
            file_collisions.append(
                {
                    "normalized_path": lowered,
                    "variants": sorted(exact_paths),
                }
            )

    return dir_collisions, file_collisions


def select_manifest_paths(files: list[str]) -> list[str]:
    manifests: list[str] = []
    for path in files:
        if path in ("Package.swift", ".gitmodules", "AI_HLY.xcodeproj/project.pbxproj"):
            manifests.append(path)
        elif path.startswith("Packages/") and path.endswith("/Package.swift"):
            manifests.append(path)
    return sorted(set(manifests))


def read_tracked_text(repo_root: Path, rel_path: str) -> str:
    disk_path = repo_root / rel_path
    if disk_path.is_file():
        return disk_path.read_text(encoding="utf-8", errors="ignore")
    return subprocess.check_output(
        ["git", "show", f":{rel_path}"],
        cwd=str(repo_root),
        text=True,
        errors="ignore",
    )


def find_private_repo_dependencies(
    repo_root: Path, files: list[str]
) -> tuple[list[str], list[dict[str, Any]]]:
    manifests = select_manifest_paths(files)
    violations: list[dict[str, Any]] = []

    for rel_path in manifests:
        content = read_tracked_text(repo_root, rel_path)
        for line_no, line in enumerate(content.splitlines(), start=1):
            seen_on_line: set[str] = set()

            for match in DAVIDPOVARSKY_URL_RE.finditer(line):
                repo_name = match.group(1)
                lowered = repo_name.lower()
                if lowered in KNOWN_PRIVATE_REPOS:
                    seen_on_line.add(lowered)
                    violations.append(
                        {
                            "manifest": rel_path,
                            "line": line_no,
                            "kind": "private_repo_url",
                            "repo": KNOWN_PRIVATE_REPOS[lowered],
                            "snippet": line.strip()[:200],
                        }
                    )
                elif lowered not in ALLOWED_PUBLIC_DAVIDPOVARSKY_REPOS:
                    seen_on_line.add(lowered)
                    violations.append(
                        {
                            "manifest": rel_path,
                            "line": line_no,
                            "kind": "unapproved_davidpovarsky_repo",
                            "repo": repo_name,
                            "snippet": line.strip()[:200],
                        }
                    )

            for match in KNOWN_PRIVATE_TOKEN_RE.finditer(line):
                token_lower = match.group(1).lower()
                if token_lower in seen_on_line:
                    continue
                seen_on_line.add(token_lower)
                violations.append(
                    {
                        "manifest": rel_path,
                        "line": line_no,
                        "kind": "private_repo_reference",
                        "repo": KNOWN_PRIVATE_REPOS[token_lower],
                        "snippet": line.strip()[:200],
                    }
                )

    return manifests, violations


def parse_args(argv: list[str]) -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description="Verify zero case-insensitive path collisions and zero private repo dependencies."
    )
    parser.add_argument(
        "--repo-root",
        default=None,
        help="Git repository root (defaults to `git rev-parse --show-toplevel`).",
    )
    parser.add_argument(
        "--allow-private-deps",
        action="store_true",
        help="Allow private davidpovarsky/* dependencies (use for private repositories only).",
    )
    parser.add_argument(
        "--json",
        action="store_true",
        help="Emit structured JSON report.",
    )
    return parser.parse_args(argv)


def main(argv: list[str] | None = None) -> int:
    args = parse_args(sys.argv[1:] if argv is None else argv)
    if args.repo_root:
        repo_root = Path(args.repo_root).resolve()
    else:
        top = subprocess.check_output(
            ["git", "rev-parse", "--show-toplevel"], text=True
        ).strip()
        repo_root = Path(top).resolve()

    files = git_ls_files(repo_root)
    dir_collisions, file_collisions = find_case_collisions(files)
    manifests, private_dep_violations = find_private_repo_dependencies(repo_root, files)

    total_case_collisions = len(dir_collisions) + len(file_collisions)
    enforced_private_violations = [] if args.allow_private_deps else private_dep_violations
    ok = (total_case_collisions == 0) and (len(enforced_private_violations) == 0)

    report: dict[str, Any] = {
        "ok": ok,
        "tracked_files": len(files),
        "allow_private_deps": args.allow_private_deps,
        "case_collision_count": total_case_collisions,
        "directory_collisions": dir_collisions,
        "file_collisions": file_collisions,
        "manifests_checked": len(manifests),
        "private_dependency_violations": private_dep_violations,
        "enforced_private_dependency_violation_count": len(enforced_private_violations),
    }

    if args.json:
        print(json.dumps(report, indent=2))
    else:
        print(f"Source hygiene check: tracked_files={len(files)}, manifests_checked={len(manifests)}")
        if total_case_collisions == 0:
            print("  [PASS] Case-insensitive path collisions: 0")
        else:
            print(f"  [FAIL] Case-insensitive path collisions: {total_case_collisions}")
            for col in dir_collisions:
                variants_str = ", ".join(
                    f"{p}/ ({cnt} files)" for p, cnt in col["variants"].items()
                )
                print(f"    - DIR  {col['normalized_path']}: {variants_str}")
            for col in file_collisions:
                print(f"    - FILE {col['normalized_path']}: {', '.join(col['variants'])}")

        if args.allow_private_deps:
            print(
                f"  [INFO] Private davidpovarsky/* dependency check skipped (--allow-private-deps); "
                f"observed={len(private_dep_violations)}"
            )
        elif not private_dep_violations:
            print("  [PASS] Private davidpovarsky/* dependencies in manifests: 0")
        else:
            print(
                f"  [FAIL] Private davidpovarsky/* dependencies in manifests: "
                f"{len(private_dep_violations)}"
            )
            for v in private_dep_violations:
                print(
                    f"    - {v['manifest']}:{v['line']} [{v['kind']}] "
                    f"repo={v['repo']} :: {v['snippet']}"
                )

    return 0 if ok else 1


if __name__ == "__main__":
    raise SystemExit(main())
