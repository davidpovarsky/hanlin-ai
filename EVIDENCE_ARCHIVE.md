# Evidence archive

This repository holds product code, tests and real documentation only.
Agent evidence, validation captures, QA run outputs and logs are stored outside the code repository.

| | |
|---|---|
| Enforcement date | 2026-12-21 |
| Branch | `fix/hanlin-main-sdk-inventory-20261212-f0c3921f` |
| Parent commit | `59f98710355a5c1cb395f5f1c7cdb0c2be6e97bd` |
| Files offloaded | 14822 (504,266,273 bytes) |
| Server archive | `/mnt/development/projects/agent-evidence/repo-offload-20261221/hanlin-ai/fix__hanlin-main-sdk-inventory-20261212-f0c3921f/deduplicated-in-repo-blob-index-and-git-parent` |
| Archive SHA256 | `-` |
| Manifest | `/mnt/development/projects/agent-evidence/repo-offload-20261221/hanlin-ai/fix__hanlin-main-sdk-inventory-20261212-f0c3921f/MANIFEST.tsv` |

Restore any offloaded file: `git checkout 59f98710355a5c1cb395f5f1c7cdb0c2be6e97bd -- <path>` (history is unchanged), or extract the archive.

Files referenced by code, scripts, CI workflows, Xcode/SPM/build manifests or agent instructions,
team docs (`ai-team`), license/provenance files, top-level guides and every path that exists in the
upstream project are kept in place.

New evidence and logs: write them to `/mnt/development/projects/agent-evidence/hanlin-ai/<task>/` or to the
untracked `.reports/` folder of your worktree, and reference them from Asana by path and SHA256.
`.gitignore` and `.github/workflows/evidence-hygiene-guard.yml` (on both `pull_request` and `push`) enforce this.

See [`CODE_ATLAS.md`](CODE_ATLAS.md) and `.github/code-atlas/current/` for the live repository catalog.

<!-- hygiene-guard-v2-20261221 -->
Guard upgraded on `2026-12-21`: `.github/workflows/evidence-hygiene-guard.yml` now enforces cleanliness on both `pull_request` and `push` (blocking new evidence/logs, `* (2).*` duplicates, and new top-level case collisions).
