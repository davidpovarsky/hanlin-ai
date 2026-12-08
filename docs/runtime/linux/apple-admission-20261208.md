# Apple admission evidence — 2026-12-08

**Engineering assessment prepared; Apple/product admission remains OPEN.** This records actual source and POC observations and the missing app-specific evidence for MASTER G0. It is not an App Review decision or a claim that an unbuilt integration is approved.

## Official policy reference

The [current Apple App Review Guidelines](https://developer.apple.com/app-store/review/guidelines/) were checked on 2026-12-08. In paraphrase: 2.5.1 restricts API use and supported-system behavior; 2.5.2 addresses app containment and downloaded executable functionality, with a limited educational-code exception; 2.5.4 limits background-service use to intended purposes. The software categories described in 4.7 do not themselves establish permission for every Linux workload. Section 4.7.2 requires prior Apple permission for exposing native platform APIs/technologies to that software; 4.7.3 requires explicit consent when sharing data or privacy permissions. These requirements must be assessed against the specific Hanlin behavior.

## Actual inspected evidence

[source-entitlements.json](apple-admission-20261208/source-entitlements.json) binds each original application entitlement source file to its current reviewed Git revision and SHA-256. Both include extended virtual addressing. Neither inspected source plist declares an allow-JIT or unsigned-executable-memory entitlement. These are source observations; generated build settings, provisioning permissions and a final signed IPA have not been proven by inspecting a plist.

The existing application capabilities include HealthKit, HomeKit, iCloud, application groups and Keychain groups. Their presence supplies no authority to expose those capabilities to guest programs. The original Broker/Registry/consent boundary must retain control at every future bridge.

The [canonical macOS POC](../../../Scripts/Runtime/linux-poc/evidence/20261208/native/native-poc-summary.json) and [actual simulator test](simulator-poc-20261208.md) ran the original native kernel with JIT disabled and unprepared. Controlled temporary host files and guest loopback were tested; the fixtures were not the user's home, Keychain or shared application-group container. The simulator test binary's platform and ad-hoc signature were inspected, but it was not an App Store signed Hanlin application and no physical acceptance follows from it.

## Decision and evidence map

| Proposed behavior | Established now | Required before product/distribution admission |
| --- | --- | --- |
| Native engine APIs and memory behavior | Exact upstream source/assets and host/simulator native operation inspected | Signed target API/symbol/entitlement inventory; supported hardware/OS execution; review of all actually enabled native paths |
| Rootfs and executable package installation | One authenticated, explicitly selected internal Alpine fixture | App-specific explanation of purpose, delivery, code visibility where relevant, install consent, size/storage controls, and applicable policy basis |
| Guest files and app capabilities | Narrow read-only/parent/symlink fixtures passed | Original Broker workspace authorization, permission revocation, cross-agent isolation, scoped app-group/Keychain policy and negative tests |
| MiniApps/Skills/MCP native bridges | No new product bridge exists | Native-API exposure assessment and required Apple permission; explicit scoped user consent; original SDK/registry enforcement |
| Background activity and extensions | Standalone suspend/resume observed; no device result | Exact allowed scheduling model, OS interruption/recovery tests and no undocumented background workaround |
| Submission and user-visible behavior | G0/G1 remain open; no new feature shipped | Complete functionality/review notes, truthful feature disclosure, source/license packet, actual signed-app and physical acceptance for both consumers |

These rows describe the proposed integration's unresolved obligations, not defects established in the existing applications. This work did not change their entitlements, signing configuration, privacy permissions, product defaults or release branches. No App Review result, alternate native-API permission or distribution license was supplied by the execution task. The owner can authorize engineering work; that authorization is not evidence of third-party distribution rights or Apple approval.

The complete licensing decision is tracked separately in [upstream gate](upstream-gate-20261208.md), [actual Go notice inventory](go-license-review-20261208.md) and [admission-status.json](admission-status.json). The existing unrelated application release remains outside this integration gate.
