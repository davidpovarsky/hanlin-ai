# Original package CI acceptance

The original existing widget-package CI route passed on exact product commit 821434c41257ed6b394d0e4319fb9e85c0826167.

- Run: https://github.com/davidpovarsky/hanlin-ai/actions/runs/48707173843
- Actual GitHub-hosted job: 149721176936.
- Original Node compiler/fixture tests: 9 passed, 0 failed.
- New pre-cancel executor method: both queued=false and queued=true passed.
- All 12 existing action-channel methods passed.
- Native total selected: 13 methods / 14 concrete invocations.
- Xcode 27.2 (27B52), Swift 6.4.2; Swift build 357.14 seconds.
- Swift reported queue suite 0.021 seconds and channel suite 1.258 seconds.

The first CI attempt 48705475602 failed at Swift compilation before selected assertions. The subsequent four-byte type-declaration correction restored the original HanlinObject contract while preserving the newer delivery-ID behavior. Both attempts and the exact successful log are retained; the compilation failure is not called a regression-test baseline failure.

This evidence commit changes only files under this directory. Product acceptance binds to 821434, not later product changes. Compiler warnings remain in the full log.

The full queue suite, app-hosted direct-adapter/reload tests, iOS/Share/Snippet execution, SDK money/name checks, physical devices and distribution remain outside this result. The downloadable artifact metadata is recorded; its archive was not downloaded for this receipt.
