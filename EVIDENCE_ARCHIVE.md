# Evidence archive

This repository holds product code, tests and real documentation only.
Agent evidence, validation captures, QA run outputs and logs are stored outside the code repository.

| | |
|---|---|
| Enforcement date | 2026-12-21 |
| Branch | `codex/renovate/33151dd9b97b/https-github.com-openclaw-openclaw-digest` |
| Parent commit | `8ac7d56ccddaf48a2e69309486309c464e3a5687` |
| Files offloaded | 830 (18,307,426 bytes) |
| Server archive | `/mnt/development/projects/agent-evidence/repo-offload-20261221/hanlin-ai/codex__renovate__33151dd9b97b__https-github.com-openclaw-openclaw-digest/deduplicated-in-repo-blob-index-and-git-parent` |
| Archive SHA256 | `-` |
| Manifest | `/mnt/development/projects/agent-evidence/repo-offload-20261221/hanlin-ai/codex__renovate__33151dd9b97b__https-github.com-openclaw-openclaw-digest/MANIFEST.tsv` |

Restore any offloaded file: `git checkout 8ac7d56ccddaf48a2e69309486309c464e3a5687 -- <path>` (history is unchanged), or extract the archive.

Files referenced by code, scripts, CI workflows, Xcode/SPM/build manifests or agent instructions,
team docs (`ai-team`), license/provenance files, top-level guides and every path that exists in the
upstream project are kept in place.

New evidence and logs: write them to `/mnt/development/projects/agent-evidence/hanlin-ai/<task>/` or to the
untracked `.reports/` folder of your worktree, and reference them from Asana by path and SHA256.
`.gitignore` and `.github/workflows/evidence-hygiene-guard.yml` (on both `pull_request` and `push`) enforce this.

See [`CODE_ATLAS.md`](CODE_ATLAS.md) and `.github/code-atlas/current/` for the live repository catalog.
