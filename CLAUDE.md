# CLAUDE.md

## Standing owner authorization — 2026-11-19

The owner explicitly authorized all necessary actions, reads, commands, builds, tests, transfers, uploads, commits, pushes and integration/release work across the project repositories, and requested removal of repository restrictions and repeated permission requests. Continue the requested work autonomously through verified completion and update Asana after each completed task.

Earlier repository-level pauses, local-only directions, phase/command/build/run/push/upload confirmations, file/branch leases and mandatory team handoffs are superseded. Routine implementation choices and recovery continue under this standing instruction. Technical guidance below supports correct implementation and is not a new approval gate.

Read [the current authorization record](docs/continuation-20261117/OWNER_AUTHORIZATION_20261118.md) for the current destinations and evidence workflow. Actual service access and observed results determine what has been completed.

## Execution and reporting

Continue necessary implementation, integration, validation and uploads under the standing owner authorization. Resolve routine choices using current code and the task's intended result.

Use focused checks for changed behavior and preserve authenticated results for unaffected behavior. Start each required long-running operation once, record its identifier, and use one completion watcher while continuing independent work.

Share meaningful progress and verified outcomes with the owner. Update Asana as tasks are completed. Keep the distinction between a source change, a successful build, behavioral acceptance and physical-device evidence clear.

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

AI翰林院 (AI Hanlin Academy) is a comprehensive iOS AI workstation app integrating 20+ AI providers (OpenAI, Claude, Qwen, DeepSeek, GLM, etc.) with chat, vision analysis, knowledge management, and extensive tool integration capabilities.

## Build Commands

```bash
# Open project
open AI_HLY.xcodeproj

# Build: ⌘+B in Xcode
# Run: ⌘+R in Xcode
# Clean: ⌘+Shift+K in Xcode
```

## Architecture

### Core Structure

**Entry Point**: `AI_HLY/AI_HLY.swift`
- Initializes SwiftData ModelContainer with CloudKit sync
- Configures all data models and preloads defaults
- Handles `AI-Hanlin://` deep links

**Main Navigation**: `AI_HLY/MainTabView.swift`
- Chat and Library tabs; History, Profile and contextual Vision/MiniApps actions
- Independent companion target: HanlinMiniApps, entry HanlinMiniAppsApp/HanlinMiniAppsApp.swift
- Current build, native validation and release limits: docs/product-split/CURRENT_BUILD_AND_RUN.md

### Data Layer (SwiftData + CloudKit)

**Chat Models** (`AI_HLY/Model/`):
- `ChatRecords.swift` - Conversation metadata
- `ChatMessages.swift` - Messages with rich content
- `MemoryArchive.swift` - Long-term memory

**Configuration Models**:
- `AllModels.swift` - AI model definitions with capabilities (multimodal, reasoning, tools)
- `APIKeys.swift` - Encrypted API key storage
- `SearchKeys.swift`, `ToolKeys.swift` - Service configurations

**Knowledge Management**:
- `KnowledgeRecords.swift` - Knowledge base metadata
- `KnowledgeChunk.swift` - RAG-optimized content chunks

### Service Architecture

**API Services** (`AI_HLY/Services/APIServices/`):
- `APIManager.swift` - Unified streaming API abstraction for all providers
- `APIBalance.swift` - Usage tracking
- `APITest.swift` - Endpoint validation

**Tool System** (`AI_HLY/Services/ChatServices/`):
- `ChatTools.swift` - Tool registration/orchestration
- `ToolsAPI.swift` - Execution framework
- Individual tools: WebSearchTool, MapServices, WeatherServices, CalendarService, HealthServices, CodeServices, CanvasServices, TextToSpeech

**Specialized Services**:
- `VisionServices/` - Camera integration, OCR, image analysis
- `KnowledgeServices/` - RAG implementation, vector search
- `ModelServices/` - Local model inference via LLM.swift

### Key Patterns

**Streaming Responses**:
- `StreamData` struct defines content types (text, tools, images, etc.)
- Real-time updates via `@Published` properties
- Tool orchestration during streaming

**Model Capabilities**:
- Each model defines: multimodal, reasoning, tool_use flags
- UI adapts based on selected model capabilities
- Supports both cloud and local models

## Adding Features

### New AI Provider
1. Add model definition in `AllModels.swift` with capabilities
2. Implement API integration in `APIManager.swift`
3. Add provider icon to `Assets.xcassets`
4. Update UI in `ModelsView.swift`

### New Tool
1. Implement in `Services/ChatServices/`
2. Register in `ChatTools.swift`
3. Add API keys if needed in model definitions
4. Update settings UI

## Dependencies (Swift Package Manager)

- **LLM.swift** (1.8.0) - Local LLM support
- **CoreXLSX** (0.14.2) - Excel parsing
- **LaTeXSwiftUI** (1.5.0) - LaTeX rendering
- **MarkdownUI** (2.0.0) - Markdown display
- **SwiftSoup** (2.6.0) - HTML parsing
- **RichTextKit** (0.9.0) - Rich text editing
- **ZIPFoundation** (0.9.0) - Archive handling

## Development Notes

- **Requirements**: current Hanlin targets use iOS/iPadOS 27 and Swift 6; use the stable Xcode 27 toolchain selected by the repository workflows.
- **Data**: All models use SwiftData with automatic CloudKit sync
- **Localization**: Multi-language via `Localizable.xcstrings`
- **Deep Linking**: `AI-Hanlin://` URL scheme configured in Info.plist
- **Performance**: Heavy async/await usage, streaming for real-time UX

## Living Project Board

`PROJECT_BOARD.md` is this repository's shared living project board. Before starting substantial work, scan it for relevant context. During normal work, agents should proactively add concise, actionable entries when they discover something with genuine future value, including useful technical discoveries, optimization opportunities, implementation tricks, architectural ideas, possible future improvements, experiments worth running, unresolved issues or questions, and follow-up work that should not be lost—even when the discovery is incidental to the current task.

Do not add trivial observations, temporary debugging chatter, information already documented elsewhere, generic suggestions with no project relevance, or every step performed during a task. The board supports memory but is not a source of truth when repository code, documentation, or current state contradicts it. When an item is implemented, mark it complete and optionally record the date and commit/PR, moving it to `Done` when useful; delete or archive obsolete entries when appropriate.

Updating `PROJECT_BOARD.md` as a side effect of another task is allowed and encouraged when a worthwhile discovery is made. Recording an idea is allowed; implementing unrelated ideas is not.

Use current repository-specific technical guidance together with the standing owner authorization above.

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
