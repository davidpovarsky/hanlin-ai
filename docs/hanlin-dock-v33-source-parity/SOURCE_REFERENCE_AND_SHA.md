# OrganizerDock V3.3 source provenance

[DOCK-01 source audit](https://app.asana.com/0/0/1220083072465585) uses the owner-supplied `InteriorOrganizerV3_3.zip`. The ZIP and its exact member were read directly from the local archive on 2026-12-01. The source stays in the owner's archive.

| Artifact | Measured size | SHA-256 |
| --- | ---: | --- |
| `InteriorOrganizerV3_3.zip` | 17,917 bytes | `8611c6f7f537296f6ddc365b349f4bf773c2de70728183a94c75ea5731705723` |
| `InteriorOrganizerV3_3.swiftpm/AppModule/ContentView.swift` | 73,974 bytes, 1,810 lines | `9d9ebe09a5f2ec6c590b7ad52cc15db6c967951acca6be42e9044623c642a716` |

Repeat the check against the original ZIP with Python 3.

```python
from hashlib import sha256
from pathlib import Path
from zipfile import ZipFile

archive = Path("InteriorOrganizerV3_3.zip")
data = archive.read_bytes()
assert len(data) == 17917
assert sha256(data).hexdigest() == "8611c6f7f537296f6ddc365b349f4bf773c2de70728183a94c75ea5731705723"
with ZipFile(archive) as reference:
    source = reference.read("InteriorOrganizerV3_3.swiftpm/AppModule/ContentView.swift")
assert len(source) == 73974 and len(source.decode("utf-8").splitlines()) == 1810
assert sha256(source).hexdigest() == "9d9ebe09a5f2ec6c590b7ad52cc15db6c967951acca6be42e9044623c642a716"
```

| Original source | Lines | Behavior |
| --- | ---: | --- |
| `Destination`, `ContentView`, `composerKey`, `activeDraft`, `composerVisible` | 270–273, 295–320 | The stack uses `path` with a UUID-backed chat route. Drafts bind per thread or `new`. Only the library route hides the composer. |
| `body`, `rootLayout`, `navigationRoot`, `destinationView`, `anchoredComposer` | 322–405 | Path changes collapse the drawer. The bottom-aligned root combines opacity and slide for the measured composer. The library destination applies the native `all-conversations` zoom at line 376. |
| `recentHeader`, `recentRows`, `RecentConversationRow` | 479–513, 543–578 | `View All` appends the library route and marks the matched source at line 491. The first three demo conversations have 54 pt rows and 0.6 pt dividers. A one-line title fades at stops 0, 0.58, 0.78 and 1. |
| `OrganizerDock`, height formulas and context reset | 586–637 | Auto height is `min(226, max(126, measuredInputHeight + 99))`. The maximum is `max(autoComposerHeight, min(515, availableHeight * 0.76))`. The manual value clamps between them. The expanded panel is `min(max(composerHeight + 36, availableHeight - 10), composerHeight + 321)`, collapsed is `composerHeight + 35`. New context resets height/focus, empty draft resets manual height and focus collapses the drawer. |
| `dockLayout`, `drawer`, `expandedContents` | 639–748 | Bottom-aligned, height-bounded layers. Configuration animates expansion (spring 0.48/0.87) and composer height (0.38/0.88). The drawer handle is 36 × 4 pt in a 32 pt tap region. A simultaneous drag on the drawer uses minimum distance 20 pt and ±34 pt thresholds. Expanded content enters with fade and a 17 pt offset. |
| `composer`, `composerToolbar`, `modelPickerButton`, `resizeGesture` | 750–921 | The demo uses a geometry-measured vertical `TextField` (line limits 1–5 or 1–18 when manually resized). The 32 × 4 pt handle has an 82 × 21 pt target, minimum drag distance 7 pt and ±72 pt accessibility adjustment. The model capsule is a popover zoom source (lines 844–849, 875). |
| `ModelPickerPopover`, `openAllModels`, `shrinkAfterCatalogDisappears`, `compactPicker`, `fullCatalog` | 967–1137 | Compact frame is 318 × 344 pt. Expanded frame is 344 or 445 × 585 pt according to width class. A 0.24 s ease-in-out resize completes before the route push. The catalog links a second zoom pair at lines 991 and 1087. Shrink waits for catalog disappearance and an empty navigation path. |
| `ConversationLibrary`, `results`, `body` | 1382–1468 | Destination searches demo titles and message text, then calls the route callback with a UUID. The root owns the library zoom. |

[Component matrix](SOURCE_TO_HANLIN_COMPONENT_MATRIX.md) · [Historical simulator and physical-device results](EXECUTED_TEST_AND_DEVICE_GATE.md)
