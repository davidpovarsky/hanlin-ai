# Hanlin · שיחות וסוכנים · ענף המרשם

[חזרה למפת המאגר](../../../CODE_ATLAS.md) · [תיקיות מימוש](MODULES.md) · [עץ מלא](TREE.md) · [מפתח נתיבים](paths.md) · [הצהרות נבחרות](symbols.tsv)

**davidpovarsky/hanlin-ai** · [עץ הגרסה](https://github.com/davidpovarsky/hanlin-ai/tree/27a1442b94726590aaeb2a9d8f2b8d1797b39038/) · 22,855 נתיבים

`integration/hanlin-reviewed-sync-20261211` · `27a1442b94726590aaeb2a9d8f2b8d1797b39038`

מקור ההשוואה — [CherryHQ/hanlin-ai](https://github.com/CherryHQ/hanlin-ai/tree/f3782a7b0e2542bda6a66066b820141416c2c8a7) · f3782a7b0e2542bda6a66066b820141416c2c8a7

## משימה לדוגמה · שמירת הודעה לאחר ניסיון חוזר

| תפקיד | מקום בעץ | דוגמה או הצהרה | השוואת הדוגמה |
|---|---|---|---|
| תצוגה וקישור לאירוע | [`AI_HLY/ChatView.swift`](https://github.com/davidpovarsky/hanlin-ai/blob/27a1442b94726590aaeb2a9d8f2b8d1797b39038/AI_HLY/ChatView.swift) | ↩ [ChatView](https://github.com/davidpovarsky/hanlin-ai/blob/27a1442b94726590aaeb2a9d8f2b8d1797b39038/AI_HLY/ChatView.swift#L22) | נתיב משותף שהשתנה |
| שינוי התור | [`AI_HLY/Downstream/ChatCore/ChatTurnStateOperations.swift`](https://github.com/davidpovarsky/hanlin-ai/blob/27a1442b94726590aaeb2a9d8f2b8d1797b39038/AI_HLY/Downstream/ChatCore/ChatTurnStateOperations.swift) | ↩ [ChatTurnStateOperations](https://github.com/davidpovarsky/hanlin-ai/blob/27a1442b94726590aaeb2a9d8f2b8d1797b39038/AI_HLY/Downstream/ChatCore/ChatTurnStateOperations.swift#L6) | ללא התאמה במקור |
| כתיבה מההקשר שנלכד | [`AI_HLY/Downstream/ChatCore/ChatTurnStateOperations+CapturedWrites.swift`](https://github.com/davidpovarsky/hanlin-ai/blob/27a1442b94726590aaeb2a9d8f2b8d1797b39038/AI_HLY/Downstream/ChatCore/ChatTurnStateOperations%2BCapturedWrites.swift) | ↩ [ChatTurnStateOperations](https://github.com/davidpovarsky/hanlin-ai/blob/27a1442b94726590aaeb2a9d8f2b8d1797b39038/AI_HLY/Downstream/ChatCore/ChatTurnStateOperations%2BCapturedWrites.swift#L5) | ללא התאמה במקור |
| בדיקת בעלות על הכתיבה | [`AI_HLYTests/HanlinRetryWriteAuthorityTests.swift`](https://github.com/davidpovarsky/hanlin-ai/blob/27a1442b94726590aaeb2a9d8f2b8d1797b39038/AI_HLYTests/HanlinRetryWriteAuthorityTests.swift) | ↩ [HanlinRetryWriteAuthorityTests](https://github.com/davidpovarsky/hanlin-ai/blob/27a1442b94726590aaeb2a9d8f2b8d1797b39038/AI_HLYTests/HanlinRetryWriteAuthorityTests.swift#L15) | ללא התאמה במקור |

שמרו את מצב השיחה בבעלים הקיים. קוד JavaScript להפעלה נמצא ב־HanlinScriptingApplicationScript ולא בגוף הסשן. לקובץ יישום חדש בדקו גם Package.swift, רישום Xcode ומניין המקורות.

## איפה משלבים שינוי

| תפקיד | מקום בעץ | דוגמה או הצהרה | השוואת הדוגמה |
|---|---|---|---|
| קלט ומקלדת | [`AI_HLY/Downstream/ChatInput`](https://github.com/davidpovarsky/hanlin-ai/tree/27a1442b94726590aaeb2a9d8f2b8d1797b39038/AI_HLY/Downstream/ChatInput) | [`AI_HLY/Downstream/ChatInput/HanlinFeedback.swift`](https://github.com/davidpovarsky/hanlin-ai/blob/27a1442b94726590aaeb2a9d8f2b8d1797b39038/AI_HLY/Downstream/ChatInput/HanlinFeedback.swift) [View](https://github.com/davidpovarsky/hanlin-ai/blob/27a1442b94726590aaeb2a9d8f2b8d1797b39038/AI_HLY/Downstream/ChatInput/HanlinFeedback.swift#L4) | ללא התאמה במקור |
| הצגה ועיצוב | [`AI_HLY/Downstream/ChatPresentation`](https://github.com/davidpovarsky/hanlin-ai/tree/27a1442b94726590aaeb2a9d8f2b8d1797b39038/AI_HLY/Downstream/ChatPresentation) | [`AI_HLY/Downstream/ChatPresentation/ChatMarkdownView.swift`](https://github.com/davidpovarsky/hanlin-ai/blob/27a1442b94726590aaeb2a9d8f2b8d1797b39038/AI_HLY/Downstream/ChatPresentation/ChatMarkdownView.swift) [ChatMarkdownView](https://github.com/davidpovarsky/hanlin-ai/blob/27a1442b94726590aaeb2a9d8f2b8d1797b39038/AI_HLY/Downstream/ChatPresentation/ChatMarkdownView.swift#L10) | ללא התאמה במקור |
| המרה לחוזי SDK | [`AI_HLY/Downstream/ChatCore/HanlinSDKMessageConversion.swift`](https://github.com/davidpovarsky/hanlin-ai/blob/27a1442b94726590aaeb2a9d8f2b8d1797b39038/AI_HLY/Downstream/ChatCore/HanlinSDKMessageConversion.swift) | ↩ [HanlinSDKMessageConversion](https://github.com/davidpovarsky/hanlin-ai/blob/27a1442b94726590aaeb2a9d8f2b8d1797b39038/AI_HLY/Downstream/ChatCore/HanlinSDKMessageConversion.swift#L5) | ללא התאמה במקור |
| גישור בין היישום לסקריפטים | [`AI_HLY/Downstream/ScriptingPlatform`](https://github.com/davidpovarsky/hanlin-ai/tree/27a1442b94726590aaeb2a9d8f2b8d1797b39038/AI_HLY/Downstream/ScriptingPlatform) | [`AI_HLY/Downstream/ScriptingPlatform/ScriptingPackageCardView.swift`](https://github.com/davidpovarsky/hanlin-ai/blob/27a1442b94726590aaeb2a9d8f2b8d1797b39038/AI_HLY/Downstream/ScriptingPlatform/ScriptingPackageCardView.swift) [ScriptingPackageCardView](https://github.com/davidpovarsky/hanlin-ai/blob/27a1442b94726590aaeb2a9d8f2b8d1797b39038/AI_HLY/Downstream/ScriptingPlatform/ScriptingPackageCardView.swift#L4) | ללא התאמה במקור |
| שירותי זמן ריצה | [`Packages/HanlinPlatform/Sources/HanlinScriptingApplicationRuntime`](https://github.com/davidpovarsky/hanlin-ai/tree/27a1442b94726590aaeb2a9d8f2b8d1797b39038/Packages/HanlinPlatform/Sources/HanlinScriptingApplicationRuntime) | [`Packages/HanlinPlatform/Sources/HanlinScriptingApplicationRuntime/HanlinScriptingSQLite.swift`](https://github.com/davidpovarsky/hanlin-ai/blob/27a1442b94726590aaeb2a9d8f2b8d1797b39038/Packages/HanlinPlatform/Sources/HanlinScriptingApplicationRuntime/HanlinScriptingSQLite.swift) [HanlinScriptingSQLiteStore](https://github.com/davidpovarsky/hanlin-ai/blob/27a1442b94726590aaeb2a9d8f2b8d1797b39038/Packages/HanlinPlatform/Sources/HanlinScriptingApplicationRuntime/HanlinScriptingSQLite.swift#L4) | ללא התאמה במקור |

הטבלה מתארת סדר בדיקה מומלץ. הדוגמאות בתיקיות הן נקודות עיון. התאימו את השינוי למחלקה או לממשק הקיימים לאחר בדיקת הקריאות והבעלות.

## לפני כתיבה ובדיקות

1. בדקו את הענף ואת השינויים המקומיים. קראו את הוראות המאגר והוראות התיקיות החלות על הקובץ. [`AGENTS.md`](https://github.com/davidpovarsky/hanlin-ai/blob/27a1442b94726590aaeb2a9d8f2b8d1797b39038/AGENTS.md)
2. השוו את שורות היעד למקור ולהיסטוריה. שמרו את קוד המקור ואת החוזים הקיימים. הרחבה מקומית שייכת לשכבת הפורק. נתיב חדש או שונה אינו הוכחת בעלות.
3. ודאו שהקובץ נכלל ביעד, בחבילה או ברישום הנכון. [`Package.swift`](https://github.com/davidpovarsky/hanlin-ai/blob/27a1442b94726590aaeb2a9d8f2b8d1797b39038/Package.swift) · [`AI_HLY.xcodeproj/project.pbxproj`](https://github.com/davidpovarsky/hanlin-ai/blob/27a1442b94726590aaeb2a9d8f2b8d1797b39038/AI_HLY.xcodeproj/project.pbxproj) · [`Scripts/Expo/package.json`](https://github.com/davidpovarsky/hanlin-ai/blob/27a1442b94726590aaeb2a9d8f2b8d1797b39038/Scripts/Expo/package.json) · [`Scripts/OpenUI/package.json`](https://github.com/davidpovarsky/hanlin-ai/blob/27a1442b94726590aaeb2a9d8f2b8d1797b39038/Scripts/OpenUI/package.json) · [`Scripts/NativeScript/package.json`](https://github.com/davidpovarsky/hanlin-ai/blob/27a1442b94726590aaeb2a9d8f2b8d1797b39038/Scripts/NativeScript/package.json) · [`Packages/HanlinExpoUI/package.json`](https://github.com/davidpovarsky/hanlin-ai/blob/27a1442b94726590aaeb2a9d8f2b8d1797b39038/Packages/HanlinExpoUI/package.json) · [`Scripts/ChatRendering/package.json`](https://github.com/davidpovarsky/hanlin-ai/blob/27a1442b94726590aaeb2a9d8f2b8d1797b39038/Scripts/ChatRendering/package.json)
4. התחילו בבדיקה הקרובה לפעולה, שחזרו את המקרה המקורי והוסיפו מקרה גבול. [`AI_HLYTests/HanlinRetryWriteAuthorityTests.swift`](https://github.com/davidpovarsky/hanlin-ai/blob/27a1442b94726590aaeb2a9d8f2b8d1797b39038/AI_HLYTests/HanlinRetryWriteAuthorityTests.swift) · [`AI_HLYTests/A2UITests.swift`](https://github.com/davidpovarsky/hanlin-ai/blob/27a1442b94726590aaeb2a9d8f2b8d1797b39038/AI_HLYTests/A2UITests.swift) · [`AI_HLYTests/CalendarToolTests.swift`](https://github.com/davidpovarsky/hanlin-ai/blob/27a1442b94726590aaeb2a9d8f2b8d1797b39038/AI_HLYTests/CalendarToolTests.swift) · [`AI_HLYTests/ChatCodeFenceTests.swift`](https://github.com/davidpovarsky/hanlin-ai/blob/27a1442b94726590aaeb2a9d8f2b8d1797b39038/AI_HLYTests/ChatCodeFenceTests.swift) · [`AI_HLYTests/ChatAutoFollowTests.swift`](https://github.com/davidpovarsky/hanlin-ai/blob/27a1442b94726590aaeb2a9d8f2b8d1797b39038/AI_HLYTests/ChatAutoFollowTests.swift)
5. ודאו שההפרש כולל רק את השינוי שלכם. תעדו גרסה, קבצים ובדיקות בפועל.

```sh
git status --short --branch
git rev-parse HEAD
git log -5 --oneline -- "AI_HLY/ChatView.swift"
git diff --check
```

## עץ ברמה העליונה

```text
  .agents/  (16)
  .codex/  (7)
  .github/  (27)
  AGENTS.md
  AI_HLY/  (989)
  AI_HLY.xcodeproj/  (7)
  AI_HLYTests/  (389)
  AI_HLYUITests/  (62)
  ChavrusaChatNotificationService/  (3)
  ChavrusaChatShare/  (3)
  ChavrusaChatTranslationProvider/  (10)
  DemoMiniApps/  (7)
  Examples/  (57)
  Fixtures/  (114)
  Generated/  (8)
  HanlinMiniAppsApp/  (22)
  HanlinMiniAppsExtensions/  (21)
  HanlinMiniAppsTests/  (16)
  HanlinMiniAppsUITests/  (5)
  HanlinScriptingWidgets/  (4)
  Package.swift
  Packages/  (3387)
  Reference/  (1043)
  Scripts/  (1305)
  Services/  (24)
  Skills/  (10)
  Tests/  (13)
  Tools/  (5)
  Vendor/  (4)
  docs/  (15273)
```

## אינדקס לפי שמות ונתיבים

| סוג משוער | כמות | דוגמאות |
|---|---:|---|
| בנייה וכלים | 757 | [`Package.swift`](https://github.com/davidpovarsky/hanlin-ai/blob/27a1442b94726590aaeb2a9d8f2b8d1797b39038/Package.swift) · [`AI-HLY-Info.plist`](https://github.com/davidpovarsky/hanlin-ai/blob/27a1442b94726590aaeb2a9d8f2b8d1797b39038/AI-HLY-Info.plist) |
| מימוש נוסף | 1122 | [`AI_HLY/Downstream/ChatInput/HanlinFeedback.swift`](https://github.com/davidpovarsky/hanlin-ai/blob/27a1442b94726590aaeb2a9d8f2b8d1797b39038/AI_HLY/Downstream/ChatInput/HanlinFeedback.swift) · [`AI_HLY/Downstream/ChatInput/HanlinMorphComposer.swift`](https://github.com/davidpovarsky/hanlin-ai/blob/27a1442b94726590aaeb2a9d8f2b8d1797b39038/AI_HLY/Downstream/ChatInput/HanlinMorphComposer.swift) |
| מסכים ותצוגה | 298 | [`AI_HLY/ChatView.swift`](https://github.com/davidpovarsky/hanlin-ai/blob/27a1442b94726590aaeb2a9d8f2b8d1797b39038/AI_HLY/ChatView.swift) · [`AI_HLY/Downstream/ChatInput/HanlinComposerPopupView.swift`](https://github.com/davidpovarsky/hanlin-ai/blob/27a1442b94726590aaeb2a9d8f2b8d1797b39038/AI_HLY/Downstream/ChatInput/HanlinComposerPopupView.swift) |
| מודלים וחוזים | 121 | [`AI_HLY/Model/APIKeys.swift`](https://github.com/davidpovarsky/hanlin-ai/blob/27a1442b94726590aaeb2a9d8f2b8d1797b39038/AI_HLY/Model/APIKeys.swift) · [`AI_HLY/Model/ToolKeys.swift`](https://github.com/davidpovarsky/hanlin-ai/blob/27a1442b94726590aaeb2a9d8f2b8d1797b39038/AI_HLY/Model/ToolKeys.swift) |
| אחסון ונתונים | 20 | [`AI_HLY/Downstream/ChatInput/HanlinDraftPersistence.swift`](https://github.com/davidpovarsky/hanlin-ai/blob/27a1442b94726590aaeb2a9d8f2b8d1797b39038/AI_HLY/Downstream/ChatInput/HanlinDraftPersistence.swift) · [`Packages/HanlinPlatform/Sources/HanlinScriptingApplicationRuntime/HanlinScriptingSQLite.swift`](https://github.com/davidpovarsky/hanlin-ai/blob/27a1442b94726590aaeb2a9d8f2b8d1797b39038/Packages/HanlinPlatform/Sources/HanlinScriptingApplicationRuntime/HanlinScriptingSQLite.swift) |
| ניווט ופעולות | 47 | [`AI_HLY/Downstream/ChatInput/HanlinComposerPopupCoordinator.swift`](https://github.com/davidpovarsky/hanlin-ai/blob/27a1442b94726590aaeb2a9d8f2b8d1797b39038/AI_HLY/Downstream/ChatInput/HanlinComposerPopupCoordinator.swift) · [`AI_HLY/Downstream/ScriptingPlatform/HanlinMiniAppCaptureCoordinator.swift`](https://github.com/davidpovarsky/hanlin-ai/blob/27a1442b94726590aaeb2a9d8f2b8d1797b39038/AI_HLY/Downstream/ScriptingPlatform/HanlinMiniAppCaptureCoordinator.swift) |
| שירותים וגישור | 263 | [`AI_HLY/Downstream/ScriptingPlatform/HanlinMiniAppAssistantAIService.swift`](https://github.com/davidpovarsky/hanlin-ai/blob/27a1442b94726590aaeb2a9d8f2b8d1797b39038/AI_HLY/Downstream/ScriptingPlatform/HanlinMiniAppAssistantAIService.swift) · [`Packages/HanlinPlatform/Sources/HanlinScriptingApplicationRuntime/RuntimeServices+Health.swift`](https://github.com/davidpovarsky/hanlin-ai/blob/27a1442b94726590aaeb2a9d8f2b8d1797b39038/Packages/HanlinPlatform/Sources/HanlinScriptingApplicationRuntime/RuntimeServices%2BHealth.swift) |
| מצב ובקרים | 111 | [`AI_HLY/Downstream/ChatCore/ChatTurnStateOperations.swift`](https://github.com/davidpovarsky/hanlin-ai/blob/27a1442b94726590aaeb2a9d8f2b8d1797b39038/AI_HLY/Downstream/ChatCore/ChatTurnStateOperations.swift) · [`AI_HLY/Downstream/ChatCore/ChatTurnStateOperations+CapturedWrites.swift`](https://github.com/davidpovarsky/hanlin-ai/blob/27a1442b94726590aaeb2a9d8f2b8d1797b39038/AI_HLY/Downstream/ChatCore/ChatTurnStateOperations%2BCapturedWrites.swift) |
| בדיקות | 1751 | [`AI_HLYTests/HanlinRetryWriteAuthorityTests.swift`](https://github.com/davidpovarsky/hanlin-ai/blob/27a1442b94726590aaeb2a9d8f2b8d1797b39038/AI_HLYTests/HanlinRetryWriteAuthorityTests.swift) · [`AI_HLYTests/A2UITests.swift`](https://github.com/davidpovarsky/hanlin-ai/blob/27a1442b94726590aaeb2a9d8f2b8d1797b39038/AI_HLYTests/A2UITests.swift) |
| רכיבי ממשק | 137 | [`HanlinScriptingWidgets/HanlinScriptingWidgets.swift`](https://github.com/davidpovarsky/hanlin-ai/blob/27a1442b94726590aaeb2a9d8f2b8d1797b39038/HanlinScriptingWidgets/HanlinScriptingWidgets.swift) · [`HanlinMiniAppsExtensions/Widgets/HanlinMiniAppsWidgets.swift`](https://github.com/davidpovarsky/hanlin-ai/blob/27a1442b94726590aaeb2a9d8f2b8d1797b39038/HanlinMiniAppsExtensions/Widgets/HanlinMiniAppsWidgets.swift) |

העץ משקף את גרסת המקור שלפני הוספת המדריך. הסיווג האוטומטי הוא כלי איתור. סימוני ההצהרות נלקחו מסריקה טקסטואלית של קובצי מפתח לפי מזהה Git. היקף הבדיקות במדריך הוא המלצה בלבד.
