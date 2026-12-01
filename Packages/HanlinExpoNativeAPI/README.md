# HanlinExpoNativeAPI

## Architectural Role and Isolation

`HanlinExpoNativeAPI` bridges the published `@nativescript/react-native@9.1.2` JSI TurboModule and Fabric components into Hanlin's React Native / Hermes Expo MiniApp runtime.

### Strict Isolation from NativeScript Standalone V8 (`HanlinNativeScriptRuntime`)
1. **Engine Separation:**
   - `HanlinNativeScriptRuntime` runs the standalone NativeScript iOS runtime powered by the V8 JavaScript engine (`NativeScript/ios-spm@9.1.0`).
   - `HanlinExpoNativeAPI` compiles against the React Native Hermes JSI runtime (`hermesvm.xcframework`) and React Native New Architecture (`React.xcframework`, `0.88.0`).
   - The two runtimes never share JS objects, memory heaps, or runloops.

2. **Native Authorization Gate:**
   - Direct JSI access is guarded at the native boundary by `HanlinExpoNativeAPIGate`.
   - Authorization requires a live session and explicit runtime/view ownership. The legacy `isNativeAPIGranted` field is compatibility metadata, not an internal approval requirement, under the [existing autonomous runtime policy](https://github.com/davidpovarsky/hanlin-ai/commit/e96def9e4cb9f783e1c406c2deae73d10bec7e77).
   - JSI installation, worklet installation and UIKit host lifecycle calls reject missing or revoked owners. UIKit calls use their supplied session; deferred work checks its executing runtime again. The legacy entrypoints reject ambiguous multi-session ownership, as established by the [session-isolation implementation](https://github.com/davidpovarsky/hanlin-ai/commit/f7d2f22eef969d6a52904a0c4bc91aee25709672).

3. **Threading and Worklets:**
   - UI views (`NativeScriptUIView`) and Objective-C calls execute on the dedicated Worklets UI runtime / main thread via `react-native-worklets@0.13.1`.
   - The React render JS thread never directly touches UIKit controls without scheduling.
