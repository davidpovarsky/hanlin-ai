# Evidence archive

This repository holds product code, tests and real documentation only.
Agent evidence, validation captures, QA run outputs and logs are stored outside the code repository.

| | |
|---|---|
| Enforcement date | 2026-12-21 |
| Branch | `codex/upstream-runtime-retention-20261210-ff770f81` |
| Parent commit | `6f73c1948878dd6de95112147235c8ad52f99737` |
| Files offloaded | 613 (15,412,719 bytes) |
| Server archive | `/mnt/development/projects/agent-evidence/repo-offload-20261221/hanlin-ai/codex__upstream-runtime-retention-20261210-ff770f81/evidence-delta.tar.zst` |
| Archive SHA256 | `28d5b003d43f3b90499344f2e3ea1c98ed8e639bfe88c61a8e77fcb81a8e5d6a` |
| Manifest | `/mnt/development/projects/agent-evidence/repo-offload-20261221/hanlin-ai/codex__upstream-runtime-retention-20261210-ff770f81/MANIFEST.tsv` |

Restore any offloaded file: `git checkout 6f73c1948878dd6de95112147235c8ad52f99737 -- <path>` (history is unchanged), or extract the archive.

Files referenced by code, scripts, CI workflows, Xcode/SPM/build manifests or agent instructions,
team docs (`ai-team`), license/provenance files, top-level guides and every path that exists in the
upstream project are kept in place.

New evidence and logs: write them to `/mnt/development/projects/agent-evidence/hanlin-ai/<task>/` or to the
untracked `.reports/` folder of your worktree, and reference them from Asana by path and SHA256.
`.gitignore` and `.github/workflows/evidence-hygiene-guard.yml` (on both `pull_request` and `push`) enforce this.

See [`CODE_ATLAS.md`](CODE_ATLAS.md) and `.github/code-atlas/current/` for the live repository catalog.
