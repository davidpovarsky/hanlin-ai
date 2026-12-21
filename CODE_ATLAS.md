# Hanlin · שיחות וסוכנים

<!-- code-atlas-live-sync-20261221 -->
## קטלוג חי לענף הנוכחי (`it01/runtime-host-broker-test-teardown-20261217`)

- **מאגר:** `davidpovarsky/hanlin-ai` · **ענף:** `it01/runtime-host-broker-test-teardown-20261217` · **בסיס מסונכרן:** `782d11072259` · **תאריך סנכרון:** `2026-12-21`
- **סה״כ נתיבים במעקב (אחרי ניקיון):** `8,120` · **תיקיות קוד:** `948`
- **קבצי הקטלוג החי:** [תיקיות מימוש](.github/code-atlas/current/MODULES.md) · [עץ מלא](.github/code-atlas/current/TREE.txt) · [מפתח נתיבים](.github/code-atlas/current/paths.tsv) · [הצהרות קוד](.github/code-atlas/current/symbols.tsv)
- **כללי נקיות וראיות:** [`EVIDENCE_ARCHIVE.md`](EVIDENCE_ARCHIVE.md) · [`.github/workflows/evidence-hygiene-guard.yml`](.github/workflows/evidence-hygiene-guard.yml)

### עץ ברמה העליונה (it01/runtime-host-broker-test-teardown-20261217)

```text
  .agents/  (16)
  .codex/  (7)
  .gitattributes
  .github/  (30)
  .gitignore
  .renovaterc.json
  AGENTS.md
  AI-HLY-Info.plist
  AI_HLY/  (992)
  AI_HLY.xcodeproj/  (7)
  AI_HLYTests/  (408)
  AI_HLYUITests/  (64)
  CLAUDE.md
  CODE_ATLAS.md
  ChavrusaChatNotificationService/  (3)
  ChavrusaChatShare/  (3)
  ChavrusaChatTranslationProvider/  (10)
  Config.xcconfig.template
  DemoMiniApps/  (7)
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
  Packages/  (3419)
  README.md
  README_CN.md
  Reference/  (1043)
  RuntimeDependencies.lock.json
  Scripts/  (1331)
  Services/  (24)
  Skills/  (10)
  Tests/  (13)
  Tools/  (5)
  Vendor/  (4)
  capability-invariants.json
  capability-invariants.md
  cherry_icon.png
  docs/  (452)
  logo_3_0.png
  package-lock.json
  provider-conformance-summary.json
  recovery-state-before.txt
  test-results.jsonl
```

### התפלגות נתיבים (it01/runtime-host-broker-test-teardown-20261217)

| סוג משוער | כמות | דוגמאות |
|---|---:|---|
| שירותים וליבה | 1715 | `AI_HLY/Downstream/AgentActivity/ProviderCapabilities.swift` · `AI_HLY/Downstream/AgentActivity/ProviderEventAdapter.swift` |
| בדיקות | 1561 | `AI_HLY/Downstream/RuntimeCore/Node/Host/Tests/DownstreamFixtures/child-process-bypass/package.json` · `AI_HLY/Downstream/RuntimeCore/Node/Host/Tests/DownstreamFixtures/child-process-bypass/server.mjs` |
| מסכים וממשק | 1285 | `AI_HLY/Base.lproj/Launch Screen.storyboard` · `AI_HLY/ChatView.swift` |
| מימוש | 1167 | `AI_HLY/AI_HLY.swift` · `AI_HLY/Downstream/AgentActivity/AgentActivityPersistence.swift` |
| תיעוד | 1072 | `.agents/agents/dana.md` · `.agents/agents/eitan.md` |
| משאבים ונכסים | 750 | `.gitattributes` · `.gitignore` |
| מודלים וחוזים | 344 | `AI_HLY/Downstream/AgentActivity/AgentActivityModels.swift` · `AI_HLY/Downstream/AgentActivity/ToolSchemaDecorator.swift` |
| בנייה וכלים | 226 | `.codex/agents/dana.toml` · `.codex/agents/eitan.toml` |
<!-- /code-atlas-live-sync-20261221 -->

[תיקיות מימוש](.github/code-atlas/MODULES.md) · [עץ מלא](.github/code-atlas/TREE.txt) · [מפתח נתיבים](.github/code-atlas/paths.tsv) · [הצהרות נבחרות](.github/code-atlas/symbols.tsv)

**בחירת גרסה** · המדריך להלן מתייחס לענף ברירת המחדל `main`. לפני עריכה השוו את ענף העבודה ואת מזהה הגרסה. המפה מתעדת את מבנה הפרויקט ואינה מעניקה הרשאות כתיבה.

מדריכים נוספים למבנים אחרים באותו מאגר

- [`fix/hanlin-main-sdk-inventory-20261212-f0c3921f` · 59f9871035](.github/code-atlas/product/GUIDE.md)
- [`integration/hanlin-reviewed-sync-20261211` · 27a1442b94](.github/code-atlas/registry/GUIDE.md)
- [`fix/coherent-widget-runtime-20261211-3be487f3` · 48f747530c](.github/code-atlas/widget/GUIDE.md)

**davidpovarsky/hanlin-ai** · [עץ הגרסה](https://github.com/davidpovarsky/hanlin-ai/tree/1900ede53a731848c2984ba8affa5ce2b2035e57/) · 434 נתיבים

`main` · `1900ede53a731848c2984ba8affa5ce2b2035e57`

מקור ההשוואה — [CherryHQ/hanlin-ai](https://github.com/CherryHQ/hanlin-ai/tree/f3782a7b0e2542bda6a66066b820141416c2c8a7) · f3782a7b0e2542bda6a66066b820141416c2c8a7

## משימה לדוגמה · הוספת מידע לתצוגת שיחה

| תפקיד | מקום בעץ | דוגמה או הצהרה | השוואת הדוגמה |
|---|---|---|---|
| מודלים | [`AI_HLY/Model`](https://github.com/davidpovarsky/hanlin-ai/tree/1900ede53a731848c2984ba8affa5ce2b2035e57/AI_HLY/Model) | [`AI_HLY/Model/APIKeys.swift`](https://github.com/davidpovarsky/hanlin-ai/blob/1900ede53a731848c2984ba8affa5ce2b2035e57/AI_HLY/Model/APIKeys.swift)  | זהה למקור |
| שירותי שיחה | [`AI_HLY/Services/ChatServices`](https://github.com/davidpovarsky/hanlin-ai/tree/1900ede53a731848c2984ba8affa5ce2b2035e57/AI_HLY/Services/ChatServices) | [`AI_HLY/Services/ChatServices/ToolsAPI.swift`](https://github.com/davidpovarsky/hanlin-ai/blob/1900ede53a731848c2984ba8affa5ce2b2035e57/AI_HLY/Services/ChatServices/ToolsAPI.swift)  | זהה למקור |
| מסך | [`AI_HLY/ChatView.swift`](https://github.com/davidpovarsky/hanlin-ai/blob/1900ede53a731848c2984ba8affa5ce2b2035e57/AI_HLY/ChatView.swift) | ↩  | זהה למקור |
| רכיבים | [`AI_HLY/Views/Components`](https://github.com/davidpovarsky/hanlin-ai/tree/1900ede53a731848c2984ba8affa5ce2b2035e57/AI_HLY/Views/Components) | [`AI_HLY/Views/Components/ChatandFile.swift`](https://github.com/davidpovarsky/hanlin-ai/blob/1900ede53a731848c2984ba8affa5ce2b2035e57/AI_HLY/Views/Components/ChatandFile.swift)  | זהה למקור |

בגרסה זו אין שכבת Downstream של ענפי העבודה. לפני פיתוח הרחבה חדשה בדקו את מפת ענף המוצר. שמרו את מבנה המימוש המקורי.

## איפה משלבים שינוי

| תפקיד | מקום בעץ | דוגמה או הצהרה | השוואת הדוגמה |
|---|---|---|---|
| ניווט | [`AI_HLY/MainTabView.swift`](https://github.com/davidpovarsky/hanlin-ai/blob/1900ede53a731848c2984ba8affa5ce2b2035e57/AI_HLY/MainTabView.swift) | ↩  | זהה למקור |
| אחסון | [`AI_HLY/Services/DataServices`](https://github.com/davidpovarsky/hanlin-ai/tree/1900ede53a731848c2984ba8affa5ce2b2035e57/AI_HLY/Services/DataServices) | [`AI_HLY/Services/DataServices/PreLoad.swift`](https://github.com/davidpovarsky/hanlin-ai/blob/1900ede53a731848c2984ba8affa5ce2b2035e57/AI_HLY/Services/DataServices/PreLoad.swift)  | זהה למקור |
| מודלי ספק | [`AI_HLY/Services/ModelServices`](https://github.com/davidpovarsky/hanlin-ai/tree/1900ede53a731848c2984ba8affa5ce2b2035e57/AI_HLY/Services/ModelServices) | [`AI_HLY/Services/ModelServices/ModelDown.swift`](https://github.com/davidpovarsky/hanlin-ai/blob/1900ede53a731848c2984ba8affa5ce2b2035e57/AI_HLY/Services/ModelServices/ModelDown.swift)  | זהה למקור |
| הגדרות | [`AI_HLY/SettingsView.swift`](https://github.com/davidpovarsky/hanlin-ai/blob/1900ede53a731848c2984ba8affa5ce2b2035e57/AI_HLY/SettingsView.swift) | ↩  | זהה למקור |

הטבלה מתארת סדר בדיקה מומלץ. הדוגמאות בתיקיות הן נקודות עיון. התאימו את השינוי למחלקה או לממשק הקיימים לאחר בדיקת הקריאות והבעלות.

## לפני כתיבה ובדיקות

1. בדקו את הענף ואת השינויים המקומיים. קראו את הוראות המאגר והוראות התיקיות החלות על הקובץ. [`AGENTS.md`](https://github.com/davidpovarsky/hanlin-ai/blob/1900ede53a731848c2984ba8affa5ce2b2035e57/AGENTS.md)
2. השוו את שורות היעד למקור ולהיסטוריה. שמרו את קוד המקור ואת החוזים הקיימים. הרחבה מקומית שייכת לשכבת הפורק. נתיב חדש או שונה אינו הוכחת בעלות.
3. ודאו שהקובץ נכלל ביעד, בחבילה או ברישום הנכון. [`AI_HLY.xcodeproj/project.pbxproj`](https://github.com/davidpovarsky/hanlin-ai/blob/1900ede53a731848c2984ba8affa5ce2b2035e57/AI_HLY.xcodeproj/project.pbxproj)
4. התחילו בבדיקה הקרובה לפעולה, שחזרו את המקרה המקורי והוסיפו מקרה גבול. [`AI_HLY/Services/APIServices/APITest.swift`](https://github.com/davidpovarsky/hanlin-ai/blob/1900ede53a731848c2984ba8affa5ce2b2035e57/AI_HLY/Services/APIServices/APITest.swift)
5. ודאו שההפרש כולל רק את השינוי שלכם. תעדו גרסה, קבצים ובדיקות בפועל.

```sh
git status --short --branch
git rev-parse HEAD
git log -5 --oneline -- "AI_HLY/Model"
git diff --check
```

## עץ ברמה העליונה

```text
  .agents/  (16)
  .codex/  (7)
  .github/  (14)
  AGENTS.md
  AI_HLY/  (370)
  AI_HLY.xcodeproj/  (5)
  docs/  (7)
  scripts/  (1)
  tools/  (1)
```

## אינדקס לפי שמות ונתיבים

| סוג משוער | כמות | דוגמאות |
|---|---:|---|
| בנייה וכלים | 21 | [`AI-HLY-Info.plist`](https://github.com/davidpovarsky/hanlin-ai/blob/1900ede53a731848c2984ba8affa5ce2b2035e57/AI-HLY-Info.plist) · [`AI_HLY/AI_HLY.entitlements`](https://github.com/davidpovarsky/hanlin-ai/blob/1900ede53a731848c2984ba8affa5ce2b2035e57/AI_HLY/AI_HLY.entitlements) |
| מימוש נוסף | 1 | [`AI_HLY/AI_HLY.swift`](https://github.com/davidpovarsky/hanlin-ai/blob/1900ede53a731848c2984ba8affa5ce2b2035e57/AI_HLY/AI_HLY.swift) |
| מסכים ותצוגה | 15 | [`AI_HLY/ChatView.swift`](https://github.com/davidpovarsky/hanlin-ai/blob/1900ede53a731848c2984ba8affa5ce2b2035e57/AI_HLY/ChatView.swift) · [`AI_HLY/ListView.swift`](https://github.com/davidpovarsky/hanlin-ai/blob/1900ede53a731848c2984ba8affa5ce2b2035e57/AI_HLY/ListView.swift) |
| מודלים וחוזים | 12 | [`AI_HLY/Model/APIKeys.swift`](https://github.com/davidpovarsky/hanlin-ai/blob/1900ede53a731848c2984ba8affa5ce2b2035e57/AI_HLY/Model/APIKeys.swift) · [`AI_HLY/Model/ToolKeys.swift`](https://github.com/davidpovarsky/hanlin-ai/blob/1900ede53a731848c2984ba8affa5ce2b2035e57/AI_HLY/Model/ToolKeys.swift) |
| שירותים וגישור | 22 | [`AI_HLY/Services/DataServices/PreLoad.swift`](https://github.com/davidpovarsky/hanlin-ai/blob/1900ede53a731848c2984ba8affa5ce2b2035e57/AI_HLY/Services/DataServices/PreLoad.swift) · [`AI_HLY/Services/ChatServices/ToolsAPI.swift`](https://github.com/davidpovarsky/hanlin-ai/blob/1900ede53a731848c2984ba8affa5ce2b2035e57/AI_HLY/Services/ChatServices/ToolsAPI.swift) |
| בדיקות | 1 | [`AI_HLY/Services/APIServices/APITest.swift`](https://github.com/davidpovarsky/hanlin-ai/blob/1900ede53a731848c2984ba8affa5ce2b2035e57/AI_HLY/Services/APIServices/APITest.swift) |
| רכיבי ממשק | 8 | [`AI_HLY/Views/Components/ChatandFile.swift`](https://github.com/davidpovarsky/hanlin-ai/blob/1900ede53a731848c2984ba8affa5ce2b2035e57/AI_HLY/Views/Components/ChatandFile.swift) · [`AI_HLY/Views/Components/ImagePicker.swift`](https://github.com/davidpovarsky/hanlin-ai/blob/1900ede53a731848c2984ba8affa5ce2b2035e57/AI_HLY/Views/Components/ImagePicker.swift) |
| ניווט ופעולות | 1 | [`AI_HLY/VisionIntent.swift`](https://github.com/davidpovarsky/hanlin-ai/blob/1900ede53a731848c2984ba8affa5ce2b2035e57/AI_HLY/VisionIntent.swift) |

העץ משקף את גרסת המקור שלפני הוספת המדריך. הסיווג האוטומטי הוא כלי איתור. סימוני ההצהרות נלקחו מסריקה טקסטואלית של קובצי מפתח לפי מזהה Git. היקף הבדיקות במדריך הוא המלצה בלבד.
