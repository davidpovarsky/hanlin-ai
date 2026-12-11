# Native reload presentation — original CI attempt 01

Source: `c6e31273e35a139acedb69edefcee00bbfe16c9f`. Legitimate comparison: `9360325d31e9c815359d8adc097538835acc4246`.

[Actual original workflow run 48712239622](https://github.com/davidpovarsky/hanlin-ai/actions/runs/48712239622) **failed before application compilation or requested test execution**. The original affected-validation planner passed and selected all six exact HanlinNativePresentationTests methods. The native job used GitHub Actions runner 1000031423; it did not use either shared Scaleway Mac.

The original upstream resolver stopped on the Gauge three-way merge. It reported that current host inputs were not changed; its preserved input patch is exactly empty. The actual downloaded artifacts were byte/digest matched against GitHub metadata. They preserve the 591-byte failure resolution and the 840-byte stack, but neither the failed upstream commit nor the conflict.diff contents. Those missing identities are unknown, not inferred from a later upstream HEAD.

The raw native log, actual plan, dispatch receipt and complete job/artifact metadata are retained here. Provider-summary success does not turn this failed attempt into test acceptance. App build, all six requested app tests, the direct MiniApps suite, interactive system Shortcuts/Share/Snippet, physical devices and distribution remain NOT_RUN for this candidate.

Follow-up is a preservation-correct repair of the original source merge and, if required, the existing failure evidence path. No skipped validation, source overwrite, silent upstream fallback or unchanged replay is justified.

This commit adds evidence only. It preserves the product, tests, validation map, workflow and locks of c6e byte for byte.
