# Original RichDocument mounted input: five native cases qualified

The original app host now qualifies all five unchanged SDK UIKit tests. Two failed marked-input cases were rerun after the reviewed controller correction and passed; three earlier window-authority passes are retained through the recorded source-impact qualification. No passing case was replayed.

The correction commits a native marked-text composition through public UITextInput.unmarkText before the existing endEditing(false) and document commit barrier. It acts only through a currently registered original mounted view/window and rechecks authority before each window and after composition callbacks. It introduces no UIApplication-wide fallback, new editor, renderer, or document engine.

| Case | Evidence |
| --- | --- |
| originalDocumentCommitEndsMarkedNativeInputBeforeItsSnapshot | New actual PASS on c806e88d, original assertion unchanged |
| originalEmptyEditorRegistersItsOwnNativeHost | New actual PASS on c806e88d, original assertion unchanged |
| unmountedControllerCannotDismissAnotherOriginalHostEditor | Prior actual PASS retained with impact proof |
| detachedDocumentCannotDismissAnEditorInItsFormerWindow | Prior actual PASS retained with impact proof |
| mountedControllerCannotDismissASeparateMountedWindowEditor | Prior actual PASS retained with impact proof |

The original failed run is preserved. QUALIFICATION.json binds the exact production/test blobs, original native receipts, the successful failed-only retry and the independent source review. The raw files are copied byte-for-byte from the original native owner's evidence. The three-case retry also contained an independently owned PR30 test; that result is not counted as a Share test.

This qualifies the in-app native component boundary. The full extension chat experience, authenticated shared account/history and permissions, real EN/HE extension visuals and physical-device acceptance remain separate open work. The earlier119e33c strict extension compile proof is retained separately; this publication credits no additional compiler or UI run.
