# Evidence archive

This repository holds product code, tests and real documentation only.
Agent evidence, validation captures, QA run outputs and logs are stored outside the code repository.

| | |
|---|---|
| Offload date | 2026-12-15 |
| Branch | `fix/expo-resource-output-20261214-3be487f3` |
| Last commit that still contained the offloaded files | `7fb1841c462241fe6559df64006b52e1d65eb802` |
| Files offloaded | 15689 (604,381,186 bytes) |
| Server archive | `/mnt/development/projects/agent-evidence/repo-offload-20261215/hanlin-ai/fix__expo-resource-output-20261214-3be487f3/evidence.tar.zst` |
| Archive SHA256 | `e08f4358d86e463e4e84e6b66ce5defd3574772be179da17035dc171c6dc40bc` |
| Manifest | `/mnt/development/projects/agent-evidence/repo-offload-20261215/hanlin-ai/fix__expo-resource-output-20261214-3be487f3/MANIFEST.tsv` |

Restore a file: `git checkout 7fb1841c462241fe6559df64006b52e1d65eb802 -- <path>` (history is unchanged), or extract the archive.

Files that are referenced by code, scripts, CI workflows, Xcode/SPM manifests or agent instructions,
team docs (`ai-team`), license/provenance files, top-level guides and every path that exists in the
upstream project were kept in place.

New evidence and logs: write them to `/mnt/development/projects/agent-evidence/<repo>/` or to the
untracked `.reports/` folder of your worktree, and reference them from Asana by path and SHA256.
`.gitignore` and `.github/workflows/evidence-hygiene-guard.yml` enforce this.

`CODE_ATLAS.md` maps describe their recorded reference versions; offloaded evidence paths listed there
are available at the commit above.

## Additional offload (2026-12-21)

| | |
|---|---|
| Offload date | 2026-12-21 |
| Branch | `fix/expo-resource-output-20261214-3be487f3` |
| Parent commit before offload | `2430923a5ca54c8b7ff3e13307d995859ed1109a` |
| Files offloaded | 1 (2,118 bytes) |
| Server archive | `/mnt/development/projects/agent-evidence/repo-offload-20261221/hanlin-ai/fix__expo-resource-output-20261214-3be487f3/evidence.tar.zst` |
| Archive SHA256 | `ade0b6d96bacb41d8f4c2c097ecf0f6d862b3c94b59740faebbab97959ca50c7` |
| Manifest | `/mnt/development/projects/agent-evidence/repo-offload-20261221/hanlin-ai/fix__expo-resource-output-20261214-3be487f3/MANIFEST.tsv` |

Restore: `git checkout 2430923a5ca54c8b7ff3e13307d995859ed1109a -- <path>` or extract the archive above.

<!-- hygiene-guard-v2-20261221 -->
Guard upgraded on `2026-12-21`: `.github/workflows/evidence-hygiene-guard.yml` now enforces cleanliness on both `pull_request` and `push` (blocking new evidence/logs, `* (2).*` duplicates, and new top-level case collisions).
