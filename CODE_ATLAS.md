# hanlin-ai · מפת קוד וקטלוג מאגר

<!-- code-atlas-live-sync-20261221 -->
## קטלוג חי לענף הנוכחי (`codex/chatgpt-wave15-native-recovery-sdk-integration-20261216`)

- **מאגר:** `davidpovarsky/hanlin-ai` · **ענף:** `codex/chatgpt-wave15-native-recovery-sdk-integration-20261216` · **בסיס מסונכרן:** `ff436561b8e0` · **תאריך סנכרון:** `2026-12-21`
- **סה״כ נתיבים במעקב (אחרי ניקיון):** `7,089` · **תיקיות קוד:** `908`
- **קבצי הקטלוג החי:** [תיקיות מימוש](.github/code-atlas/current/MODULES.md) · [עץ מלא](.github/code-atlas/current/TREE.txt) · [מפתח נתיבים](.github/code-atlas/current/paths.tsv) · [הצהרות קוד](.github/code-atlas/current/symbols.tsv)
- **כללי נקיות וראיות:** [`EVIDENCE_ARCHIVE.md`](EVIDENCE_ARCHIVE.md) · [`.github/workflows/evidence-hygiene-guard.yml`](.github/workflows/evidence-hygiene-guard.yml)

### עץ ברמה העליונה (codex/chatgpt-wave15-native-recovery-sdk-integration-20261216)

```text
  .agents/  (16)
  .codex/  (7)
  .gitattributes
  .github/  (27)
  .gitignore
  .renovaterc.json
  AGENTS.md
  AI-HLY-Info.plist
  AI_HLY/  (855)
  AI_HLY.xcodeproj/  (7)
  AI_HLYTests/  (274)
  AI_HLYUITests/  (58)
  CLAUDE.md
  CODE_ATLAS.md
  ChavrusaChatNotificationService/  (3)
  ChavrusaChatShare/  (3)
  ChavrusaChatTranslationProvider/  (10)
  Config.xcconfig.template
  DemoMiniApps/  (7)
  Docs/  (3)
  EVIDENCE_ARCHIVE.md
  Examples/  (3)
  Fixtures/  (114)
  GEMINI.md
  Generated/  (8)
  HanlinMiniAppsApp/  (10)
  HanlinMiniAppsExtensions/  (21)
  HanlinMiniAppsTests/  (10)
  HanlinMiniAppsUITests/  (5)
  HanlinScriptingWidgets/  (4)
  LICENSE
  PROJECT_AGENT_GUIDANCE.md
  PROJECT_BOARD.md
  Package.swift
  Packages/  (2852)
  README.md
  README_CN.md
  Reference/  (1043)
  RuntimeDependencies.lock.json
  Scripts/  (1222)
  Services/  (24)
  Skills/  (10)
  Tests/  (13)
  Tools/  (4)
  Vendor/  (4)
  capability-invariants.json
  capability-invariants.md
  cherry_icon.png
  docs/  (445)
  logo_3_0.png
  package-lock.json
  provider-conformance-summary.json
  recovery-state-before.txt
  scripts/  (1)
  test-results.jsonl
  tools/  (1)
```

### התפלגות נתיבים (codex/chatgpt-wave15-native-recovery-sdk-integration-20261216)

| סוג משוער | כמות | דוגמאות |
|---|---:|---|
| שירותים וליבה | 1468 | `AI_HLY/Downstream/AgentActivity/ProviderCapabilities.swift` · `AI_HLY/Downstream/AgentActivity/ProviderEventAdapter.swift` |
| בדיקות | 1186 | `AI_HLY/Downstream/RuntimeCore/Node/Host/Tests/DownstreamFixtures/child-process-bypass/package.json` · `AI_HLY/Downstream/RuntimeCore/Node/Host/Tests/DownstreamFixtures/child-process-bypass/server.mjs` |
| מסכים וממשק | 1148 | `AI_HLY/Base.lproj/Launch Screen.storyboard` · `AI_HLY/ChatView.swift` |
| מימוש | 1052 | `AI_HLY/AI_HLY.swift` · `AI_HLY/Downstream/AgentActivity/AgentActivityPersistence.swift` |
| תיעוד | 1050 | `.agents/agents/dana.md` · `.agents/agents/eitan.md` |
| משאבים ונכסים | 666 | `.gitattributes` · `.gitignore` |
| מודלים וחוזים | 302 | `AI_HLY/Downstream/AgentActivity/AgentActivityModels.swift` · `AI_HLY/Downstream/AgentActivity/ToolSchemaDecorator.swift` |
| בנייה וכלים | 217 | `.codex/agents/dana.toml` · `.codex/agents/eitan.toml` |
<!-- /code-atlas-live-sync-20261221 -->

## לפני כתיבה ובדיקות

1. בדקו את הענף ואת השינויים המקומיים (`git status --short --branch` ו־`git rev-parse HEAD`).
2. קראו את `AGENTS.md` / `CLAUDE.md` ואת `EVIDENCE_ARCHIVE.md` לפני הוספת קבצים.
3. שמרו על הפרדת Upstream/Downstream; אל תשמרו ראיות, לוגים או `.xcresult` בתוך המאגר (שמרו תחת `/mnt/development/projects/agent-evidence/hanlin-ai/` או `.reports/`).
4. ודאו שכל קובץ קוד חדש רשום ב־`Package.swift` / `.xcodeproj` / מניפסט הבנייה המתאים.
