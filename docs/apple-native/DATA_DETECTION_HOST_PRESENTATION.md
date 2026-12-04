# Original DataDetection Tool and Composer presentation

Owner: `HANLIN-COMPLETION-PRO/apple_media`. Isolated branch:
`hanlin/completion-data-detection-host-a88b616f`, based on exact verified source
`f63406e8ce9f5f34b06fe5f0739725e9f011441c`.

## Original integration seams

The new `AppleNativeTool+DataDetection.swift` extends the original App tool and
uses the existing `HanlinComposerConfiguration`, `NativeUIBlock`,
`HanlinAppleDataDetectionHostRequest` and `HanlinAppleJSONValueTransport`.
There is no new detection engine, permission store, renderer or file service.

| Seam | Purpose |
|---|---|
| `AppleNativeTool.dataDetectionToolDescription` | Original operation and pagination semantics for tool metadata. |
| `AppleNativeTool.dataDetectionComposer` | Existing optional Composer fields and explicit checking-type selection. |
| `validateDataDetectionInputs(operationID:parameters:inputCount:)` | Canonical original Host request decoder; exactly zero attachments. |
| `applyDataDetectionComposer(configuration:operationID:parameters:)` | Apply only detect settings; validate all overrides before replacing parameters. |
| `dataDetectionDecodedResult(_:)` | Bounded original DTO decoding and native-result admission, explicitly nonisolated. |
| `dataDetectionPresentationBlocks(_:locale:)` | Typed original native card projection. |
| `dataDetectionResultBlocks(json:context:)` | Off-UI decode task with cancellation propagation, followed by bounded original card construction. |

The root agent owns central Kind/name/description/schema/dispatch, broker and
global capability registration, input binding and the existing localization
catalog. These files do not install a second builtin tool or change any of
those central files. The intended family is `dataDetection`, with tool name
`apple_data_detection` when the original central owner registers it.

## Data and user interaction

Actual match text and absolute UTF16 start/length are retained. Native URL,
phone number, time-zone identifier, duration (including zero) and native
address/transit component keys and values remain optional. Dates use the
original DTO formatter, including represented fractional seconds, and are
explicitly labelled UTC; a separately returned native time zone is not
inferred when absent. Original number/date codecs are not replaced.

All actions are explicit `copyText`. Block and item URLs remain nil as well:
the original renderer can synthesize an Open action from `item.url`. No map,
phone, calendar, web or transit target is manufactured, and no URL is opened
automatically. The source JSON and grant/path/file payloads are not displayed
as result cards. This operation accepts text and creates no artifacts.

The typed result remains complete in the original tool response. Its visible
projection shows at most 50 returned matches, 32 components per shown match,
and 2,048 characters per value. Each corresponding truncation is stated.
Copy actions preserve the full returned value for shown fields. The card
counts matches in this page, not all matches in the source. Native ordering,
offset and nextOffset are retained. Empty pages, match-limit stops, output-byte
stops and a first unreturned match that does not fit the byte budget have
distinct messages. An unchanged nextOffset never promises progress with the
same byte budget; the user must raise that budget or narrow the source range.

`checkingType = model` preserves the model's complete native type selection;
`all` explicitly selects the five public types; a concrete choice selects one
native type. Limit, offset and output-byte controls have no default override.
Explicit zero offset is retained. The canonical original request decoder
rejects fractional or out-of-range integer controls. Capability requests do
not inherit scan options. No optional Toggle is introduced.

## Validation and acceptance boundaries

Native family acceptance is the existing source-qualified 58 unchanged
native cases plus two corrected cases, the separate original-generator case,
the generic iOS27 arm64+x86_64 compile and both installed TypeScript compiler
receipts. These are not rerun by this presentation change.

`HanlinAppleDataDetectionToolIntegrationTests.swift` now declares 17 methods
and 42 parameterized cases. Its original-App tests cover an actual typed
native response, passive native capabilities, optional metadata and exact
dates, copy-only URLs, empty/partial/zero-progress pages, bounded previews,
malformed results, cancellation and canonical Host/Composer seams. They
remain **source-only / NOT_RUN** until
the original App owner admits that exact integrated source. Portable Swift
grammar parsing does not establish App typechecking, native rendering,
accessibility, interaction or device acceptance. Root central exposure and
the full App/SDK/agent/Runtime/UI routes remain separate acceptance gates.

## Localization pairs for the existing root-owned catalog

These are the intended English/Hebrew pairs; this leaf does not edit resource
tables. Existing keys can be reused by the central owner.

| Key / English | Hebrew |
|---|---|
| Data detection | זיהוי מידע בטקסט |
| Data detection settings | הגדרות זיהוי מידע בטקסט |
| Find in the text | מה לזהות בטקסט |
| From your message | לפי ההודעה שלך |
| All supported types | כל הסוגים הנתמכים |
| Matches per page | התאמות בכל דף תוצאות |
| Skip native matches | דילוג על התאמות מקוריות |
| Maximum result bytes | גודל תוצאה מרבי בבתים |
| Supported text detection | סוגי זיהוי טקסט נתמכים |
| Detected values are returned for review. Nothing is opened automatically. | הערכים שזוהו מוחזרים לעיון. שום דבר אינו נפתח אוטומטית. |
| Supported result types | סוגי תוצאות נתמכים |
| Maximum text length (UTF-16) | אורך טקסט מרבי (UTF-16) |
| Maximum matches per page | מספר התאמות מרבי בדף תוצאות |
| Matches in this page | התאמות בדף התוצאות הזה |
| Skipped native matches | התאמות מקוריות שדולגו |
| Requested result types | סוגי תוצאות שהתבקשו |
| Showing %lld of %lld matches returned in this page. | מוצגות %lld מתוך %lld ההתאמות שהוחזרו בדף הזה. |
| Next match offset | היסט ההתאמה הבאה |
| Copy next match offset | העתקת היסט ההתאמה הבאה |
| The first remaining match does not fit the output budget. Increase the budget or choose a smaller text range before requesting this page again. | ההתאמה הראשונה שנותרה אינה נכנסת במגבלת גודל התוצאה. יש להגדיל את המגבלה או לבחור טווח טקסט קטן יותר לפני בקשה חוזרת של הדף הזה. |
| More native matches were observed. Request the next page with the returned match offset. | נמצאו התאמות מקוריות נוספות. אפשר לבקש את הדף הבא באמצעות היסט ההתאמה שהוחזר. |
| No matches were returned for this page. | לא הוחזרו התאמות בדף התוצאות הזה. |
| Native text detection completed for this page. | הזיהוי המקורי הושלם עבור דף התוצאות הזה. |
| This page stopped at the output byte limit. The total number of native matches is unknown. | הדף נעצר במגבלת גודל התוצאה. מספר ההתאמות המקוריות הכולל אינו ידוע. |
| This page stopped at the match limit. The total number of native matches is unknown. | הדף נעצר במגבלת מספר ההתאמות. מספר ההתאמות המקוריות הכולל אינו ידוע. |
| Matched text | הטקסט שזוהה |
| Source start (UTF-16) | מיקום ההתחלה במקור (UTF-16) |
| Source length (UTF-16) | האורך במקור (UTF-16) |
| Copy matched text | העתקת הטקסט שזוהה |
| Copy source range | העתקת הטווח במקור |
| Detected URL | כתובת URL שזוהתה |
| Copy detected URL | העתקת כתובת URL שזוהתה |
| Date and time (UTC) | תאריך ושעה (UTC) |
| Copy exact detected date | העתקת התאריך המדויק שזוהה |
| Detected time zone | אזור זמן שזוהה |
| Copy detected time zone | העתקת אזור הזמן שזוהה |
| Detected duration (seconds) | משך שזוהה (בשניות) |
| Copy detected duration | העתקת המשך שזוהה |
| Detected phone number | מספר טלפון שזוהה |
| Copy detected phone number | העתקת מספר הטלפון שזוהה |
| Copy detected component | העתקת הרכיב שזוהה |
| Long values are shortened in this preview. Copy preserves the complete returned value. | ערכים ארוכים מקוצרים בתצוגה המקדימה. ההעתקה שומרת את הערך המלא שהוחזר. |
| Showing %lld of %lld native components. | מוצגים %lld מתוך %lld הרכיבים המקוריים. |
| dataDetection.type.date = Dates and times | תאריכים ושעות |
| dataDetection.type.address = Addresses | כתובות |
| dataDetection.type.link = Links | קישורים |
| dataDetection.type.phone_number = Phone numbers | מספרי טלפון |
| dataDetection.type.transit_information = Transit information | מידע תחבורה |
