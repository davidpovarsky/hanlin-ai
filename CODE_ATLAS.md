# Hanlin · שיחות וסוכנים

<!-- code-atlas-live-sync-20261221 -->
## קטלוג חי לענף הנוכחי (`it01/register-original-sdk-native-publisher-20261217`)

- **מאגר:** `davidpovarsky/hanlin-ai` · **ענף:** `it01/register-original-sdk-native-publisher-20261217` · **בסיס מסונכרן:** `c485c95bd840` · **תאריך סנכרון:** `2026-12-21`
- **סה״כ נתיבים במעקב (אחרי ניקיון):** `439` · **תיקיות קוד:** `10`
- **קבצי הקטלוג החי:** [תיקיות מימוש](.github/code-atlas/current/MODULES.md) · [עץ מלא](.github/code-atlas/current/TREE.txt) · [מפתח נתיבים](.github/code-atlas/current/paths.tsv) · [הצהרות קוד](.github/code-atlas/current/symbols.tsv)
- **כללי נקיות וראיות:** [`EVIDENCE_ARCHIVE.md`](EVIDENCE_ARCHIVE.md) · [`.github/workflows/evidence-hygiene-guard.yml`](.github/workflows/evidence-hygiene-guard.yml)

### עץ ברמה העליונה (it01/register-original-sdk-native-publisher-20261217)

```text
  .agents/  (16)
  .codex/  (7)
  .github/  (17)
  .gitignore
  AGENTS.md
  AI-HLY-Info.plist
  AI_HLY/  (370)
  AI_HLY.xcodeproj/  (5)
  CLAUDE.md
  CODE_ATLAS.md
  Config.xcconfig.template
  EVIDENCE_ARCHIVE.md
  GEMINI.md
  LICENSE
  PROJECT_BOARD.md
  README.md
  README_CN.md
  cherry_icon.png
  docs/  (7)
  logo_3_0.png
  package-lock.json
  scripts/  (1)
  tools/  (1)
```

### התפלגות נתיבים (it01/register-original-sdk-native-publisher-20261217)

| סוג משוער | כמות | דוגמאות |
|---|---:|---|
| משאבים ונכסים | 313 | `.gitignore` · `AI_HLY.xcodeproj/project.xcworkspace/contents.xcworkspacedata` |
| תיעוד | 31 | `.agents/agents/dana.md` · `.agents/agents/eitan.md` |
| בנייה וכלים | 28 | `.codex/agents/dana.toml` · `.codex/agents/eitan.toml` |
| מסכים וממשק | 25 | `AI_HLY/Base.lproj/Launch Screen.storyboard` · `AI_HLY/ChatView.swift` |
| מודלים וחוזים | 20 | `AI_HLY/Assets.xcassets/modelscope.imageset/Contents.json` · `AI_HLY/Assets.xcassets/modelscope.imageset/modelscope-color 1.png` |
| שירותים וליבה | 18 | `AI_HLY/Services/APIServices/APIBalance.swift` · `AI_HLY/Services/ChatServices/APIManager.swift` |
| מימוש | 3 | `AI_HLY/AI_HLY.swift` · `AI_HLY/VisionIntent.swift` |
| בדיקות | 1 | `AI_HLY/Services/APIServices/APITest.swift` |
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
