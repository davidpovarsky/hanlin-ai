# iOS and iPadOS 27 application UI acceptance

This source inventory selects fifteen actual original-app UI methods across four
iPhone/iPad and English/Hebrew cohorts. It preserves all three original
HanlinSimulatorAcceptanceUITests selectors. The matrix contains 28 independent
executions: iPhone-en 7, iPhone-he 6, iPad-en 8 and iPad-he 7. These are planned
obligations, not executed results.

## Original application and data boundary

Run the actual HanlinSimulatorAcceptance Release application and AI_HLYUITests
on freshly created, exclusively owned disposable iOS 27 simulators with no user
data or synced accounts. The original simulator acceptance provider reseeds
ordinary local fixture storage on each launch. Phase2 UUID store isolation is
available only under DEBUG/HANLIN_TESTING, so it is not a production Release
isolation claim. Same-launch route/draft assertions do not prove cold persistence
or a live production backend.

The runner supplies HANLIN_SIM_ACCEPTANCE_LOCALE to the test bundle. Select only
the matching fixed-language method in each cohort; a skip never satisfies an
obligation. Observed SwiftUI, UIWindow and original native-editor traits establish
Dynamic Type, not the requested launch argument. The simulator-only opt-in probe
does not change traits, font, layout, editor state or focus and exports no draft
text.

## Source-backed coverage to execute

| Behavior | Actual original scenarios |
| --- | --- |
| Navigation | Existing English/Hebrew full-screen Settings/Library routes and repaired same-seeded-chat Settings roundtrip with complete draft equality |
| Keyboard and Dynamic Type | Locale-specific baseline/large actual category, font and line-height readback, real software keyboard, editor/launcher occlusion and complete long mixed-direction draft |
| Forms | Existing SkillEditor rules: empty/invalid values block Save; correct the same form, save, reopen original catalog item and compare all values in actual EN/HE |
| Gestures and transitions | Original native long-press Copy/Select and presentation/dismissal endpoints; actual per-cohort recording requires visual frame review |
| Error recovery | Original HTTP400 fail-once UI07, actual localized retry, removed stale error and unique assistant/user rows; the inherited selector name does not establish a separate Stop action |
| Rotation | Original English roundtrip retained plus measured portrait/landscape/portrait in both observed-category methods |
| Window behavior | Both-family actual full-screen bounds and original iPadOS Windowed Apps physical corner drags, actual width below/above 700, side geometry and wide-sidebar restoration |
| Hebrew direction | Original Hebrew panel/launcher assertions and actual right-edge compact iPad history; locale labels alone are insufficient |

Coverage.json binds exact method identities, supported families/locales, complete
owner test sources and original fixture/witness files. No required contract tag,
original assertion, original timeout or original cohort was removed. Existing
compact-only drag tests are not relabelled as wide-iPad behavior. The DynamicType
journey is not a general long-conversation/performance test.

## Execution and evidence

PRO-03's single Mac executor owns native execution. Use the managed production
profile documented in Scripts/CI/SimulatorAcceptance/README.md; regression
products compiled with HANLIN_TESTING are a separate qualification. Canonical
manifest/project membership must include the probe exactly once in AI_Hanlin,
while the synchronized UI target includes the actual test/helper files.

The original strict gate freezes the exact source/build identity, contract,
coverage and whole selected test/fixture source before execution. Require all 28
actual case results with raw xcresults, case-associated screenshots, device/OS,
toolchain, locale, build identity and unchanged prepared native/runtime inputs.
Retain failures, skips and unavailable evidence literally. Record actual H264
video for each cohort and review initial/intermediate/final frames before claiming
transition quality; CAPTURED_REQUIRES_VISUAL_REVIEW is not a visual pass.

The original unit/performance regressions, native tools/runtime, live models,
other applications/SDK consumers and physical-device obligations remain separate.
This source inventory, a successful build, or a component result does not close
those gates. Final archive/upload acceptance must bind the actual signed IPA,
same candidate/build, original complete UI seal and verified App Store Connect
build identity. Existing-build reuse requires the authentic original successful
workflow artifact and complete equivalence, not a newly labelled receipt.
