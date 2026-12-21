# Evidence archive

This repository holds product code, tests and real documentation only.
Agent evidence, validation captures, QA run outputs and logs are stored outside the code repository.

| | |
|---|---|
| Enforcement date | 2026-12-21 |
| Branch | `codex/chatgpt-wave15-native-recovery-sdk-integration-20261216` |
| Parent commit | `e38481ec0bfb2a50e0373119ac8ea397e0bce041` |
| Files offloaded | 14475 (500,629,071 bytes) |
| Server archive | `/mnt/development/projects/agent-evidence/repo-offload-20261221/hanlin-ai/codex__chatgpt-wave15-native-recovery-sdk-integration-20261216/evidence.tar.zst` |
| Archive SHA256 | `e3a0e27c07f92dbbcbb332f2bc8a28de348f8cd6c9313ca6ecf65c8f831bc631` |
| Manifest | `/mnt/development/projects/agent-evidence/repo-offload-20261221/hanlin-ai/codex__chatgpt-wave15-native-recovery-sdk-integration-20261216/MANIFEST.tsv` |

Restore any offloaded file: `git checkout e38481ec0bfb2a50e0373119ac8ea397e0bce041 -- <path>` (history is unchanged), or extract the archive.

Files referenced by code, scripts, CI workflows, Xcode/SPM/build manifests or agent instructions,
team docs (`ai-team`), license/provenance files, top-level guides and every path that exists in the
upstream project are kept in place.

New evidence and logs: write them to `/mnt/development/projects/agent-evidence/hanlin-ai/<task>/` or to the
untracked `.reports/` folder of your worktree, and reference them from Asana by path and SHA256.
`.gitignore` and `.github/workflows/evidence-hygiene-guard.yml` (on both `pull_request` and `push`) enforce this.

See [`CODE_ATLAS.md`](CODE_ATLAS.md) and `.github/code-atlas/current/` for the live repository catalog.

<!-- hygiene-guard-v2-20261221 -->
Guard upgraded on `2026-12-21`: `.github/workflows/evidence-hygiene-guard.yml` now enforces cleanliness on both `pull_request` and `push` (blocking new evidence/logs, `* (2).*` duplicates, and new top-level case collisions).
