# Original Media audio conversion Host and Tool binding

## Source scope and integration status

This leaf contains five new files: the MediaAudioConversion Host extension, the MediaAudioConversion Tool extension, two focused App test files, and this document. Its isolated base is `607b089364e6283c414792010657661037735430`, with the original verified audio-conversion native leaf already present. The four native Swift files and every pre-existing file remain byte-identical to that base.

Root owns the three existing Tool/Broker/Media helper seams and the localization resource on a separate branch. The early two-file API checkpoint is `dda7cc3f6e188cb6811f1778c6651e7710c334ef`. This leaf does not modify the global capability catalog, generated SDKs, runtime manifests, the old Media Tool, or the native converter. PRO03 retains original global composition ownership. The new operations are not claimed globally runnable until that owner composes the two additive descriptors and the original App gate accepts the combined source.

The original ownership proof is `media/audio-conversion-host/OWNERSHIP-FINAL-01.json` (SHA-256 `403fa8677b9cbde93d29d23f09594014547676e4c79f9a6e3dc86b4a86bb8384`). It records actual refs, physical worktrees, Heartbeat/Asana, peers and both Macs, including retained UNKNOWN paths and the foreign 7dd89 Media ownership. Immediate prewrite proof is `PREWRITE-DELTA-01.json` (`8f33edd6ca43890421adb7228e27ec0600e5be8c3e3416d914896be99998bcd5`).

## Known-operation admission

`HanlinAppleMediaAudioConversionHostRequest.operation(for:)` recognizes only `media.audio_conversion_capabilities` and `media.convert_audio`. The shared `decode(operationID:parametersJSON:inputCount:)`:

1. Rejects an unknown operation and negative or greater-than-one external counts before parsing.
2. Calls the unchanged `HanlinAppleMediaInputBudget.standard.validateWireByteCount` before constructing Data or parsing parameter JSON. A known external input uses the original 1 MiB metadata ceiling; an inline input uses the original aggregate-inline wire policy.
3. Requires an object, rejects any supplied operation that differs from the selected native operation (including explicit null), inserts the selected operation, and calls the same strict native request decoder.
4. Passes `externalInputCount: nil` for zero external resources and `1` for one. The native decoder then enforces exactly one nonempty inline source or one authorized external source, never both, and rejects unknown/null/inapplicable options.

The Tool validates the shape of its optional `inputAttachments` array and calls that same Host decoder before any attachment resolver. All required PCM coordinates and the container remain explicit. Optional output mode, dither, downmix, quality and algorithm keep their existing native defaults when omitted; explicit false remains false.

These are known-operation parameter boundaries. The generic Tool / `apple.invoke` envelope and the Tool's already-parsed HanlinJSONValue serialization precede this boundary. This leaf does not claim they are pre-bounded by the new Host decoder, and adds no manual JSON parser.

## Original execution, file authority and acknowledgment

`executeMediaAudioConversionRequest(_:inputs:context:progress:)` validates media authority and the original typed request, then calls `HanlinAppleMediaService.executeAudioConversion` exactly once.

Only an explicit file conversion obtains an original `MediaHostDestination`, with fixed stem `audio-output` and the selected native `wav`/`caf` suffix. Root exposes the existing `mediaDestination(stem:suffix:context:)` seam while preserving its original FileService and agent-workspace rules. A caller-supplied path, JSON grant, a source identifier, or a presentation DTO cannot create output authority.

The native ResourceOutput staging and exclusive commit remain unchanged. A committed file then uses the existing generic `mediaOutput` publisher, its original scoped file reference and original artifact registration. There is no copied file store, second conversion, alternate encoder, native replay, or synthesized export preset. Empty call-owned destination directories use the unchanged `removeIfEmpty` cleanup.

The flattened Host result retains the complete native result at the root and adds only optional `hostOutputs`. A naming/indexing failure remains separate from the real native commit and has `automaticRetryAllowed: false`. A missing matching Host destination also retains the native receipt with an explicit publication error. Cancellation or authority failure after exclusive file commit must not erase that receipt. Inline and capability results have no file commit; they still check cancellation and authority before delivery.

Root's central Tool wiring must continue checking current original attachment authority from each awaited native progress callback even without a visible progress sink. Revocation cancels the current native task before another bounded native step. Its original lease wrapper preserves a real committed receipt after late revocation and prevents publication of uncommitted inline/read results.

## Presentation and operation outcome

The helper renders native requested, source, input-processing, target-processing, stored and written-processing formats separately. It preserves decimal string frame/byte counts and reports actual converter availability and `fileWriterVerified`. A capability query does not imply file-container support. Native Float64 writer precision-loss rejection remains explicit; the Tool does not downgrade a requested format.

A file action is created only for exactly one matching original Host publication row: the echoed native receipt, bytes, SHA-256, MIME type, request index, no-retry flag, scope shape, and any artifact receipt must match. A matching issued file remains available when separate naming/indexing metadata reports failure, with an honest error card. A missing or mismatched reference produces no preview/share action. The existing renderer and FileService still authorize each action in the current scope; DTO shape checks do not grant permission.

Inline bytes stay in the native result. The card verifies the returned byte count/hash and exposes no fabricated file, data URL, copied artifact, autoplay, raw base64, or raw grant/path. A malformed inline receipt or unexpected Host file row is shown as incomplete. Native warnings remain separate.

Root must select this family presentation/progress using the already-known operation ID. The original HanlinMediaProgress DTO has no operation field. The only conversion stages are `reading_inputs`, `converting_audio`, `audio_ready_to_commit`, and `completed`; the pre-commit label says “Preparing converted audio output” because inline output does not commit a file.

The legacy Media partial-result decoder is not compatible with the new result DTO. The central outcome must use the already-built conversion card's error state for these two operations, retaining the old HanlinMediaResult completion-status path for all other Media operations. This avoids labeling every valid conversion as failed and avoids another large inline decode. The source peer review identified that exact issue in root checkpoint `43336f67ec855c5b8259e7111a1b441d22cf5798`; it is an integration correction, not a native failure or an accepted App execution.

Root's `mediaHostDescriptor(_:nativeReceiptSchema:)` projection must use `#/$defs/HanlinMediaAudioConversionReceipt` for both new descriptors. The actual additive native catalog places this definition in both response schemas. The old default Media frame/export receipt schema remains unchanged.

## Focused App tests and evidence limits

The two new test suites contain **31 methods / 94 planned parameter executions: AUTHORED, NOT RUN**. They have not been type-checked in the real App closure. Portable Swift grammar checks are source syntax evidence only.

| New suite | Methods | Planned executions | Scope |
| --- | ---: | ---: | --- |
| HanlinAppleMediaAudioConversionHostTests | 15 | 48 | Exact operation selection, raw UTF-8 byte boundary before parse, strict source/options parity, operation mismatch, flattened receipt, both schema references, original scoped file/artifact delivery, and file-versus-inline completed-callback cancellation |
| HanlinAppleMediaAudioConversionToolTests | 16 | 46 | Shared admission before resolver, actual captured native DTO presentation, separate requested/processing/stored formats, matching file actions, mismatch/no-retry failures, inline integrity, exact counts and original progress stages |

The installed-Tool resolver tests explicitly require both new IDs in the actual installed Tool schema before asserting resolver non-use. An unknown-operation failure from an uncomposed catalog must not masquerade as successful typed-admission coverage.

The future native Host execution fixtures use only a new UUID source directory, a small generated local WAV and the original session-scoped workspace/access/artifact services. They perform no playback, capture, microphone, audio-session change, model operation, remote request, or shared user-file mutation. The tests preserve original produced files for acceptance inspection and remove only their own generated source plus an empty owned source directory.

Presentation fixtures reuse actual captured native evidence, not fabricated conversion success:

- b59 native CAF DTO: actual six-channel native formats and 127 frames, from `native-b59b5b58-01/evidence/native-artifacts-b59b5b58/native-caf-data.json`.
- e31 native capability DTO SHA-256 `f1d4f3d215811cf4db4a67920d984d7725e13190ea66c147a80b28395d331cc4`.
- e31 native inline DTO SHA-256 `aa2c8a471f143f302d2ce10accfc0a240c508f7145d8b7825ac46902f5d4ba1e`.

Typed publication rows in pure presentation tests are explicitly fixture metadata and are never used to access files. The separate future Host execution case obtains a genuine original issued reference.

The prior native source evidence is reused without replay: initial 70 executions were 67 PASS / 3 FAIL; the bounded b59 correction passed 7 affected executions. Those are source-qualified cohorts, not a fabricated single 74-case run. Native schema validation and both installed Expo/NativeScript compiler checks passed; generic iOS Simulator arm64 build-for-testing passed with zero runtime tests. None is App, global-catalog, physical-device, production-authority, or release acceptance.

The optional closed-product archive attempt stopped before packaging/upload because that Mac Python lacks `os.listxattr`; the failed receipt and retained products remain available. Verified GCP source/log/schema/iOS custody is unaffected. This Host source work did not retry the archive or alter credentials/configuration.

## Localization handoff

Root alone updates the existing localization resource. The exact 42-key proposal is recorded in `LOCALIZATION-PAIRS-01.json`, SHA-256 `18f178b4bbfcb403439a7cc86064f892f5b65cb2891230536da9d6db24f1dce4`. Existing `Yes`, `No`, `Preview`, and `Share` keys are reused.

| Key | English | עברית |
| --- | --- | --- |
| `audioConversion.bitsPerChannel` | Bits per channel | סיביות לכל ערוץ |
| `audioConversion.channelMap` | Channel mapping | מיפוי ערוצים |
| `audioConversion.channels` | Channels | ערוצים |
| `audioConversion.compatibilityTitle` | Audio conversion compatibility | תאימות המרת שמע |
| `audioConversion.completed` | Native audio conversion completed. | המרת השמע בשירות המקורי הושלמה. |
| `audioConversion.container` | File container | מכל הקובץ |
| `audioConversion.converterAvailable` | Native converter available | ממיר מקורי זמין |
| `audioConversion.converterOnly` | This is a native converter check. File-container support has not been verified. | זו בדיקה של הממיר המקורי. התמיכה במכל הקובץ טרם אומתה. |
| `audioConversion.dither` | Dither | דיתור |
| `audioConversion.downmix` | Channel downmix | מיזוג ערוצים |
| `audioConversion.duration` | Duration | משך |
| `audioConversion.encodedFormat` | Native encoded format | תבנית מקודדת מקורית |
| `audioConversion.fileCommitted` | Native file commit completed | שמירת הקובץ בשירות המקורי הושלמה |
| `audioConversion.fileReady` | The converted audio file is available through its original file reference. | קובץ השמע שהומר זמין באמצעות הפניית הקובץ המקורית שלו. |
| `audioConversion.incomplete` | Conversion or publication could not be fully verified. Review the retained result before any retry. | לא ניתן היה לאמת את ההמרה או את פרסום התוצאה במלואם. יש לבדוק את התוצאה שנשמרה לפני ניסיון נוסף. |
| `audioConversion.inlineReturned` | Converted audio bytes were returned in this result. No durable file reference was issued. | נתוני השמע שהומרו הוחזרו בתוצאה זו. לא נוצרה הפניה לקובץ שמור. |
| `audioConversion.inlineUnverified` | The returned inline audio could not be verified. No file action is available. | לא ניתן היה לאמת את נתוני השמע שהוחזרו בתוך התוצאה. פעולות קובץ אינן זמינות. |
| `audioConversion.inputProcessing` | Native input processing format | תבנית עיבוד הקלט המקורית |
| `audioConversion.interleaved` | Interleaved channels | ערוצים משוזרים |
| `audioConversion.missingReceipt` | No complete native conversion receipt was returned. | לא הוחזרה קבלה מלאה מההמרה המקורית. |
| `audioConversion.nativeLayout` | Native channel layout tag | תג פריסת הערוצים המקורי |
| `audioConversion.nativeSettings` | Native converter settings | הגדרות הממיר המקורי |
| `audioConversion.nativeWarnings` | Native warnings | אזהרות מהשירות המקורי |
| `audioConversion.output` | Converted audio output | פלט השמע שהומר |
| `audioConversion.outputBytes` | Output bytes | בתים בפלט |
| `audioConversion.outputFrames` | Verified output frames | מסגרות שמע מאומתות בפלט |
| `audioConversion.progressCompleted` | Audio conversion completed | המרת השמע הושלמה |
| `audioConversion.progressConverting` | Converting audio | ממיר שמע |
| `audioConversion.progressReading` | Reading the supplied audio | קורא את השמע שסופק |
| `audioConversion.progressSaving` | Preparing converted audio output | מכין את פלט השמע שהומר |
| `audioConversion.publicationIncomplete` | The native audio file was committed, but publication or indexing could not be fully verified. Its receipt is retained; do not repeat conversion automatically. | שמירת קובץ השמע המקורי הושלמה, אך לא ניתן היה לאמת את פרסומו או את רישומו במלואם. הקבלה נשמרה; אין לחזור אוטומטית על ההמרה. |
| `audioConversion.reportedCompatibility` | Native conversion compatibility was reported. | התקבל דיווח על תאימות ההמרה המקורית. |
| `audioConversion.representation` | Sample representation | ייצוג דגימות |
| `audioConversion.requestedFormat` | Requested output format | תבנית הפלט המבוקשת |
| `audioConversion.sampleRate` | Sample rate | קצב דגימה |
| `audioConversion.sourceFormat` | Stored source format | תבנית המקור השמורה |
| `audioConversion.sourceFrames` | Source frames | מסגרות שמע במקור |
| `audioConversion.storedFormat` | Stored output format | תבנית הפלט השמורה |
| `audioConversion.targetProcessing` | Native target processing format | תבנית עיבוד היעד המקורית |
| `audioConversion.title` | Audio conversion | המרת שמע |
| `audioConversion.writerVerified` | Native file writer verified | כותב הקובץ המקורי אומת |
| `audioConversion.writtenProcessing` | Written-file processing format | תבנית עיבוד הקובץ שנכתב |

