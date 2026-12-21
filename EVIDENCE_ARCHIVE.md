# Evidence archive

This repository holds product code, tests and real documentation only.
Agent evidence, validation captures, QA run outputs and logs are stored outside the code repository.

| | |
|---|---|
| Enforcement date | 2026-12-21 |
| Branch | `restore/taskviz-original-20261214-3be487f3` |
| Parent commit | `2cae953e959d0cc5a9c1298b1b8021bcd8838fa2` |
| Files offloaded | 15391 (570,036,297 bytes) |
| Server archive | `/mnt/development/projects/agent-evidence/repo-offload-20261221/hanlin-ai/restore__taskviz-original-20261214-3be487f3/evidence-delta.tar.zst` |
| Archive SHA256 | `e2529cc0ab79fccf88dd7fa6992e1b938904891bb3045e716d8dcc3b01f7aaa0` |
| Manifest | `/mnt/development/projects/agent-evidence/repo-offload-20261221/hanlin-ai/restore__taskviz-original-20261214-3be487f3/MANIFEST.tsv` |

Restore any offloaded file: `git checkout 2cae953e959d0cc5a9c1298b1b8021bcd8838fa2 -- <path>` (history is unchanged), or extract the archive.

Files referenced by code, scripts, CI workflows, Xcode/SPM/build manifests or agent instructions,
team docs (`ai-team`), license/provenance files, top-level guides and every path that exists in the
upstream project are kept in place.

New evidence and logs: write them to `/mnt/development/projects/agent-evidence/hanlin-ai/<task>/` or to the
untracked `.reports/` folder of your worktree, and reference them from Asana by path and SHA256.
`.gitignore` and `.github/workflows/evidence-hygiene-guard.yml` (on both `pull_request` and `push`) enforce this.

See [`CODE_ATLAS.md`](CODE_ATLAS.md) and `.github/code-atlas/current/` for the live repository catalog.

<!-- hygiene-guard-v2-20261221 -->
Guard upgraded on `2026-12-21`: `.github/workflows/evidence-hygiene-guard.yml` now enforces cleanliness on both `pull_request` and `push` (blocking new evidence/logs, `* (2).*` duplicates, and new top-level case collisions).
