# hanlin-ai · מפת קוד וקטלוג מאגר

<!-- code-atlas-live-sync-20261221 -->
## קטלוג חי לענף הנוכחי (`codex/renovate/33151dd9b97b/https-github.com-openclaw-openclaw-digest`)

- **מאגר:** `davidpovarsky/hanlin-ai` · **ענף:** `codex/renovate/33151dd9b97b/https-github.com-openclaw-openclaw-digest` · **בסיס מסונכרן:** `8ac7d56ccdda` · **תאריך סנכרון:** `2026-12-21`
- **סה״כ נתיבים במעקב (אחרי ניקיון):** `4,936` · **תיקיות קוד:** `683`
- **קבצי הקטלוג החי:** [תיקיות מימוש](.github/code-atlas/current/MODULES.md) · [עץ מלא](.github/code-atlas/current/TREE.txt) · [מפתח נתיבים](.github/code-atlas/current/paths.tsv) · [הצהרות קוד](.github/code-atlas/current/symbols.tsv)
- **כללי נקיות וראיות:** [`EVIDENCE_ARCHIVE.md`](EVIDENCE_ARCHIVE.md) · [`.github/workflows/evidence-hygiene-guard.yml`](.github/workflows/evidence-hygiene-guard.yml)

### עץ ברמה העליונה (codex/renovate/33151dd9b97b/https-github.com-openclaw-openclaw-digest)

```text
  .agents/  (16)
  .codex/  (7)
  .gitattributes
  .github/  (14)
  .gitignore
  .renovaterc.json
  AGENTS.md
  AI-HLY-Info.plist
  AI_HLY/  (969)
  AI_HLY.xcodeproj/  (7)
  AI_HLYTests/  (163)
  AI_HLYUITests/  (40)
  CLAUDE.md
  ChavrusaChatNotificationService/  (3)
  ChavrusaChatShare/  (3)
  ChavrusaChatTranslationProvider/  (10)
  Config.xcconfig.template
  DemoMiniApps/  (7)
  EVIDENCE_ARCHIVE.md
  Fixtures/  (32)
  GEMINI.md
  Generated/  (8)
  HanlinMiniAppsApp/  (6)
  HanlinMiniAppsTests/  (2)
  HanlinMiniAppsUITests/  (1)
  HanlinScriptingWidgets/  (7)
  LICENSE
  PROJECT_AGENT_GUIDANCE.md
  PROJECT_BOARD.md
  Packages/  (1837)
  README.md
  README_CN.md
  Reference/  (1041)
  RuntimeDependencies.lock.json
  Scripts/  (535)
  Skills/  (10)
  Tests/  (7)
  Tools/  (5)
  Vendor/  (3)
  capability-invariants.json
  capability-invariants.md
  cherry_icon.png
  docs/  (179)
  logo_3_0.png
  package-lock.json
  provider-conformance-summary.json
  recovery-state-before.txt
  scripts/  (1)
  test-results.jsonl
```

### התפלגות נתיבים (codex/renovate/33151dd9b97b/https-github.com-openclaw-openclaw-digest)

| סוג משוער | כמות | דוגמאות |
|---|---:|---|
| שירותים וליבה | 1146 | `AI_HLY/Downstream/AgentActivity/ProviderCapabilities.swift` · `AI_HLY/Downstream/AgentActivity/ProviderEventAdapter.swift` |
| תיעוד | 985 | `.agents/agents/dana.md` · `.agents/agents/eitan.md` |
| מסכים וממשק | 900 | `AI_HLY/Base.lproj/Launch Screen.storyboard` · `AI_HLY/ChatView.swift` |
| מימוש | 640 | `AI_HLY/AI_HLY.swift` · `AI_HLY/Downstream/AgentActivity/AgentActivityPersistence.swift` |
| בדיקות | 490 | `AI_HLY/Downstream/RuntimeCore/Node/Host/Tests/DownstreamFixtures/child-process-bypass/package.json` · `AI_HLY/Downstream/RuntimeCore/Node/Host/Tests/DownstreamFixtures/child-process-bypass/server.mjs` |
| משאבים ונכסים | 473 | `.gitattributes` · `.gitignore` |
| מודלים וחוזים | 194 | `AI_HLY/Assets.xcassets/modelscope.imageset/Contents.json` · `AI_HLY/Assets.xcassets/modelscope.imageset/modelscope-color 1.png` |
| בנייה וכלים | 108 | `.codex/agents/dana.toml` · `.codex/agents/eitan.toml` |
<!-- /code-atlas-live-sync-20261221 -->

## לפני כתיבה ובדיקות

1. בדקו את הענף ואת השינויים המקומיים (`git status --short --branch` ו־`git rev-parse HEAD`).
2. קראו את `AGENTS.md` / `CLAUDE.md` ואת `EVIDENCE_ARCHIVE.md` לפני הוספת קבצים.
3. שמרו על הפרדת Upstream/Downstream; אל תשמרו ראיות, לוגים או `.xcresult` בתוך המאגר (שמרו תחת `/mnt/development/projects/agent-evidence/hanlin-ai/` או `.reports/`).
4. ודאו שכל קובץ קוד חדש רשום ב־`Package.swift` / `.xcodeproj` / מניפסט הבנייה המתאים.
