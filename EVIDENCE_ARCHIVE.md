# Evidence archive

This repository holds product code, tests and real documentation only.
Agent evidence, validation captures, QA run outputs and logs are stored outside the code repository.

| | |
|---|---|
| Offload date | 2026-12-15 |
| Branch | `integration/hanlin-ui-next-wave-79ca-f0c3921f` |
| Last commit that still contained the offloaded files | `37ecb3b411cf141fd0d7f7b6cb373caad755dde0` |
| Files offloaded | 14911 (504,510,308 bytes) |
| Server archive | `/mnt/development/projects/agent-evidence/repo-offload-20261215/hanlin-ai/integration__hanlin-ui-next-wave-79ca-f0c3921f/evidence.tar.zst` |
| Archive SHA256 | `f998276c9ccbeb7b3f871bc688c73d307c30a7cb004f0a1d8663b94db3b52a1b` |
| Manifest | `/mnt/development/projects/agent-evidence/repo-offload-20261215/hanlin-ai/integration__hanlin-ui-next-wave-79ca-f0c3921f/MANIFEST.tsv` |

Restore a file: `git checkout 37ecb3b411cf141fd0d7f7b6cb373caad755dde0 -- <path>` (history is unchanged), or extract the archive.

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
| Branch | `feature/hanlin-voice-ui-20261215` |
| Parent commit before offload | `dca66ce53976c93ebe32a6e19f6843974a248472` |
| Files offloaded | 9 (58,450 bytes) |
| Server archive | `/mnt/development/projects/agent-evidence/repo-offload-20261221/hanlin-ai/feature__hanlin-voice-ui-20261215/evidence.tar.zst` |
| Archive SHA256 | `7f10331c751bbc1c4794c600bcc8a0655eee6cba4b8096b831a8ace390068aca` |
| Manifest | `/mnt/development/projects/agent-evidence/repo-offload-20261221/hanlin-ai/feature__hanlin-voice-ui-20261215/MANIFEST.tsv` |

Restore: `git checkout dca66ce53976c93ebe32a6e19f6843974a248472 -- <path>` or extract the archive above.

<!-- hygiene-guard-v2-20261221 -->
Guard upgraded on `2026-12-21`: `.github/workflows/evidence-hygiene-guard.yml` now enforces cleanliness on both `pull_request` and `push` (blocking new evidence/logs, `* (2).*` duplicates, and new top-level case collisions).
