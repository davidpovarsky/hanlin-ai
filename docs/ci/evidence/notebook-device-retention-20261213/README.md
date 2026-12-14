# Notebook Hanlin device producer retention fix

Source-only successor: `40955f28bec16f8e06ec5442dd2428b4744a69c1`. Direct parent: `245f16939b7eb95d1094e61eafdbcca6f7c01689`.

## Observed failure

Run `49166752302`, attempt1, job `151248166916` completed CANCELLED. Its official check annotation states that the job exceeded its two-hour execution limit. The workflow set the original device job to120 minutes. The original app build succeeded in4436 seconds; app lookup, unsigned IPA packaging and all packaged validation finished119m43s after job entry. Cache saving then began and was interrupted18 seconds later. The raw log shows tar/zstd work and subsequent provider cleanup of the owned zstd process, without a completed compiler-cache save. This is a terminal whole-job failure, not a whole-producer success.

The original SourcePackages cache was saved at22:15:15 UTC,2,825,109,725 bytes, with the exact lock/toolchain key recorded in CACHES.json. The original-ref API showed only this cache and the metadata tool cache. The DerivedData restore was a MISS and no completed derived cache appears in that result. The original summary records an unsigned IPA of485,544,523 bytes and SHA25662c10a3cb3fa2c68021261f366e25610e15b948afe21e09c62154f1d6ca80fa8; its upload step was skipped. That hash is preserved as reported evidence, not custody of IPA bytes.

The packaged dyld report passed for99 Mach-O files,94 frameworks and5 executable bundles, with0 unresolved dependencies. The complete64-file build-log artifact was downloaded, SHA256/CRC verified and indexed; its archive and original raw job log are retained here. The prepared SDK artifact remains metadata-recorded only and is not promoted to an installed/published SDK.

## Minimal permanent change

Only `.github/workflows/build-ios26-unsigned-ipa.yml` changes. The device job allowance is150 minutes. The unchanged257-byte Upload unsigned IPA artifact block now follows successful packaged validation and precedes Save successful incremental Xcode compiler state. The cache-save condition, paths and key remain unchanged. The complete original build, runtime, packaging, resource, localization and dyld gates remain intact. No failure becomes success and no continue-on-error is added. The original publisher still requires the complete producer to succeed.

The parsed YAML contains all46 original steps with identical values, conditions and payloads; only this step's position changes. Every other job and top-level workflow value is identical. Reversing the two edits reproduces all230,967 original bytes. Git tree comparison verifies all22,854 other entries retain exact modes and object IDs; all27 original generated SDK input SHA256 values still match. No Swift, package, lockfile, generated graph, RuntimeCore source, journal or Notebook9cb change is included.

## Dispatch preparation and limits

`SUCCESSOR-DISPATCH-PREPARED.json` retains all25 original input names and values except the original source binding `compare_base_sha`; its ref names this explicit successor. Target remains `sdk_native_locked_inputs`. TestFlight upload, Runtime release, forced clean, extra full validation and warm rebuild stay false. This packet has NOT been dispatched by Daniel. Root owns the single reviewed next entry. No same-head120-minute retry was sent.

The actual original runner was arm64 `xcode-27`, Xcode27.2/27B52, iPhoneOS SDK27.2, deployment27.0, Release, and original Node24.5.0. Future runner identity must be observed again. Caches are an optimization; the new150-minute allowance is budgeted for a cold build and must not assume access to a different branch's cache or guaranteed savings. Runtime success and artifact delivery remain NOT_RUN for this successor. No shared Mac allocation was made.

## Evidence

The full provider raw job is gzip-compressed losslessly; decompress it to reproduce27,427,987 bytes and SHA2563845c9c1c2b2330e46b418909f87dae8d2ab8fad1c153ee1f51847138758f85a. The provider artifact archive is retained byte-for-byte at3,218,114 bytes/SHA256ccf7d256eb668751d24d64baa224bd30140e5c2c661360ae580ec348bfb99337. Its64 original entries total37,355,945 bytes. Source before/after tree records are gzip-compressed losslessly and preserve every Git object/mode comparison. INDEX.json describes this delivery.
