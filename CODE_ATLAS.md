# hanlin-ai · מפת קוד וקטלוג מאגר

<!-- code-atlas-live-sync-20261221 -->
## קטלוג חי לענף הנוכחי (`hanlin/sdk-consumer-index-flags-20261214-cbd5a77e`)

- **מאגר:** `davidpovarsky/hanlin-ai` · **ענף:** `hanlin/sdk-consumer-index-flags-20261214-cbd5a77e` · **בסיס מסונכרן:** `9023187e803b` · **תאריך סנכרון:** `2026-12-21`
- **סה״כ נתיבים במעקב (אחרי ניקיון):** `8,035` · **תיקיות קוד:** `941`
- **קבצי הקטלוג החי:** [תיקיות מימוש](.github/code-atlas/current/MODULES.md) · [עץ מלא](.github/code-atlas/current/TREE.txt) · [מפתח נתיבים](.github/code-atlas/current/paths.tsv) · [הצהרות קוד](.github/code-atlas/current/symbols.tsv)
- **כללי נקיות וראיות:** [`EVIDENCE_ARCHIVE.md`](EVIDENCE_ARCHIVE.md) · [`.github/workflows/evidence-hygiene-guard.yml`](.github/workflows/evidence-hygiene-guard.yml)

### עץ ברמה העליונה (hanlin/sdk-consumer-index-flags-20261214-cbd5a77e)

```text
  .agents/  (16)
  .codex/  (7)
  .gitattributes
  .github/  (29)
  .gitignore
  .renovaterc.json
  AGENTS.md
  AI-HLY-Info.plist
  AI_HLY/  (984)
  AI_HLY.xcodeproj/  (7)
  AI_HLYTests/  (396)
  AI_HLYUITests/  (63)
  CLAUDE.md
  CODE_ATLAS.md
  ChavrusaChatNotificationService/  (3)
  ChavrusaChatShare/  (3)
  ChavrusaChatTranslationProvider/  (10)
  Config.xcconfig.template
  DemoMiniApps/  (7)
  Docs/  (3)
  EVIDENCE_ARCHIVE.md
  Examples/  (57)
  Fixtures/  (114)
  GEMINI.md
  Generated/  (8)
  HanlinMiniAppsApp/  (22)
  HanlinMiniAppsExtensions/  (21)
  HanlinMiniAppsTests/  (16)
  HanlinMiniAppsUITests/  (5)
  HanlinScriptingWidgets/  (4)
  LICENSE
  PROJECT_AGENT_GUIDANCE.md
  PROJECT_BOARD.md
  Package.swift
  Packages/  (3383)
  README.md
  README_CN.md
  Reference/  (1043)
  RuntimeDependencies.lock.json
  Scripts/  (1305)
  Services/  (24)
  Skills/  (10)
  Tests/  (13)
  Tools/  (4)
  Vendor/  (4)
  capability-invariants.json
  capability-invariants.md
  cherry_icon.png
  docs/  (447)
  logo_3_0.png
  package-lock.json
  provider-conformance-summary.json
  recovery-state-before.txt
  scripts/  (1)
  test-results.jsonl
  tools/  (1)
```

### התפלגות נתיבים (hanlin/sdk-consumer-index-flags-20261214-cbd5a77e)

| סוג משוער | כמות | דוגמאות |
|---|---:|---|
| שירותים וליבה | 1705 | `AI_HLY/Downstream/AgentActivity/ProviderCapabilities.swift` · `AI_HLY/Downstream/AgentActivity/ProviderEventAdapter.swift` |
| בדיקות | 1523 | `AI_HLY/Downstream/RuntimeCore/Node/Host/Tests/DownstreamFixtures/child-process-bypass/package.json` · `AI_HLY/Downstream/RuntimeCore/Node/Host/Tests/DownstreamFixtures/child-process-bypass/server.mjs` |
| מסכים וממשק | 1277 | `AI_HLY/Base.lproj/Launch Screen.storyboard` · `AI_HLY/ChatView.swift` |
| מימוש | 1157 | `AI_HLY/AI_HLY.swift` · `AI_HLY/Downstream/AgentActivity/AgentActivityPersistence.swift` |
| תיעוד | 1067 | `.agents/agents/dana.md` · `.agents/agents/eitan.md` |
| משאבים ונכסים | 740 | `.gitattributes` · `.gitignore` |
| מודלים וחוזים | 341 | `AI_HLY/Downstream/AgentActivity/AgentActivityModels.swift` · `AI_HLY/Downstream/AgentActivity/ToolSchemaDecorator.swift` |
| בנייה וכלים | 225 | `.codex/agents/dana.toml` · `.codex/agents/eitan.toml` |
<!-- /code-atlas-live-sync-20261221 -->

## לפני כתיבה ובדיקות

1. בדקו את הענף ואת השינויים המקומיים (`git status --short --branch` ו־`git rev-parse HEAD`).
2. קראו את `AGENTS.md` / `CLAUDE.md` ואת `EVIDENCE_ARCHIVE.md` לפני הוספת קבצים.
3. שמרו על הפרדת Upstream/Downstream; אל תשמרו ראיות, לוגים או `.xcresult` בתוך המאגר (שמרו תחת `/mnt/development/projects/agent-evidence/hanlin-ai/` או `.reports/`).
4. ודאו שכל קובץ קוד חדש רשום ב־`Package.swift` / `.xcodeproj` / מניפסט הבנייה המתאים.
