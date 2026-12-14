# Native presentation engine comparison — 2026-12-14

Scope: native widgets and Live Activities only. Web MiniApps excluded. Source and offline decode/size comparison, not an app integration, APNs delivery, device UI acceptance or release decision.

## Inputs and provenance
- Hanlin fixed data contract: PR88 6dc4a799731fa95471faaf1d81b3031df3324b75; original HanlinAgentLiveActivityAttributes.swift Git blob 715124f05cf5b450e8d396c2b3140256698d923c.
- Voltra upstream c87a56cd47bd493a80b18b22b081e129eade841e; original Node server renderer 2.8.0; original Swift Brotli/AST parser, with a small Codable wrapper mirroring VoltraAttributes.ContentState because ActivityKit is iOS-only.
- Lykta project fork itorah/lykta-ipad-20261214 at 0188ef176417aa974691a7f9326b07696542446f on GCP; Core tree 4430e7276ef9f4b9d06d940f365b9918832061c5 and Rendering tree 8054a8dcc70a3c3d4c13f780828ef07277d4baa1 exactly match Mac checkout 814b36c88c499057cbe72151a2e9fa1bdb7a67c6, clean within those paths. Original LyktaActivity.ContentState legacy and compact (compactSince 0.8.0) and all 26 original Core sources. No Lykta implementation sources or license documents copied into this lab.
- Four common fictional Hebrew semantic fixtures: status, progress, countdown, metrics. Rich fixtures: 12-point bar chart, six repeated rows. Equivalent information, not pixel-identical; eight Live Activity regions for rich engines. Hanlin fixed cannot express arbitrary rich layouts, therefore not ranked on them.
- Mac2 Apple Swift 6.4 optimized -O -whole-module-optimization; upstream Voltra Swift 5 language mode, others Swift 6. 100 warmups + 1,000 measured decode operations for each engine/encoding/case, sequential, same host. Timed decode only: excludes generation, network, OS delivery, rendering, memory/energy and launch. Shared host variation not controlled; use results as preliminary microbenchmark. Verify on physical iPad/iPhone before product selection. Content-state JSON bytes only, no APNs envelope/attributes overhead. Every decode verified expected revision/title or fingerprint/layout/region existence as applicable, not visual equality.

## Results
| fixture | Hanlin bytes / p50 ms | Lykta compact bytes / p50 ms | Voltra bytes / p50 ms |
|---|---:|---:|---:|
| status | 116 / .009708 | 174 / .179125 | 361 / .253458 |
| progress | 160 / .005667 | 236 / .374583 | 433 / .595000 |
| countdown | 109 / .004042 | 176 / .142916 | 345 / .247875 |
| metrics | 202 / .009000 | 232 / .545750 | 453 / .830375 |
| rich chart | not supported | 277 / .240291 | 541 / .358416 |
| rich rows | not supported | 308 / .815708 | 617 / 1.585750 |

22,000 measured operations + 2,200 warmups all passed. Baseline four total 587 B Hanlin fixed / 818 B Lykta compact / 1540 B Lykta legacy / 1592 B Voltra. Six rich-engine cases total 1403 B Lykta compact / 2750 B Voltra, ~49% reduction in this fixture set. Lykta compact p50 faster on each fixture, ~1.4–1.9x. Raw p95/mean included. First comparison compile failed only in lab wrapper due to ambiguous optional Version member; corrected to LyktaActivity.ContentState.compactSince. Existing original sources untouched; Hanlin/Voltra binary paths unaffected by correction in inactive conditional. Jobs job_7a1b1bb8521b (initial failed), job_7e0b9ae289c8 (success); rich results subsequent foreground command. No physical QA.

## Reproduction
In Tools/VoltraLab with locked dependencies: node compare-fixtures.cjs and node rich-compare-fixtures.cjs; capture JSON. Compile comparison/Benchmark.swift with original Hanlin attributes file (no define), Voltra parser set from native/README.md (-D VOLTRA, Swift 5), or all Lykta Core/Sources/LyktaCore/*.swift (-D LYKTA, Swift 6), using xcrun swiftc -O -whole-module-optimization and isolated module cache. Run each executable with comparison/compare-fixtures.json; only Voltra and Lykta with rich-compare-fixtures.json. Do not use Lykta's standalone distribution as a product.

## Decision proposal, not integration
Retain Hanlin fixed native schema for simple activities; original Expo UI/Expo Widgets installed-layout and props flow (conditional ActivityKit push token) and NativeScript/ScriptWidget local verified artifacts (snapshotRef/SHA and pushType:nil in inspected controller). These are installed MiniApp engines, not equivalent to server-driven content-state; no fabricated benchmark for them. Lykta is the leading iOS dynamic-data candidate for these fixtures: typed declarative validation, reusable parts, templates, effects, conditions, native SVG/Charts, compact versioned wire, fallback. Current WidgetLayout enum offers six families, lacks systemExtraLarge. Voltra seven families, richer JSX authoring, image support, chart mark data, Android pathway and existing Expo fit; keep as lab/import adapter or feature-gap candidate, do not ship two competing generic iOS renderers by default. One canonical Hanlin SDK capability model and existing iTorahPush lifecycle/permissions/registry remain authoritative; selective adaptation of Lykta's template/renderer/codec (and evaluate APNs broadcast separately). No parallel gateway or unsafe agent-provided executable code. Require parity on original MiniApps, visual RTL/light/dark/XL/interaction, memory and battery, APNs start/update/end on signed physical devices, security/entitlement review before adoption. No Web work. Asana existing architecture/parity/Voltra/Lykta tasks.
