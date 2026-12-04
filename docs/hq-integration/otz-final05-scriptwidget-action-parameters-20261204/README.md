# Original ScriptWidget action parameter declaration repair

The original Button action parameter is implemented by the native renderer and runtime. SDK staging omitted its TypeScript declaration because the original service-type generator still recognized an old event-construction spelling.

The two-file leaf repairs only the original generator and its existing test file. It preserves committed `original-api.d.ts`, `components.d.ts`, public guides and runtime bytes. Generated declarations now exactly recover the committed contract, and incomplete conversion/event/registration bindings fail generation.

## Actual focused validation

Two new methods ran once against the old generator and failed: real TypeScript TS2322 for a missing `actionParameters` property and a missing native-binding-drift refusal. They then passed against the correction, with zero failures or skips. The actual compiler is TypeScript6.0.3 behind the original6.0.2 wrapper; all149 compiler files exactly match the verified original Mac2 Expo cache. Node24.5 ran on Google. All163 source inputs and the compiler closure remained unchanged. Existing methods and native suites were not rerun.

`ACCEPTANCE.json` retains exact source SHAs, raw TAP, source/compiler inventories, timings and limitations. `RAW.tar.xz` contains all18 declared raw files plus their manifest, with complete readback verification. The separately requested independent8-line publisher-upload review is included without executing it.

## Original producer continuation

The generator is one actual member of the sealed original Node401 source manifest. This change requires the existing original owner to prepare a current NodeHost at the single composed successor, even though all16 native recipe inputs are identical. Do not rewrite the old archive manifest or reuse its absent declaration as current acceptance.

The unchanged original workflow command is:

```bash
node Scripts/MiniApps/check-authoring-examples.mjs \
  --sdk-archive build/runtime-host/RuntimeHostResources.zip \
  --require-sdk-docs \
  --report "$SPLIT_EVIDENCE/miniapp-documentation-snippets.json"
```

This full original shipping-archive validation remains NOT_RUN on the new NodeHost. Native25, image-origin, selected14 import, full App, Simulator, signing and release are separate open gates. Original `release11301_seal` owns native dispatch; ROOT composes the single successor. No producer or install was started by this leaf.
