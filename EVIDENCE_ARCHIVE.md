# Evidence archive

This repository holds product code, tests and real documentation only.
Agent evidence, validation captures, QA run outputs and logs are stored outside the code repository.

| | |
|---|---|
| Enforcement date | 2026-12-21 |
| Branch | `hanlin/native-ui-contracts-v4-20261214-cbd5a77e` |
| Parent commit | `0f50469b164cfb8a886134280c65dafb18eb7b83` |
| Files offloaded | 14840 (504,326,688 bytes) |
| Server archive | `/mnt/development/projects/agent-evidence/repo-offload-20261221/hanlin-ai/hanlin__native-ui-contracts-v4-20261214-cbd5a77e/evidence-delta.tar.zst` |
| Archive SHA256 | `cb9e15cc732a848eff5e319b52743e46424d934ddf3d7f20163fef90237ac471` |
| Manifest | `/mnt/development/projects/agent-evidence/repo-offload-20261221/hanlin-ai/hanlin__native-ui-contracts-v4-20261214-cbd5a77e/MANIFEST.tsv` |

Restore any offloaded file: `git checkout 0f50469b164cfb8a886134280c65dafb18eb7b83 -- <path>` (history is unchanged), or extract the archive.

Files referenced by code, scripts, CI workflows, Xcode/SPM/build manifests or agent instructions,
team docs (`ai-team`), license/provenance files, top-level guides and every path that exists in the
upstream project are kept in place.

New evidence and logs: write them to `/mnt/development/projects/agent-evidence/hanlin-ai/<task>/` or to the
untracked `.reports/` folder of your worktree, and reference them from Asana by path and SHA256.
`.gitignore` and `.github/workflows/evidence-hygiene-guard.yml` (on both `pull_request` and `push`) enforce this.

See [`CODE_ATLAS.md`](CODE_ATLAS.md) and `.github/code-atlas/current/` for the live repository catalog.

<!-- hygiene-guard-v2-20261221 -->
Guard upgraded on `2026-12-21`: `.github/workflows/evidence-hygiene-guard.yml` now enforces cleanliness on both `pull_request` and `push` (blocking new evidence/logs, `* (2).*` duplicates, and new top-level case collisions).
