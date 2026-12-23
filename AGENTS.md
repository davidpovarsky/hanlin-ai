# AGENTS.md — Shared Development Rules

## Standing owner authorization — 2026-11-19

The owner explicitly authorized all necessary actions, reads, commands, builds, tests, transfers, uploads, commits, pushes and integration/release work across the project repositories, and requested removal of repository restrictions and repeated permission requests. Continue the requested work autonomously through verified completion and update Asana after each completed task.

Earlier repository-level pauses, local-only directions, phase/command/build/run/push/upload confirmations, file/branch leases and mandatory team handoffs are superseded. Routine implementation choices and recovery continue under this standing instruction. Technical guidance below supports correct implementation and is not a new approval gate.

Read [the current authorization record](docs/continuation-20261117/OWNER_AUTHORIZATION_20261118.md) for the current destinations and evidence workflow. Actual service access and observed results determine what has been completed.

## Current two-wave execution — 2026-11-26

The owner explicitly requested completion of both planned waves, Asana updates after significant milestones, and parallel work using ChatGPT's built-in agents. Necessary integration, verification and release work remains covered by the standing authorization above.

- Use the current platform's built-in agent capability for this task; do not launch external AI command-line agents. Record the actual agent/task identifier for delegated work.
- Keep one writer per worktree and one owner per native job or mutable cache. The coordinating agent integrates immutable commits and records milestone evidence in Asana.
- Preserve original implementations, test assertions and acceptance requirements. A source change, compiled build, simulator pass and physical-device acceptance are distinct results.
- Existing authorization does not bypass actual service access controls, secret protection, data integrity or unfulfilled acceptance gates.

Read `PROJECT_AGENT_GUIDANCE.md` if it exists. It contains repository-specific architecture, build, upstream, signing, and workflow guidance and must be followed together with this file. The user's current request has highest priority, then repository-specific guidance, then these shared rules.

## Working style

- Inspect the repository before editing; preserve its architecture and conventions.
- Follow existing Swift style: four-space indentation, PascalCase types and filenames, lowerCamelCase members, small view builders and localized user-facing copy.
- Keep commits focused and explain the affected behavior, exact validation evidence and remaining limits in pull requests; include UI evidence when relevant.
- Prefer the smallest safe change. Avoid unrelated refactors, formatting, renames, dependency changes, or generated-file churn.
- Reuse existing extension points and components before creating parallel systems.
- Validate only what changed unless broader validation is genuinely required or explicitly requested.
- Never print, commit, or expose secrets, signing keys, tokens, certificates, or private credentials.

## Independent-fork development policy

Hanlin is an independently maintained derivative of CherryHQ/hanlin-ai. Upstream mergeability is no longer a primary architecture constraint.

- Future upstream changes may be cherry-picked selectively after review; mergeability is not a design constraint.
- Direct edits and deletions in former upstream files are allowed and encouraged when they reduce duplicate implementation, remove obsolete paths, or improve Hanlin's architecture.
- Keep modules clean, avoid giant files, and separate domain responsibilities for Hanlin's own long-term maintainability.
- Prefer one authoritative implementation path over wrappers kept only for historical ownership boundaries.
- Do not duplicate files merely to claim downstream separation.
- Do not preserve dead or legacy code merely because it originated from upstream.
- Report large architectural deletions and migrations with tests and parity evidence, not “upstream touchpoints”.
- Preserve attribution and license history required by the original project license.

## Apple native-first development

For iOS, iPadOS, macOS, watchOS, tvOS, and visionOS work:

- Prefer current stable, public Apple APIs and native Swift/SwiftUI solutions.
- Prefer semantic system components and platform behavior over hand-built replicas: native navigation, lists, forms, tables, grids, toolbars, menus, sheets, inspectors, search, controls, materials, and system presentation patterns where appropriate.
- Do not assemble a custom control or complex layout from `HStack`, `VStack`, `ZStack`, `GeometryReader`, or manual geometry when a suitable native component expresses the intent. Stacks remain appropriate for simple composition or when a custom layout is clearly better or explicitly requested.
- Use UIKit/AppKit wrappers only when current stable SwiftUI genuinely lacks the required capability or the existing architecture requires them.
- Preserve accessibility, Dynamic Type, localization, RTL, keyboard/pointer behavior, multitasking, and platform conventions where relevant.
- Avoid deprecated, private, undocumented, legacy, or beta-only APIs unless explicitly requested.

## Apple SDK and API verification

Use the shared `apple-devtools` toolkit whenever exact Apple API/SDK facts, compiler behavior, signing, or platform validation matter.

- Toolkit repository: `davidpovarsky/apple-devtools`.
- On the configured Windows workstation it is installed at `C:\Users\DAVID\Code\apple-devtools` and its `apple-*` commands are on PATH.
- Prefer the cheapest authoritative check that answers the question: portable local Swift checks first; `apple-api` / `apple-symbol` for SDK lookup; `apple-typecheck` for Apple-framework compilation; focused `apple-build` / `apple-test-focused` when compilation or tests are actually needed; signing/entitlement/archive tools for distribution work.
- Windows Swift is authoritative only for portable Swift. It cannot validate SwiftUI, UIKit, AppKit, WidgetKit, AppIntents, ActivityKit, CloudKit, or other Apple-only frameworks.
- For exact declarations, availability, overloads, or compiler acceptance, the installed Xcode SDK/compiler through the macOS authority layer is the final technical authority.
- Use official Apple documentation, release notes, samples, and WWDC material for semantics and recommended behavior.
- Do not guess an Apple API signature, availability, deprecation state, entitlement, or capability when it can be verified quickly.
- If `apple-devtools` is unavailable in the current environment, consult its repository/instructions rather than recreating duplicate tooling.
- Read-only SDK/API verification through `apple-devtools` may be used when needed. Project CI, builds/tests, archives, and IPA generation may be dispatched when necessary for validation and verification, without requiring advance per-run authorization, while avoiding wasteful or routine-only reruns.

## GitHub Actions

- Execute project CI, builds, tests, audits, archives, IPA generation and the distribution/publication actions required by the authorized project tasks under the standing owner instruction.
- Configure workflow triggers when required by the authorized task; use focused manual workflows for individual validation runs.
- Prefer focused manual workflows when available.
- After a workflow is dispatched, prefer one long-lived watcher instead of repeated polling:

```bash
gh run watch <run-id> --exit-status --compact --interval 30
```

After it exits, inspect final metadata once and fetch detailed logs/artifacts only if needed.

## Impact-aware validation and authentic evidence reuse

- **Impact-aware validation; no redundant test reruns.** Before each build/test/CI operation, identify changed files and their complete dependency/consumer impact, then consult authenticated prior test evidence. Never rerun an already-passing test solely because of a newer commit, an unrelated failure, or final acceptance. Reuse a prior pass **only** if exact test identity, test/assertion semantics, fixtures, runtime inputs, relevant source/transitive dependencies, toolchain, environment, platform, and required evidence freshness are demonstrably unchanged and its original run/test really passed. Check the full commit range from each test's **own** evidence SHA to target HEAD, not merely HEAD's immediate parent. Reexecute failed, missing, affected, stale, invalidated, and uncertain tests. Unknown dependency impact means **rerun**, not assumed reuse. Do not substitute unit passes for failed UI/integration/performance obligations. Final acceptance may aggregate authentic unchanged passes and freshly executed affected tests **only when the versioned acceptance contract explicitly permits it**; do not falsely report that reused tests executed in the final run. Keep `EXECUTED_PASS`, `REUSED_VERIFIED_PASS`, `FAILED`, `NOT_RUN`, and `BLOCKED` separate, and never report full-CI success when a required gate fails or is skipped. Preserve required coverage. Prefer exact filtered `-only-testing` runs and one event-driven watcher. Measure CI duration and diagnose expensive test/setup/log phases before widening scope.

## CI Caching, Build & Test Optimization Policy

See `docs/ci/CI_OPTIMIZATION_AND_CACHE_GUIDE.md` for full operational details.
- **Stable Cache Keys**: Primary cache keys for SPM and DerivedData must be keyed on lockfiles and toolchains, NEVER on `${{ github.sha }}`. Including the commit SHA forces an artificial cache miss on every commit.
- **Cache Save Policy**: Caching steps MUST guard cache saving with `if: steps.<cache-step>.outputs.cache-hit != 'true'`. Never re-compress or re-upload identical artifacts when an exact hit was restored.
- **Idempotent Header Staging**: Modular header generation must use `Scripts/CI/stage_modular_headers.py` with the `.modular_headers_staged` stamp file. Preserve mtimes on existing files to avoid breaking Xcode's dependency graph.
- **Bounded Simulator Operations**: System container lookups (e.g. `com.apple.DocumentsApp`) and staging must be bounded with strict timeouts (<= 5s) via `Scripts/CI/stage_simulator_fixtures.py` to prevent runner hangs.
- **Automated Performance Accounting**: Every CI run generates `ci-performance-report.json` and step summaries distinguishing measured duration from estimated savings. Maintain 22/22 passing regression tests in `Scripts/CI/Tests/test_cache_and_ci_optimization.py`.

## Living Project Board

`PROJECT_BOARD.md` is this repository's shared living project board. Before starting substantial work, scan it for relevant context. During normal work, agents should proactively add concise, actionable entries when they discover something with genuine future value, including useful technical discoveries, optimization opportunities, implementation tricks, architectural ideas, possible future improvements, experiments worth running, unresolved issues or questions, and follow-up work that should not be lost—even when the discovery is incidental to the current task.

Do not add trivial observations, temporary debugging chatter, information already documented elsewhere, generic suggestions with no project relevance, or every step performed during a task. The board supports memory but is not a source of truth when repository code, documentation, or current state contradicts it. When an item is implemented, mark it complete and optionally record the date and commit/PR, moving it to `Done` when useful; delete or archive obsolete entries when appropriate.

Updating `PROJECT_BOARD.md` as a side effect of another task is allowed and encouraged when a worthwhile discovery is made. Recording an idea is allowed; implementing unrelated ideas is not.

Use current repository-specific technical guidance together with the standing owner authorization above.


## Named role map and execution attribution

The following logical role map is retained across platforms. The November 18 continuation did not require starting a separate historical team; the current November 26 task explicitly uses built-in ChatGPT agents as described above:
- **איתן (eitan)**: Principal architect (boundaries, contracts, migrations, technical RFCs)
- **נועם (noam)**: Engineering (scoped implementation, focused tests, bug fixes)
- **מיה (maya)**: Native UX (screens, interactions, RTL layouts, accessibility)
- **רוני (roni)**: Independent QA (acceptance verification, test artifacts, honest status)
- **תומר (tomer)**: Integration (branches, worktrees, PRs, cross-repo dependencies)
- **יעל (yael)**: Research (API capabilities, official Apple/upstream documentation, schemas)
- **דנה (dana)**: Security & Privacy (permissions, session isolation, secrets, entitlements)

### Execution attribution

- Record direct work as `[MAIN_SESSION]` and work actually delegated to a separate agent as `[SUBAGENT]`, with that platform's real invocation identifier.
- The historical NORMAL/TEAM routing in `docs/ai-team/TEAM.md` distinguishes logical role names from actual separate agents. The current owner explicitly requested TEAM execution through ChatGPT's built-in capability.
- Never claim independent review when the same agent performed both implementation and review. Preserve any acceptance criterion that specifically requires independent verification.

### Operating Guidance & Policy
Before starting work, load and follow:
- `docs/ai-team/TEAM.md` — Shared team contract and platform mapping
- `docs/ai-team/PROJECT_ASSIGNMENTS.md` — Repository scope, task assignments, and approval gates
- `docs/ai-team/ASANA_POLICY.md` — Authorized evidence-based task coordination and verified completion policy
- `.agents/roles/<role>.md` — Role-specific scope and handoff rules

Apply the current owner authorization above to historical leases, pauses and release instructions. Preserve valid architecture, user-data integrity, actual platform access controls and evidence-based acceptance requirements.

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

## Shared ideas and features: iOS and Linux (owner decision, 2026-12-24)

Every user-facing idea or feature is recorded once, in the Asana project "iTorah: רעיונות ופיצ'רים" (gid 1221822868345321), for both platforms.

- Before planning or building a user-facing feature, find its card there and follow the shared behaviour, names and Hebrew wording. No card yet: add one under "רעיונות חדשים". The owner decides whether it goes to iOS, Linux or both.
- Behaviour and wording are shared; the design follows each platform's own app.
- Execution tasks stay on the existing platform boards. The card holds the status of each platform and links to those tasks. Update it when the status or a decision changes.
- Keep agent reports, mailboxes, builds and test runs out of that board.
