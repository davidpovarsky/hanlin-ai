# Evidence archive

This repository holds product code, tests and real documentation only.
Agent evidence, validation captures, QA run outputs and logs are stored outside the code repository.

| | |
|---|---|
| Enforcement date | 2026-12-21 |
| Branch | `fix/hanlin-vision-view-actor-f0c3921f` |
| Parent commit | `103f528ed72e8af8ac79460b7a6240fe790d5f98` |
| Files offloaded | 14900 (504,495,727 bytes) |
| Server archive | `/mnt/development/projects/agent-evidence/repo-offload-20261221/hanlin-ai/fix__hanlin-vision-view-actor-f0c3921f/evidence.tar.zst` |
| Archive SHA256 | `47b1a69c1abe4f3bab555778b5b0029b6f5700e107b8ac330b727bf696e64fac` |
| Manifest | `/mnt/development/projects/agent-evidence/repo-offload-20261221/hanlin-ai/fix__hanlin-vision-view-actor-f0c3921f/MANIFEST.tsv` |

Restore any offloaded file: `git checkout 103f528ed72e8af8ac79460b7a6240fe790d5f98 -- <path>` (history is unchanged), or extract the archive.

Files referenced by code, scripts, CI workflows, Xcode/SPM/build manifests or agent instructions,
team docs (`ai-team`), license/provenance files, top-level guides and every path that exists in the
upstream project are kept in place.

New evidence and logs: write them to `/mnt/development/projects/agent-evidence/hanlin-ai/<task>/` or to the
untracked `.reports/` folder of your worktree, and reference them from Asana by path and SHA256.
`.gitignore` and `.github/workflows/evidence-hygiene-guard.yml` (on both `pull_request` and `push`) enforce this.

See [`CODE_ATLAS.md`](CODE_ATLAS.md) and `.github/code-atlas/current/` for the live repository catalog.

<!-- hygiene-guard-v2-20261221 -->
Guard upgraded on `2026-12-21`: `.github/workflows/evidence-hygiene-guard.yml` now enforces cleanliness on both `pull_request` and `push` (blocking new evidence/logs, `* (2).*` duplicates, and new top-level case collisions).
