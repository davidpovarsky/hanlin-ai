# Original Studio W4 demo interaction selectors

Five additive XCTest selectors use the shipping Studio gallery, native source editor, original compiler/inspection/explicit installer, and the real installed runtimes. They do not stage a test archive or synthesize callbacks. Each copied source project receives a fresh UUID-based hanlinAppID and display name in every original locale. All other manifest fields are preserved and checked.

| Original example | Meaningful actions and persisted result |
| --- | --- |
| expo-form-quiz | Reject incomplete submission; enter a Unicode learner name; derive3/3 then2/3 after a changed answer; invalidate the old result; save and reopen in Hebrew. |
| expo-reading-study | Navigate without marking as read; mark/unmark; set and return to a bookmark; increase text size; enforce final-paragraph bound; save/reopen exact position, mark, bookmark and text size. |
| expo-study-dashboard | Enter30/15/60 on actual selected days; check105total and2goal days plus all7readouts; change native chart style/language; save/reopen the original values, goal and selected day/style. |
| expo-lights-game | Solve the real diagonal board0/4/8; block moves after victory; Undo/re-solve; cancel then confirm a new puzzle; save a partial Edges board, compare all9labels after relaunch and finish it with3/5/7. |
| nativescript-image-drawing | Retain original image/rotate selectors and actual0/45/90/180 transforms; scale/offset/Undo; compare before/after; cancel reset; save/reopen exact Hebrew transform with transient Undo cleared. |

Every case cancels reset without deleting other data, observes a real save acknowledgement and terminates/relaunches the original MiniApps process before asserting loaded state. New screenshot/accessibility attachments supplement existing failure diagnostics.

## Scope

Source only. No native/App/UI test has been executed for this leaf. The original SDK must first contain and admit these source examples. Missing gallery projects fail the selectors rather than silently skip or produce a substitute fixture.

The five existing UI helper bodies were lifted from the original visual-property test into private methods unchanged; its assertions and all other existing tests are preserved. SOURCE-VERIFICATION.json binds the source and the20original example inputs and records the exact body-preservation checks.

Full native screenshot/layout acceptance, PNG byte/alpha/pixel verification, actual scoped storage failures and malformed data, cross-host/package isolation, concurrent windows, upgrade, performance and physical device remain separate gates. A chart frame and readouts are not a pixel oracle. A status label is not proof of PNG contents. No producer, native dependency tree, renderer, catalogue or store was added.
