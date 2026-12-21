# Antigravity Project Instructions

The current Hanlin two-wave execution is governed by root `AGENTS.md` and the dated execution note in `docs/ai-team/TEAM.md`: the owner explicitly requested ChatGPT built-in agents. Apply the actual platform API and invocation identifiers; preserve evidence-based acceptance and existing authorization.

This repository is configured for the persistent named AI team across Antigravity and Codex:
- **איתן (eitan)**: Architecture
- **נועם (noam)**: Engineering
- **מיה (maya)**: Native UX & RTL
- **רוני (roni)**: Independent QA & Evidence
- **תומר (tomer)**: Integration & PRs
- **יעל (yael)**: Research & Schemas
- **דנה (dana)**: Security & Permissions

## Two-Tier Execution Policy: NORMAL vs TEAM
1. **NORMAL Mode (Default):** Standard single-session execution. The agent identifies the active role, loads its instructions from `.agents/roles/<role>.md` and `docs/ai-team/PROJECT_ASSIGNMENTS.md`, and executes directly without invoking subagents. Documented in Asana as `[<Role> | <Specialty>] [MAIN_SESSION]`.
2. **TEAM Mode (Explicit Request Only):** Subagents are invoked via `invoke_subagent` ONLY when explicitly requested by the user ("עבוד במצב צוות" / "הפעל סוכני משנה"). Documented as `[<Role> | <Specialty>] [SUBAGENT]`.

## Required Context Loading
For all substantive work, review:
- Root `AGENTS.md` and repository-specific guidance
- `docs/ai-team/TEAM.md`
- `docs/ai-team/PROJECT_ASSIGNMENTS.md`
- `docs/ai-team/ASANA_POLICY.md`
- Agent profiles under `.agents/agents/` and roles under `.agents/roles/`

Autonomous Asana updates and verified task completion are authorized under the standards in `docs/ai-team/ASANA_POLICY.md`. All existing release gates, PR merges to main, and destructive actions require explicit owner approval.

<!-- itorah-hygiene-and-catalog-policy-20261221 -->
## Repository Cleanliness, Order & Cataloging Rules (Mandatory)

1. **Product Code, Tests & Real Docs Only (`EVIDENCE_ARCHIVE.md`):**
   - Never commit agent evidence, validation captures, QA run outputs, screenshots/videos, or logs into this repository (`evidence/`, `Evidence/`, `Verification/`, `artifacts/`, `reports/`, `docs/**/validation/`, `Documentation/Validation/`, `Documentation/QA/`, `*.log`, `*.stdout`, `*.stderr`, `*.ips`, `*.xcresult/` outside `Tests/`/`Fixtures/`/`testdata/`).
   - Store all evidence outside Git under `/mnt/development/projects/agent-evidence/hanlin-ai/<task>/` or untracked `.reports/`, and cite exact path + `SHA-256` in Asana.
2. **Branch & Structural Order:**
   - Always branch from an up-to-date, cleaned branch that already contains `EVIDENCE_ARCHIVE.md`, `CODE_ATLAS.md`, and `.github/workflows/evidence-hygiene-guard.yml`. Never branch from stale pre-cleanup commits.
   - Never commit duplicate root files (`* (2).*` such as `CLAUDE (2).md`), stray root logs/archives, or new top-level case-sensitivity collisions (`Docs/` vs `docs/`, `Scripts/` vs `scripts/`, `Tools/` vs `tools/`).
   - Keep local worktrees minimal and clean up temporary worktrees after pushing.
3. **Code Cataloging (`CODE_ATLAS.md` & `.github/code-atlas/current/`):**
   - Consult [`CODE_ATLAS.md`](CODE_ATLAS.md) and the live branch catalog ([`MODULES.md`](.github/code-atlas/current/MODULES.md) · [`TREE.txt`](.github/code-atlas/current/TREE.txt) · [`paths.tsv`](.github/code-atlas/current/paths.tsv) · [`symbols.tsv`](.github/code-atlas/current/symbols.tsv)) BEFORE broad searches or structural edits to respect module ownership and Upstream/Downstream boundaries.
   - Refresh the catalog when adding major modules, targets, or long-lived branches (`/mnt/development/tooling/bin/enforce_repo_hygiene_atlas.py`).
4. **Automated Enforcement:**
   - `.gitignore` and [`.github/workflows/evidence-hygiene-guard.yml`](.github/workflows/evidence-hygiene-guard.yml) (running on both `pull_request` and `push`) enforce these rules. Never delete, weaken, or bypass them.
5. **Continuous Sync, Merge & Zero-Loss Rules:**
   - Commit and push scoped work to `origin` at every milestone and before ending any session or handoff; never leave unique code stranded only in local worktrees or `/tmp`.
   - Before starting work and before opening/updating a PR, run `git fetch origin` and merge the active canonical integration base (`git merge --no-edit origin/<base>`) so branches never drift.
   - Never delete a worktree unless `git status --porcelain` is clean AND exact `HEAD` SHA is verified on GitHub (otherwise preserve to `sync/<host>-preserve-<date>/<slug>`). Never force-push shared branches; merges to `main`/release and signing require explicit owner approval.
<!-- /itorah-hygiene-and-catalog-policy-20261221 -->
