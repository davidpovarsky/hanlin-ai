# Changes

Every fix, addition or adjustment, newest first: what it was, what changed, why, and what must not be broken.
Search this file for an area before changing it.

## 2026-12-27, a photo lost after confirming the picker
- A dismissed picker's coordinator could disappear between the provider callback and the main actor's append. Keep the original draft binding alive through delivery, even when the chat changes surface.
- Unsupported, missing or unreadable photo data now uses the composer's localized alert after dismissal. Keep successful picks, leave cancellation quiet and never route a late result to another mount.
- Screenless regression in `photoDeliveryOutlivesPickerDismissal`.

## 2026-12-27, the lowest window holds a whole one-line quotation
- The one-line quotation of a low window was still cut once a draft was typed, seen on iPhone: the window was 240 points high and left 12 for a line that needs about 34. It is 268 now (`HanlinChatPresentationConfiguration.lowHeight`).
- Do not lower it without measuring that line again. With a photo waiting too, the line comes first and the photo is reached by scrolling.
- Test in `lowWindowHoldsAOneLineQuotation`.

## 2026-12-27, a way from a hosted chat to the providers screen
- Once an account was connected, a hosted chat had no way to the providers screen, though the text for a refused key sends the reader there. The options menu now has "Model Vendors", opening the same sheet as the "Connect" row.
- Keep it for hosted chats only: the application has the screen in its settings.
- No test without a screen: checked on screen only.

## 2026-12-27, links in a dark hosted chat
- Links in answers were blue on any host's dark colours. They use the host's accent there.
- Light mode keeps the renderer's colour on purpose: a host's accent can be too pale for text on a light page.

## 2026-12-27, the picker's header names a custom provider
- The badge beside "Select Model" showed the generated identifier of a provider the person added. It uses `groupTitle` now, as the full list does.
- Keep both on `groupTitle`, whose test is in `HanlinCoreAIModelSelectionPresentationTests`.

## 2026-12-27, the first question could freeze the app
- On a new installation the diagnostics settings were upgraded under a lock. Writing them calls SwiftUI, which waited for the main thread, while the main thread waited for the same lock to draw the chat. Seen on iPad: the composer vanished and nothing was sent.
- The lock is gone. Never write UserDefaults while holding a lock that drawing code also takes.
- Test in `anotherThreadCanReadTheSettingsWhileTheirUpgradeIsAnnounced`.

## 2026-12-27, a waiting quotation in a low window
- At the smallest window height the quotation card was cut through its text. When there is no room for the card it is now one line: the place, the passage and the remove button.
- Keep the choice tied to `accessoryLimit`, which does not depend on the card's height. Tied to the measured height it would switch back and forth.
- Test in `accessoryLimitIsStable`.

## 2026-12-27, refusals of OpenAI-compatible providers
- They arrive as `HanlinChatError`, which the readable refusals did not know, so the reader saw English and raw JSON, possibly with part of the key.
- They now use the same texts by status. For other statuses only the provider's own sentence is shown, and a cut connection has a text of its own.
- Test in `aSendErrorNeverShowsATypeName`.

## 2026-12-27, closing a hosted chat before its draft saves
- A new session could open before the previous screen saved its last edits. Draining now saves the claimed text, including an intentional clear, to the original row before releasing the chat.
- Keep the last composer ID in memory on that row so an older screen cannot overwrite the next draft after both sessions close. A late appearance cannot take over a new session.
- Tests in `drainingBeforeDisappearanceSavesTheClaimedDraft` and `retiringTheNextSessionDoesNotRestoreTheOldWriter`.

## 2026-12-27, a picture sent to a model that cannot read it
- The question failed with an untranslated Chinese database error, because a hosted chat has no separate vision model. It now says that this model cannot read pictures and what to do.
- Keep the description by a vision model when one is set. The question and the picture stay in the chat for a retry.
- Test: `pictureWithoutAVisionModelIsRefusedInPlainWords`.

## 2026-12-27, Hebrew in hosted chat
- Some menus, setup screens and failures displayed untranslated labels. Added Hebrew in Localizable and ComposerNativeTools, used SDK lookups for existing literals and matched send-time capability errors to the editor.
- Keep the other locales, formatting arguments and model-facing canvas options unchanged. Files without localization helpers keep their literals.
- Test in `test_hosted_chat_hebrew_and_format_arguments`.

## 2026-12-27, streamed comparisons and split reasoning tags
- A broad prefix check discarded comparisons and unknown tags. Split think markers could swallow the answer. The parser now holds only possible marker fragments and flushes them at completion or EOF, including replay.
- Keep leading-only whitespace trimming, local prefix and stop handling, and separate reasoning from the answer.
- Tests cover every split, single characters, unknown tags, Hebrew, code and unfinished markers in HanlinChatCore and ProductionProviderConformance.

## 2026-12-27, draft handoff during dismissal
- Two screens of one mount could save out of order. The incoming composer takes the live text and capabilities and flushes changed text to the row on appearance.
- Only its draft may save on dismissal, save after the debounce or send. Keep host draft placement and second-screen sending independent of the running turn.
- Test in `movingBeforeTheDelayedSaveTransfersDraftOwnership`.

## 2026-12-27, unsent photos and files
- The screen used to own the picks and lost them on a move. The hosted mount now retains the original images and URLs in memory.
- Keep picker changes and send clears visible on both surfaces. Never carry files into another mount or copy them to disk.
- Test in `unsentMediaBelongsToTheOpenMount`.

## 2026-12-27, retry during a hosted answer
- Retry could delete a running answer before the replacement was refused. It now validates a copy and removes the suffix only under the new lease. Single and multi-delete and clear respect the busy state.
- Keep one writer across surfaces. Stop delegates to the opted-in writer. A refused turn must leave visible and stored rows intact.
- Test in `retryFromAnotherScreenPreservesTheRunningAnswer`.

## 2026-12-27: streamed word spacing and Hebrew chat controls
- **Was:** the first-piece trim had no regression test. Two chat menus and the plus button's VoiceOver label were in English in Hebrew.
- **Changed:** extracted the existing trim into `APIManager.trimStreamStart` to test it without a network request.
  Added Hebrew for chat management, model settings and opening the actions menu.
- **Keep:** trim leading whitespace only. The space before the next word must survive. Keep other languages unchanged.
- **Test:** `firstStreamedPieceKeepsTheSpaceBeforeTheNextWord`.

## 2026-12-27: the first two words of an answer keep their space
- **Was:** the first streamed piece was trimmed at both ends. A provider that sends "word " lost the space, and the first two
  words were joined (seen in Hebrew with a test provider).
- **Changed:** `APIManager` trims only the start of the first piece.
- **Test:** none; the code sits inside the network stream.

## 2026-12-27: the side column no longer opens empty
- **Was:** on iPad, the first move of a new chat from the window to the side column showed no messages, dropped the unsent
  draft from view, and the next question was sent without the earlier ones. SwiftUI builds a hidden inspector with its host
  and reports its appearance then, not when it opens. The chat in it had read an empty conversation.
- **Changed:** `hanlinChatPresentation` builds the chat of a surface only from its opening to the end of its dismissal.
- **Keep:** the content must stay until the dismissal has finished, or the surface slides away empty.
- **Test:** `theSideColumnBuildsItsChatOnlyWhenItOpens` (iPad), `testASurfaceHoldsTheChatOnlyFromOpeningToTheEndOfItsDismissal`.

## 2026-12-26: hosted chat, readable refusals and names
- **Changed:** a provider's refusal and the app's own errors are said in the reader's language; the "all models" list shows a
  provider's name, not its raw identifier; the composer stays whole in a low window.
- **Keep:** a provider's text may repeat part of a key, so it is never shown as it came.

## 2026-12-26: hosted chats can send with the media tools on
- **Was:** a tool default of 0.1 was written as 0.10000000000000001, and every message was refused.
- **Changed:** tool schemas keep the number the tool declared (`HanlinToolSchemaData`).
- **Test:** the default value tests in `AgentSkillsExposureTests`.

## 2026-12-26: a second screen of an open chat can send
- **Was:** SwiftUI builds a chat's screen twice, and the second was refused, so every question failed.
- **Keep:** a chat whose request is being prepared is not handed over.
- **Test:** `aSecondScreenOfTheSameChatCanSend`.

## 2026-12-26: the composer measures its height again when its width changes
- **Was:** a long draft was cut after the window changed or the chat reopened.
