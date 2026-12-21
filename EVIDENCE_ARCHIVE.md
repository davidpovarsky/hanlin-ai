# Evidence archive

This repository holds product code, tests and real documentation only.
Agent evidence, validation captures, QA run outputs and logs are stored outside the code repository.

| | |
|---|---|
| Enforcement date | 2026-12-21 |
| Branch | `it01/rich-editor-entry-20261218` |
| Parent commit | `e2fe16015fbbac09e9e7482e67e14689d77233ec` |
| Files offloaded | 11418 (370,918,741 bytes) |
| Server archive | `/mnt/development/projects/agent-evidence/repo-offload-20261221/hanlin-ai/it01__rich-editor-entry-20261218/evidence-delta.tar.zst` |
| Archive SHA256 | `414bc4e66c74d67d96200fb8cd08f078beeba8c2b1959bcf5ac6b2ec3372635f` |
| Manifest | `/mnt/development/projects/agent-evidence/repo-offload-20261221/hanlin-ai/it01__rich-editor-entry-20261218/MANIFEST.tsv` |

Restore any offloaded file: `git checkout e2fe16015fbbac09e9e7482e67e14689d77233ec -- <path>` (history is unchanged), or extract the archive.

Files referenced by code, scripts, CI workflows, Xcode/SPM/build manifests or agent instructions,
team docs (`ai-team`), license/provenance files, top-level guides and every path that exists in the
upstream project are kept in place.

New evidence and logs: write them to `/mnt/development/projects/agent-evidence/hanlin-ai/<task>/` or to the
untracked `.reports/` folder of your worktree, and reference them from Asana by path and SHA256.
`.gitignore` and `.github/workflows/evidence-hygiene-guard.yml` (on both `pull_request` and `push`) enforce this.

See [`CODE_ATLAS.md`](CODE_ATLAS.md) and `.github/code-atlas/current/` for the live repository catalog.
