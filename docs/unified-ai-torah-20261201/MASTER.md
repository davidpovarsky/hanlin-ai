# Hanlin × iTorah — Unified AI & Torah integration
תוכנית אב מאושרת לתיעוד | 2026-12-01 | IMPLEMENTATION NOT STARTED

## יעדי מוצר
- Notebook, Pinkha/Anytype ואוצריא צורכות TorahInspectorKit אחד; Hanlin המוטמע מתארח בתוך ה-Sheet שלו, לא בחלון נוסף.
- אוצריא וזית מקומיים, ספריא מקוון; התקנה אחת של הספרים והאינדקס, שימוש חוזר דרך App Group ו-provider registry.
- שיחות Hanlin SDK מתגלות באפליקציית Hanlin הראשית: קיצורי שמות האפליקציות בראש הסיידבאר במקום MiniApps. לחיצה מחליפה את תוכן המסך הראשי במסך היסטוריית האפליקציה, לא מרחיבה רשימה בסיידבאר. מסך ההיסטוריה נראה בשפה העיצובית של האפליקציה המקורית. MiniApps נשארים נגישים דרך יעד חלופי קיים/מתואם, לא מוסרים מהמוצר.
- פתיחת שיחה קיימת מאפשרת להמשיך אותה; עם המשך בפועל נוצר שיוך נוסף ל-Hanlin, אותו UUID והיסטוריה, ללא העתק. השיחה מופיעה גם ברשימה הרגילה של Hanlin וגם ברשימת המקור. שיוך אינו הרשאה.
- בסיס עיצוב Hanlin משותף (בועות, composer, models, thinking, tools, actions, motion, Markdown/OpenUI/A2UI); המארח מספק התאמת צבעים/רקע/טיפוגרפיה/Shell וקטלוג הרחבות תוכן מוגבל, לא מחליף את הצ'אט.
- תשתית כלים אחת ל-AI המוטמע, Hanlin הראשי ולקוחות חיצוניים כגון ChatGPT דרך MCP מרוחק; עבודה חיה בשני חלונות iPadOS. פס גרדיאנט עליון מונפש ועדין, מצב אמת, לחיצה פותחת הגדרות.

## תרשים ארכיטקטורה
```mermaid
flowchart TB
 H[Hanlin main] --> C[Canonical conversation service]
 N[Notebook] --> I[TorahInspectorKit]
 P[Pinkha] --> I
 O[Otzaria] --> I
 I --> S[Hanlin SDK embedded surface]
 S --> C
 I --> R[Provider registry]
 R --> L[Shared corpus SDK]
 L --> B[(seforim.db + Zayit index)]
 R --> F[Sefaria API]
 N --> D[Unified Documents SDK]
 P --> D
 O --> D
 S --> T[Scoped host tools]
 H --> G[Authenticated MCP gateway]
 X[External ChatGPT / MCP client] --> G
 G --> T
 T --> D
 T --> R
```
כל חץ הוא גבול חוזה, לא הרשאה אוטומטית. Gateway אינו מקור אמת למסמכים או מאגר שיחות חיצוניות.

## בסיס בדוק והפערים
סקירת מקור ב-1.12.2026: Hanlin snapshot 6917f97c כולל HanlinConversationStore/Record/Namespace, HanlinAppConversationStore (SwiftData), HanlinPrivateConversationStore שמצהיר שאין תמיכת multi-process/App Group; PresentationProfile, HostPresentationDescriptor, ShellRegistry, ComponentCatalogRegistry, ProfileResolver, HanlinChatAppearance, HanlinChatView, HanlinResearchShell. Namespace נועל app/account/workspace/space; אין לשנות app ישן באופן שמבטל אימות receipts. יש צורך בהפרדת זהות שיחה מהקשר execution.
Pinkha snapshot c94c5db54b: TorahEditorHostModifier, TorahEditorSession, TorahInspectorRepositoryFactory, AnytypeTorahWorkspace ו-TorahProviderRegistry; pin של TorahInspectorKit 414e0d3e95d53509381d233a23fcdd28ef24167a; host מציג commentaries/links/relatedDocuments/notes ו-search. AI בתוך sheet לא הוכח. אוצריא: ITorahSharedContainer, OtzariaDatabaseStorage, ZayitSearchDistribution, OtzariaHanlinConversationStore (private application support), OtzariaHanlinChatOwner/Session/View/HostAdapter. Notebook snapshot 308c9a1: NotebookKit/TextKit, NotebookUnifiedDocuments, NotebookHanlinMiniApps (לא הוכחה למנוע צ'אט מלא). שני App Groups בשימוש; preflight provisioning וחתימה נדרשים. אלה תצלומי מקור, לא הבטחה שאלה ראשי הענפים הנוכחיים. אין קבלת מוצר בשלב תכנון.

## בעלות וגבולות
PRO-01 — Hanlin SDK canonical conversation service, migration, host profile/theme/content catalog, sidebar/history route, common chat APIs. לא כותב את מתאמי התורה או gateway. 
PRO-02 — TorahInspectorKit, corpus access, Zayit/Sefaria, reader/editor adapters ב-Notebook/Pinkha/Maktabah, Unified Documents SDK seams, embedded chat integration לפי API של PRO-01. לא כותב מנוע שיחות או gateway.
PRO-03 — gateway/device bridge/MCP/auth/lifecycle/connection indicator SDK, integration manager היחיד, חתימה והפצה. לא מחליף implementations של PRO-01/02.
תתי-סוכנים של ChatGPT אם זמינים: לכל אחד lane, נתיבים בבעלות, base SHA, worktree, acceptance IDs, handoff. אם אינם זמינים, בצע סדרתית; לא להמציא סוכנים. אין worker כפול לאותו test/patch. לכל מודול בעל יחיד; PRO-03 מתאם עם מנהלי העבודות הפעילות בפרויקטים אחרים לפני שינוי pin/main.
מסלולים מקבילים לאחר הסכמת contracts; mocks רק לפיתוח, לא לקבלה. כל lane מתחיל ב-AGENTS.md, git status/HEAD/branches, owner/lease, disk, evidence ו-Asana. אין למחוק/לשנות worktree פעיל. תשתיות וארכיון בהתאם להוראות המארח; אין להכניס סודות או נתוני משתמש ל-Git. מסמכים אלה אינם הוראת פריסה לייצור לפני שערי קבלה.

## חוזים לאישור בתחילת העבודה (שמות מוצעים)
ConversationIdentity / membership / MessageOrigin / execution context (PRO-01); HostPresentationDescriptor extension עם typography/background/host slots, versioned catalogs + fallback (PRO-01); CorpusSnapshot / stable source ref / provider capabilities / Inspector host actions (PRO-02); HostCapabilityRegistry / scoped request and receipt / scene lease / connection state (PRO-03). ה-SDK המשותף אינו תלוי במוצר ספציפי. לכל שינוי API: גרסה/compatibility, fixtures, migration, typed errors, cancel, lifecycle. אין להמציא surface של SDK אם קיימת חלופה מקורית.
PRO-01 מוסר contract + tests לפני ה-consumers; PRO-02 ו-PRO-03 בונים נגד אותו pin; PRO-03 מרכיב integration branch אחד. PRO-03 בלבד מרכיב release candidate מתואם, בודק main/branch owner/release permission. אם פרויקט קיים מחייב אישור נוסף למיזוג/הפצה, לא לעקוף אותו.

## שערי קבלה
G0 מקור/ענפים/בעלות ומיפוי קיים, בלי duplicate. G1 API/format fixtures + unit tests. G2 native builds SDK וכל host, source parity ו-regression. G3 E2E ב-iPad פיזי: corpus install once, search/read offline, Inspector AI, write consent, cross-app conversation resume, themed history, ChatGPT MCP אמיתי, Hanlin חיצוני, split-screen, disconnect/reconnect/lock, revocation. G4 חתימות/entitlements provisioning בפועל, account isolation, migration rollback, perf/RTL/accessibility, version pins. G5 integration/release evidence: commits, build numbers, exact test counts/skips, artifact SHA, ASC processing/VALID ו-TestFlight install אם אפשר. אין לסמן PASS על compilation בלבד; פערי מכשיר/הרשאה מתועדים BLOCKED. אין להעביר תמלילי ChatGPT לתוך Hanlin בלי API ואישור מתאימים: רק Hanlin SDK conversations הן scope של shared history.
סנכרון ענן אינו תנאי לשיתוף מקומי במכשיר; רק reuse של sync נתמך ומאומת בשלב נפרד, בלי מנוע sync חדש. לא להבטיח פעילות בלתי מוגבלת ברקע: כאשר iPadOS משהה host, gateway מחזיר offline ולא מתחזה למכשיר חי.

## מסמכי ביצוע
- PRO-01: [Hanlin SDK and UI](PRO-01-HANLIN.md)
- PRO-02: [TorahInspectorKit](https://github.com/davidpovarsky/TorahInspectorKit/blob/docs/unified-ai-torah-20261201/docs/unified-ai-torah-20261201/PRO-02-TORAH.md)
- PRO-03: [External AI and release](PRO-03-BRIDGE.md)
