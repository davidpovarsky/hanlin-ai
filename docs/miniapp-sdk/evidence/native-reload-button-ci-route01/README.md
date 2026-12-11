# Bind original native presentation tests to the existing CI router

The original affected-validation planner rejects unmapped paths before handling exact test selectors. The new HanlinNativePresentationTests source was absent from its map. This change adds only that exact test path and its suite to the existing original_widget_contracts component.

The map changes by112 additive bytes:59 for the path and53 for the suite. All118 components,1246 no-impact patterns, original ordering, selector grammar, unmapped rejection, workers and result gates remain intact. Root verified both full inverse steps; independent review is included.

## Actual source and required selection

- Product parent:5d1d7cbe97c674152f6317a2fc40761306b4470f (PR56).
- Existing registered workflow310046367: build-ios26-unsigned-ipa.yml, source0db884a7fcf4e5da8687bc52e48947276dc30b8d.
- Legitimate compare base:9360325d31e9c815359d8adc097538835acc4246, immediately before the reload product change.
- Select all six exact existing methods, listed in SOURCE-ROUTE.json. A suite-only selector is intentionally not used because its original presence gate accepts any executed descendant.
- testflight_upload, runtime_publish_release, runtime_bundle_only, full_validation, simulator_e2e_only and all unrelated modes remain false.

This is the original app-hosted iOS workflow, including its full dependency preparation; it is not a small package compile. Native execution has NOT_RUN at source publication. The original12 portable planner/verifier methods are documented but have NOT_RUN in this packet; the live original planner will evaluate the actual published commit delta.

## Source custody and acceptance

Neither reload source nor its test is a refresh-original-sources destination. Original native dependencies can be refreshed by the workflow. Retain its upstream resolution, adapted-source archive, binary diff, resolved lock, current source/run/toolchain/selector admission and actual xcresult. Do not equate a successful plan or an unchanged Git HEAD with native acceptance or a pristine dependency tree.

Require six exact Passed native methods, no skipped/missing selections, xcodebuild exit0 and retained logs/result. Original240-minute job and300-second per-method bounds remain unchanged. No distribution job is selected. Current physical runner, simulator and closure are established only by actual workflow evidence; a label alone is not resource or process proof.
