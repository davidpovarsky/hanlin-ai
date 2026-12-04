# Speech synthesis through the original Host

This leaf connects the original `HanlinAppleSpeechSynthesisService` to the existing Host file service and native tool presentation. The native family stays `speechSynthesis`; the built-in tool is `apple_speech_synthesis`. It does not change the existing TextToSpeech playback controller, audio session, microphone, voice installation or personal-voice permission flow.

## Scope and integration seams

The six new files are the native Host request admission helper, the System broker family extension, the AppleNativeTool family extension, native admission tests, hosted integration tests and this document. Central catalog registration, tool Kind/dispatch/schema, capability policy and localization remain owned by the integration agent.

| Original integration point | New family seam |
| --- | --- |
| Ordered resource admission | `HanlinAppleSpeechSynthesisHostRequest.decode(operationID:parametersJSON:inputCount:)` |
| System execution | `executeSpeechSynthesisRequest(_:context:progress:)` |
| Built-in description and settings | `speechSynthesisToolDescription`, `speechSynthesisComposer` |
| Validate before attachment resolution | `validateSpeechSynthesisInputs(operationID:parameters:inputCount:)` |
| Apply explicit user controls | `applySpeechSynthesisComposer(configuration:operationID:parameters:)` |
| Native result cards and retained audio | `speechSynthesisResultBlocks(json:)` |
| Preserve a real file effect | `hasCommittedSpeechSynthesisFile(_:)` |
| Mark publication/indexing failure | `speechSynthesisResultIsIncomplete(_:)` |
| Original progress sink | `deliverSpeechSynthesisProgress(_:sink:)` |

All operations require the original `speechSynthesis` capability and central Apple-operation authorization. File publication and tool artifact retention also use the original `files` capability. Zero resource inputs are accepted. Unknown operations, unmatched family/operation values, JSON paths or grants, null parameters and unsupported native fields fail before resource resolution or directory preparation.

## Output ownership and native acknowledgments

Native defaults remain unchanged: inline output, CAF container, Apple default rate and neutral pitch/volume. A caller may explicitly select file mode. In that mode the original FileService resolves `AppleOutputs/<new UUID>/speech.<native container>` within the actual Host storage scope. Agent output requires the original workspace identity. The native service receives only that typed destination and continues to own staging, AVSpeechSynthesizer, AVAudioFile, exclusive commit and cancellation.

After an actual native file commit, the Host opens the original FileService read snapshot and verifies the native exact byte count and SHA-256. It issues an existing NativeUIFileReference only after that succeeds. An original agent workspace access handle registers the same file in the existing artifact index; there is no extra synthesis, file copy or alternate store. MiniApp references retain their actual app/package scope.

The response preserves the original native root fields and adds `hostOutputs` only for file commits. Each item contains the typed native receipt, an optional verified file reference, an optional original artifact receipt, an explicit publication/indexing error when applicable and `automaticRetryAllowed: false`. Cancellation or revocation after native commit cannot erase the actual acknowledgment. When snapshot admission fails, no file reference is invented. When indexing fails after snapshot verification, the real file reference remains with its failure. Metadata-only recovery may register that retained file later under actual original authority.

The additive encoder delegates native fields to the original native DTO, and the original HanlinAppleJSONValueTransport encodes/decodes the combined object. It does not convert artifact UInt64 versions through binary64, and it preserves the represented fractional Date values through the existing formatter/parser.

Cleanup attempts only `rmdir` on the originally created, unchanged UUID directory after rejecting a symlink or changed device/inode. The kernel checks emptiness; no native committed file or recursive directory tree is deleted. The original native output helper continues to own all staging cleanup and destination protection.

## Cards and Composer

Cards show actual native voice names/languages, native quality, frame count, duration, sample rate and channels. An empty native voice list remains empty. Only the existing retained-file card primitive supplies preview/share behavior; no new audio renderer or autoplay is introduced. Inline bytes are verified against the native count/hash and retained through the existing `retainArtifact` helper. File mode reuses its existing verified reference without copying or replaying native work.

Visible text does not expose base64, raw response JSON, virtual/physical paths or serialized grants. Publication failure has localized readable text; its complete machine receipt remains in the original tool result. A synthesis response without an output receipt, or a mismatched native/file fingerprint, fails presentation and relies on the existing central tool path to preserve the already received native response. An empty native voice list remains a valid finding.

Container and output choices default to `model` / “From your message”, so untouched controls preserve request/native defaults. Numeric controls have no invented defaults, and explicit zero rate/volume remain zero. An explicit language choice replaces a conflicting message-supplied voice identifier. Read-only operations do not inherit synthesis-only settings. There are no optional Boolean toggles.

## Validation boundaries

The native service has actual macOS receipts at source `2894ff2786e50262ca54c9903410d967ab3aa744`: 15 methods / 33 executions passed, including real non-silent CAF/WAV, inline bytes, concurrent synthesis, native voice identity and cancellation/limit boundaries. Its production service/owner/writer bytes match `a51f3090`; two test-only successors replaced an async-unavailable thread probe and mutable concurrent captures. Both earlier compile failures remain preserved. This does not by itself qualify the new Host files or the later shared ResourceOutput revision in this leaf's base.

The new native Host admission suite contains five methods / 25 executions: three valid operation cases, one defaults/zero case, 16 rejected contracts, four forbidden resource counts and one Unicode/JSON-size boundary case. It calls the production decoder directly and creates no native engine or file.

The hosted suite contains eleven methods covering original Composer defaults, explicit controls, zero attachment reads, empty findings, rejection of a synthesis response without a native output receipt, passive capabilities, actual native scoped audio and artifact registration, inline retention, late cancellation, missing artifact authority, and exact typed envelope encoding. These are original App tests, with genuine native synthesis used for Host effects. The explicit envelope DTO and missing-output response are codec/presentation unit fixtures, not native runtime evidence. Original temporary Session workspaces/receipts are retained for gate inspection; the tests do not perform broad recursive cleanup.

Hosted tests require the root-owned `.speechSynthesis` Kind and dispatch registration. The leaf alone does not claim a full App build, hosted test pass, simulator runtime pass, device acceptance or release. Each actual gate must retain its exact source, full canonical module closure, selectors, exit code and log. Native source, iOS compilation and user-facing Host/UI acceptance remain separate.

## Localization additions for the original table owner

Existing shared keys such as Duration, Language, Voice, File size and From your message should be reused if already present. The following pairs describe this family; the root owns their resource-table insertion.

| Key | English value | Hebrew value |
| --- | --- | --- |
| Speech synthesis | Speech synthesis | יצירת דיבור |
| Speech settings | Speech settings | הגדרות דיבור |
| Voice language | Voice language | שפת הקול |
| Speech rate | Speech rate | קצב דיבור |
| Voice pitch | Voice pitch | גובה הקול |
| Speech volume | Speech volume | עוצמת הדיבור |
| Audio format | Audio format | פורמט אודיו |
| Audio formats | Audio formats | פורמטי אודיו |
| Audio output | Audio output | פלט אודיו |
| Include audio in the result | Include audio in the result | הכללת האודיו בתוצאה |
| Save an audio file | Save an audio file | שמירת קובץ אודיו |
| Default speech rate | Default speech rate | קצב הדיבור המוגדר כברירת מחדל |
| Maximum text length | Maximum text length | אורך הטקסט המרבי |
| Maximum audio duration | Maximum audio duration | משך האודיו המרבי |
| Installed voices | Installed voices | קולות מותקנים |
| No installed standard voices match this language. | No installed standard voices match this language. | לא נמצאו קולות רגילים מותקנים התואמים לשפה זו. |
| Standard voice | Standard voice | קול רגיל |
| Enhanced voice | Enhanced voice | קול משופר |
| Premium voice | Premium voice | קול באיכות גבוהה |
| Other native voice quality | Other native voice quality | איכות קול מקורית אחרת |
| Sample rate | Sample rate | תדר דגימה |
| Channels | Channels | ערוצים |
| Audio frames | Audio frames | מסגרות אודיו |
| Generated speech | Generated speech | דיבור שנוצר |
| The generated audio is ready to preview or share. | The generated audio is ready to preview or share. | האודיו שנוצר מוכן לתצוגה מקדימה או לשיתוף. |
| The audio was generated, but file publication or indexing did not finish. Its native receipt is retained; do not repeat synthesis automatically. | The audio was generated, but file publication or indexing did not finish. Its native receipt is retained; do not repeat synthesis automatically. | האודיו נוצר, אך פרסום הקובץ או רישומו לא הושלמו. אישור הפעולה המקורית נשמר; אין לחזור אוטומטית על יצירת הדיבור. |
| Preparing the installed voice | Preparing the installed voice | הכנת הקול המותקן |
| Generating speech audio | Generating speech audio | יצירת אודיו של דיבור |
| Saving generated speech | Saving generated speech | שמירת הדיבור שנוצר |
| Native speech synthesis completed | Native speech synthesis completed | יצירת הדיבור המקורית הושלמה |
| speechSynthesis.operation.capabilities | Supported speech options | אפשרויות דיבור נתמכות |
| speechSynthesis.operation.voices | Installed voices | קולות מותקנים |
| speechSynthesis.operation.synthesize | Generate audio | יצירת אודיו |
