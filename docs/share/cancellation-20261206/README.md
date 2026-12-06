# Share provider cancellation: native evidence

The original shared item loader now exposes an async cancellation-safe wrapper around its existing callback implementation. The lock protects exactly-once continuation ownership; cancellation resumes the waiting task even when NSItemProvider never calls completion, and cancels a Progress installed before or after cancellation. The same file-copy and atomic Inbox commit implementation remains in use.

The Share view controller calls this loader, prevents repeated imports and repeated completion/cancellation requests, and cancels outstanding work when the actual extension is dismissed. Presenting a preview does not itself cancel the import.

## Frozen source and actual acceptance

Runtime source: 1b5b7f000e7f6f738b635f654c9c37482acf0f58, based on e414788966becca0d0f5565b7ac23aac7a473cf0. The first source commit is 7e3169d21b3719d6295978e54f52117dfb9a1d1c; the successor only gives the NSLock closure an explicit optional Result return type after the real compiler rejected its inferred nonoptional type.

Mac1 ran the original HanlinScriptStoreTests membership filtered to the nine newly added HanlinShareItemLoaderCancellationTests methods. All nine executed once and passed on 2026-12-06 at 07:22:32 UTC. The actual Swift Testing output, admission, immutable source hashes, target definitions, and terminal process observation are preserved here. No runtime test executed in the failed compile attempt, which is also retained.

The closure consists of the exact original PlatformContracts, MiniAppCore, ScriptContracts, and ScriptStore targets, including original resources and iOS extension flags. The focused package changes target selection only. It uses the real NSItemProvider, Progress, original shared loader, and original atomic Inbox store. All original test source files remain present; the filter selects only the new suite.

The native command used the original mac-storage plan, its workspace lock, and private storage-active pins for the owned workspace and caches. The original manager supports xcodebuild commands and prepends xcodebuild, so it was not modified to run SwiftPM. The direct Swift command, disk admission, source identities, toolchain, process group, and release of pins are recorded in native-admission.json, native-result.json, and native-runner.py.

## Coverage

1. Cancellation before continuation registration prevents provider startup.
2. Cancellation resumes a pending import without any provider completion.
3. Progress installed after cancellation is cancelled immediately.
4. Synchronous completion before Progress registration keeps the original item.
5. Duplicate callbacks can only resume the first result.
6. A late callback cannot revive a cancelled import or affect a separate import.
7. Cancellation and completion racing produce one terminal outcome.
8. A real provider that returns Progress and never completes still cancels promptly, cancels its Progress, and produces no committed batch.
9. A real provider uses the original loader and successfully commits the original atomic Inbox batch.

## Limits

This is native macOS runtime acceptance of the shared cancellation and storage path. It does not establish iOS Share extension presentation, dismissal, host integration, or device UI acceptance. The focused iOS compiler attempt is preserved under ios-compiler-attempt01. It reused five exact frozen e414 modules, but the original six-file ScriptStore emission reached its 150-second deadline without diagnostics or an emitted module. The runner terminated its owned process group; a later full-argv ownership scan found no compiler using this source or cache. The single Share controller stage did not run. This is an incomplete compiler proof, not an iOS PASS. A new compiler attempt must wait for the coordinated native window. No full application build or existing unrelated runtime test was rerun.
