# Lower19: actual signed packaging03 build and product qualification

The original signed simulator build completed at 2026-12-08 09:55:05 UTC against frozen source `7e906e280cf60ff4ddb4121aca8b480706fa3727`. This evidence set preserves actual generation, source staging (including the first failed stage), build logs, product reviews and independent process closure. **The 15 original methods / 19 expanded runtime cases remain NOT_RUN.** This is not acceptance of the later whole-app direct response-contract changes.

## Observed build and closure

The original Xcode build-for-testing and independent guardian exited 0. Native duration was 21.389720 seconds; controller duration was 22.048136 seconds. Build result SHA256 is `c044844e34aa97e787a2fdea920904ff95911e690c39d8bbd1b061caf2312610`, run UUID `4edda2fc-a0fd-45ba-97df-22f256c58d71`. The original source, retained cache, unsigned producer products and all three generated project files remained unchanged.

Owner closure `39a794dd` records the original process identities. A separate root readback at 10:04:52 verifies all 25 known PIDs and 24 owned groups absent, plus exact generated-project identity. It does not reconstruct unknown historical process groups or claim that a numeric PID can never be reused. The earlier root reader's incorrect POSTFLIGHT.json locator is recorded as a read diagnostic; the actual POSTFLIGHT-RESOURCE.json was then read. No native phase was replayed for that correction.

The original failed source stage `c82141a1` stopped before any files were written because a manifest did not contain mode fields. Its reviewed successor reads the actual existing mode manifest, verifies the path/byte/hash correspondence, and preserves the failure. Source stage02 then copied seven controller files. Original XcodeGen result `6210de0b` and three generated file hashes are included.

## Product, signature and test support observations

Product review `82bf686d` inventories 74 files / 109,599,110 bytes. The app, whole test bundle and own shared framework pass separate strict signature checks. The host's deep verification also passes. The xctestrun-declared libXCTestBundleInject.dylib is present (140,496 bytes) and verifies successfully. All 22 original resource files remain exact.

Four copied Apple frameworks return strict exit 1: Testing.framework, XCTest.framework, XCUIAutomation.framework and _Testing_Foundation.framework. **Those diagnostics are preserved, not marked PASS.** Provenance `55b0a351` links the actual original Xcode builtin-copy commands to all ten support items. Every copied file and each support binary is byte-identical to its installed Xcode source. The four complete source bundles verify strictly; all missing copied-bundle paths are the Headers/Modules explicitly excluded by the original copy arguments. No manual support-library copy or signature replacement was performed. This static provenance does not establish successful runtime loading.

The static loader/link review `71df02c4` records one own-framework load in the host-debug binary and one in the test bundle. Neither link map contains duplicated original target objects or the retained dependency archive. Original and signed framework share Mach-O UUID A6E17AB9-C224-3C9E-ACC8-B44835A3A313. Every strong non-system dependency has an actual product candidate; the absent ResultDataPublisher reference is weak. A runtime, app-written type/dladdr identity record is still required.

The original producer xctestrun remains SHA256 `4f1bdd83f94619515785961dfde9c1bd9fdabbb25d482e8383b1390a42d6aa50`. Runtime app manifest `7fa6600f` covers 65 files / 109,315,015 bytes. No product binary is included in this compact proof set; signed Products remain under the original owner on Mac2.

## Device and runtime boundary

Read-only observation `c2b4b629` at 10:08:16 finds the original owned iOS 27.2 simulator available and Shutdown. Its two existing apps remain present; the new Lower bundle is absent. Existing allocated bytes are measured separately from proposed future device growth. No boot, installation, test, reset, erase or uninstall happened as part of this evidence set.

The existing lifecycle controller is being bound to the actual signed build and original device handoff. Its original 240-second native, 440-second workflow and 52-second cleanup limits remain. Actual per-execution UUID propagation, app/process/device closure, all 19 named-case results, resource postflight and unchanged products must be observed before runtime acceptance.

## Custody and integration

The original authenticated Sentinel byte bridge transferred a 315,209-byte ZIP with SHA256 `5ae6d1d9616315b0f939bd8c457084e06426324ab11c2148d679cecf731592d6`. Its 50 payloads / 2,607,513 bytes and manifest `10b78fb4` were independently compared to the extracted GCP files, including recorded modes. The upstream INTAKE and root's separate Mac readback are retained alongside the exact Native payloads. CONTENTS.json records the publication inventory and provenance.

Git preserves content and executable bits; complete original modes remain recorded in the native manifest. Raw logs retain their original whitespace. Only this evidence directory and its exact literal paths in the existing affected-validation map are changed by this publication. No product/test code, planner engine, dependency lock, test assertion or prior evidence is changed. No release archive, Apple distribution validation, TestFlight or physical-device success is claimed.
