# Original native presentation reload button

The original compiler and executor already support declared Expo reload actions. The presentation view admitted only expoCallback for ordinary Buttons, leaving a valid reload command unreachable.

This source cut adds 24 bytes to that existing ordinary Button predicate. Toggle remains callback-only; undeclared targets remain disabled. Command/nonce/role/label construction and the intentional rich-presentation share-only guard are preserved.

## Exact composition

- Author baseline: 87a53f1d74dc774ef6893898abfa64e360f235c8.
- Integration parent: 9360325d31e9c815359d8adc097538835acc4246 (PR55).
- View: 3406983a80355d60211b79cf6085ef3449e9e333.
- Original-suite test: 5381bfbe3d5cb328c523b813b5f6da582b497c6c.
- Intervening executor/channel/direct-adapter changes do not touch these paths.
- Root independently hashed the full candidate bodies and reversed both changes to the exact originals. The author and independent peer packets preserve supporting APIs/resources/project membership.

## Regression and limits

One new method in HanlinNativePresentationTests uses the original compiler, published artifact, native view action builder, ActionIntent encoding and executor. It checks reload without callback effects, revision/nonce replay, stale callbacks, retained output through confirmation, and completed/cancelled fences. All five prior methods and existing helpers remain unchanged; six methods are now authored.

All six native methods, mounted system Snippet interaction and following-Shortcut delivery are NOT_RUN for this cut. Evaluating view.body tests synchronous adapter command construction; it is not a mounted SwiftUI interaction or ActionIntent.perform against the default App Group store.

The existing AI_HLY scheme/app-hosted test target is the intended route. No competing renderer, runtime, store, control harness or hidden foreground fallback is added. The owner-controlled Presentation branch is not moved.
