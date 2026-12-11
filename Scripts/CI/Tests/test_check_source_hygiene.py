import tempfile
import unittest
from pathlib import Path

from Scripts.CI import check_source_hygiene as guard


class SourceHygieneGuardTests(unittest.TestCase):
    def test_detects_directory_and_file_case_collisions(self) -> None:
        files = [
            "Scripts/CI/check.py",
            "scripts/validate-project-board.sh",
            "Tools/ai-team/a.md",
            "tools/ai-team/ensure-team.ps1",
            "Scripts/CI/Tests/Fixtures/a.json",
            "Scripts/CI/Tests/fixtures/b.json",
            "Docs/SDK/Validation/a.md",
            "Docs/SDK/validation/b.md",
            "docs/README.md",
            "README.md",
            "readme.md",
        ]
        dir_cols, file_cols = guard.find_case_collisions(files)
        dir_keys = {c["normalized_path"] for c in dir_cols}
        self.assertEqual(
            dir_keys,
            {
                "docs",
                "docs/sdk/validation",
                "scripts",
                "scripts/ci/tests/fixtures",
                "tools",
            },
        )
        self.assertEqual([c["normalized_path"] for c in file_cols], ["readme.md"])

    def test_clean_paths_have_zero_collisions(self) -> None:
        files = [
            "Scripts/validate-project-board.sh",
            "Tools/ai-team/ensure-team.ps1",
            "Scripts/CI/Tests/Fixtures/native_lists_actionsdata.json",
            "docs/SDK/Validation/post149101-activity-20261126/README.md",
            "docs/SDK/Validation/provider-summary-count-20261123/README.md",
        ]
        dir_cols, file_cols = guard.find_case_collisions(files)
        self.assertEqual(dir_cols, [])
        self.assertEqual(file_cols, [])

    def test_detects_private_davidpovarsky_dependencies(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            repo = Path(tmp)
            (repo / "Package.swift").write_text(
                """
                let deps = [
                    .package(url: "https://github.com/davidpovarsky/swift-ai-sdk.git", revision: "abc"),
                    .package(url: "https://github.com/davidpovarsky/task-visualization-kit.git", revision: "def"),
                    .package(url: "git@github.com:davidpovarsky/iTorahShortcutsKit.git", branch: "main"),
                    .package(url: "https://github.com/davidpovarsky/Zmanim-iOS", branch: "main"),
                    .package(url: "https://github.com/davidpovarsky/hanlin-ai-private.git", branch: "main"),
                    .package(url: "https://github.com/davidpovarsky/lorvex-private.git", branch: "main"),
                    .package(url: "https://github.com/davidpovarsky/israel-transit-mcp.git", branch: "main"),
                    .package(url: "https://github.com/davidpovarsky/iTorahPush.git", branch: "main"),
                ]
                """,
                encoding="utf-8",
            )
            manifests, violations = guard.find_private_repo_dependencies(
                repo, ["Package.swift"]
            )
            self.assertEqual(manifests, ["Package.swift"])
            caught_repos = {v["repo"] for v in violations}
            self.assertEqual(
                caught_repos,
                {
                    "task-visualization-kit",
                    "iTorahShortcutsKit",
                    "Zmanim-iOS",
                    "hanlin-ai-private",
                    "lorvex-private",
                    "israel-transit-mcp",
                    "iTorahPush",
                },
            )

    def test_allows_public_repos_and_bundle_ids(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            repo = Path(tmp)
            (repo / "AI_HLY.xcodeproj").mkdir(parents=True)
            (repo / "AI_HLY.xcodeproj/project.pbxproj").write_text(
                'PRODUCT_BUNDLE_IDENTIFIER = com.itorah.chavrusachat;\n',
                encoding="utf-8",
            )
            (repo / "Package.swift").write_text(
                """
                .package(url: "https://github.com/davidpovarsky/hanlin-streaming-markdown", revision: "1"),
                .package(url: "https://github.com/davidpovarsky/swift-ai-sdk.git", revision: "2"),
                .package(url: "https://github.com/davidpovarsky/TorahInspectorKit.git", revision: "3"),
                """,
                encoding="utf-8",
            )
            _, violations = guard.find_private_repo_dependencies(
                repo, ["Package.swift", "AI_HLY.xcodeproj/project.pbxproj"]
            )
            self.assertEqual(violations, [])


if __name__ == "__main__":
    unittest.main()
