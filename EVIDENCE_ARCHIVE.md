# Evidence archive

This repository holds product code, tests and real documentation only.
Agent evidence, validation captures, QA run outputs and logs are stored outside the code repository.

| | |
|---|---|
| Enforcement date | 2026-12-21 |
| Branch | `audit/share-pr68-source-authority-20261213-3be487f3` |
| Parent commit | `a2b301e26e723f0a6fcfdc4a590910bd5a28c24a` |
| Files offloaded | 14850 (506,154,304 bytes) |
| Server archive | `/mnt/development/projects/agent-evidence/repo-offload-20261221/hanlin-ai/audit__share-pr68-source-authority-20261213-3be487f3/evidence-delta.tar.zst` |
| Archive SHA256 | `cdd3eee01043775afac431b8bca99e4fc996b012a3df131af1d1ef8af0c9b2fb` |
| Manifest | `/mnt/development/projects/agent-evidence/repo-offload-20261221/hanlin-ai/audit__share-pr68-source-authority-20261213-3be487f3/MANIFEST.tsv` |

Restore any offloaded file: `git checkout a2b301e26e723f0a6fcfdc4a590910bd5a28c24a -- <path>` (history is unchanged), or extract the archive.

Files referenced by code, scripts, CI workflows, Xcode/SPM/build manifests or agent instructions,
team docs (`ai-team`), license/provenance files, top-level guides and every path that exists in the
upstream project are kept in place.

New evidence and logs: write them to `/mnt/development/projects/agent-evidence/hanlin-ai/<task>/` or to the
untracked `.reports/` folder of your worktree, and reference them from Asana by path and SHA256.
`.gitignore` and `.github/workflows/evidence-hygiene-guard.yml` (on both `pull_request` and `push`) enforce this.

See [`CODE_ATLAS.md`](CODE_ATLAS.md) and `.github/code-atlas/current/` for the live repository catalog.

<!-- hygiene-guard-v2-20261221 -->
Guard upgraded on `2026-12-21`: `.github/workflows/evidence-hygiene-guard.yml` now enforces cleanliness on both `pull_request` and `push` (blocking new evidence/logs, `* (2).*` duplicates, and new top-level case collisions).
