# Evidence archive

This repository holds product code, tests and real documentation only.
Agent evidence, validation captures, QA run outputs and logs are stored outside the code repository.

| | |
|---|---|
| Enforcement date | 2026-12-21 |
| Branch | `codex/torah-inspector-pin-20261221` |
| Parent commit | `284b54803ab9708526cb19afcd5b89f36b72b141` |
| Files offloaded | 11335 (355,982,727 bytes) |
| Server archive | `/mnt/development/projects/agent-evidence/repo-offload-20261221/hanlin-ai/codex__torah-inspector-pin-20261221/evidence-delta.tar.zst` |
| Archive SHA256 | `0d58e46016d430ec0faf8a7f5e143dca42e6eecf870939dd6c9bac4b88bbc1bf` |
| Manifest | `/mnt/development/projects/agent-evidence/repo-offload-20261221/hanlin-ai/codex__torah-inspector-pin-20261221/MANIFEST.tsv` |

Restore any offloaded file: `git checkout 284b54803ab9708526cb19afcd5b89f36b72b141 -- <path>` (history is unchanged), or extract the archive.

Files referenced by code, scripts, CI workflows, Xcode/SPM/build manifests or agent instructions,
team docs (`ai-team`), license/provenance files, top-level guides and every path that exists in the
upstream project are kept in place.

New evidence and logs: write them to `/mnt/development/projects/agent-evidence/hanlin-ai/<task>/` or to the
untracked `.reports/` folder of your worktree, and reference them from Asana by path and SHA256.
`.gitignore` and `.github/workflows/evidence-hygiene-guard.yml` (on both `pull_request` and `push`) enforce this.

See [`CODE_ATLAS.md`](CODE_ATLAS.md) and `.github/code-atlas/current/` for the live repository catalog.

## Additional offload (2026-12-21)

| | |
|---|---|
| Offload date | 2026-12-21 |
| Branch | `codex/torah-inspector-pin-20261221` |
| Parent commit before offload | `6988bc6d50bb9120ef489f18fc1db2a1334b56ca` |
| Files offloaded | 3290 (150,190,846 bytes) |
| Server archive | `/mnt/development/projects/agent-evidence/repo-offload-20261221/hanlin-ai/codex__torah-inspector-pin-20261221/evidence-delta.tar.zst` |
| Archive SHA256 | `1ed4fbbb9afcb7f05c196ea44fff0375953b9c219945d72b822416341b7828be` |
| Manifest | `/mnt/development/projects/agent-evidence/repo-offload-20261221/hanlin-ai/codex__torah-inspector-pin-20261221/MANIFEST.tsv` |

Restore: `git checkout 6988bc6d50bb9120ef489f18fc1db2a1334b56ca -- <path>` or extract the archive above.
