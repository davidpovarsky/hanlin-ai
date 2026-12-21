# Evidence archive

This repository holds product code, tests and real documentation only.
Agent evidence, validation captures, QA run outputs and logs are stored outside the code repository.

| | |
|---|---|
| Enforcement date | 2026-12-21 |
| Branch | `proposal/miniapp-action-cancellation-reuse-20261213-3be487f3` |
| Parent commit | `ff7095258dbdcd28df30d4fad7de5c6d100d4522` |
| Files offloaded | 14838 (504,690,107 bytes) |
| Server archive | `/mnt/development/projects/agent-evidence/repo-offload-20261221/hanlin-ai/proposal__miniapp-action-cancellation-reuse-20261213-3be487f3/evidence-delta.tar.zst` |
| Archive SHA256 | `134769f3c486eabb7c8f5f7eff88bbe20aa13bc3bb6366d61d5107816a568f81` |
| Manifest | `/mnt/development/projects/agent-evidence/repo-offload-20261221/hanlin-ai/proposal__miniapp-action-cancellation-reuse-20261213-3be487f3/MANIFEST.tsv` |

Restore any offloaded file: `git checkout ff7095258dbdcd28df30d4fad7de5c6d100d4522 -- <path>` (history is unchanged), or extract the archive.

Files referenced by code, scripts, CI workflows, Xcode/SPM/build manifests or agent instructions,
team docs (`ai-team`), license/provenance files, top-level guides and every path that exists in the
upstream project are kept in place.

New evidence and logs: write them to `/mnt/development/projects/agent-evidence/hanlin-ai/<task>/` or to the
untracked `.reports/` folder of your worktree, and reference them from Asana by path and SHA256.
`.gitignore` and `.github/workflows/evidence-hygiene-guard.yml` (on both `pull_request` and `push`) enforce this.

See [`CODE_ATLAS.md`](CODE_ATLAS.md) and `.github/code-atlas/current/` for the live repository catalog.

<!-- hygiene-guard-v2-20261221 -->
Guard upgraded on `2026-12-21`: `.github/workflows/evidence-hygiene-guard.yml` now enforces cleanliness on both `pull_request` and `push` (blocking new evidence/logs, `* (2).*` duplicates, and new top-level case collisions).
