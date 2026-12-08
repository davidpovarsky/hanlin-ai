# Original SwiptermKit iOS Simulator POC

This standalone XCTest target exercises the original pinned SwiptermKit and SwiptermKernel products on an owned iOS Simulator. It does not link either product into a Hanlin application or change the production runtime registry.

## Fixed inputs

- Official repository: https://github.com/swipt-automation/SwiptermKit
- Exact release revision: `3ddefa0506f162e45c7191497f959726c9530334` (`0.2.2026120801`).
- Rootfs: `alpine-minirootfs-3.25.0-aarch64.tar.gz` from https://dl-cdn.alpinelinux.org/alpine/v3.25/releases/aarch64/alpine-minirootfs-3.25.0-aarch64.tar.gz
- Rootfs SHA256: `d5b86450b26f7c28fd3a9384615e5b7054d1fb16addcabd8444478598dfb7672`. The canonical provenance evidence records independent detached-signature verification.
- Simulator deployment target: iOS 27.0. The test refuses a non-simulator build at runtime.
- JIT is explicitly disabled and must remain unprepared; no `prepareJIT` operation is called.

Place the verified rootfs archive in `Tests/SwiptermSimulatorTests/Resources/` only in the isolated native workspace. The archive is intentionally not stored in this Git source directory. The package copies the single archive to its resource bundle's top level. Copying the whole directory named `Resources` produced an observed resource-bundle signing failure on Xcode 27.0; the original failed source and logs are retained with the execution evidence.

## Functional scenario

One XCTest case checks rootfs SHA256 and installation, original native kernel boot, combined PTY stdout/stderr with guest exit status 7 and kernel identity, a Hebrew UTF-8 file roundtrip, a controlled read-only host mount with denied writes and denied escape reads, process SIGKILL termination, runtime suspend/resume, and shutdown.

The host-mount check uses only freshly created owned fixtures. It is a scoped boundary check, not a comprehensive security audit. Suspend/resume calls the upstream runtime API; it does not establish real device background behavior. The command helper has a 100 ms output-drain delay for functional output collection, so none of these timings is comparative performance evidence.

Each completed check writes a `HANLIN_SIM_POC` JSON row. The complete row list is also retained as the XCTest attachment `hanlin-linux-simulator-functional-receipt`. A thrown failure fails the XCTest case. The final success row explicitly keeps physical-device, production integration, G0, and G1 acceptance false.

## Reproduce in an isolated native workspace

Copy this source directory to a new task-owned workspace, copy in the independently verified archive, and verify its SHA256 before building. Use private DerivedData, package sources, and package cache paths. Confirm current host resources and active ownership before creating a uniquely named simulator. Never select an existing device owned by another task.

Resolve the package once without disabling initial resolution:

```sh
xcodebuild -resolvePackageDependencies \
  -scheme HanlinLinuxSimulatorPOC-Package \
  -clonedSourcePackagesDirPath "$POC_DIR/SourcePackages" \
  -packageCachePath "$POC_DIR/PackageCache"
```

`POC_DIR` must identify the new native workspace; run these commands from that directory. Verify that `Package.resolved` contains the exact revision above and the downloaded iOS simulator framework hashes match the evidence. Create your own simulator with `xcrun simctl create`, preserve its returned UDID, and wait for that specific UDID's `bootstatus` to finish. Bound first-boot waits. A device reported merely as `Booted` may still be performing data migration.

Run only the single functional scenario, preserving a fresh result bundle:

```sh
xcodebuild test \
  -scheme HanlinLinuxSimulatorPOC-Package \
  -destination "platform=iOS Simulator,id=$POC_UDID" \
  -destination-timeout 120 \
  -derivedDataPath "$POC_DIR/DerivedData" \
  -clonedSourcePackagesDirPath "$POC_DIR/SourcePackages" \
  -packageCachePath "$POC_DIR/PackageCache" \
  -disableAutomaticPackageResolution -jobs 2 \
  -parallel-testing-enabled NO \
  -maximum-concurrent-test-simulator-destinations 1 \
  -only-testing:SwiptermSimulatorTests/NativeRuntimeSimulatorTests/testOriginalJITlessNativeRuntime \
  -test-timeouts-enabled YES \
  -default-test-execution-time-allowance 90 \
  -maximum-test-execution-time-allowance 90 \
  -resultBundlePath "$POC_DIR/SimulatorPOC.xcresult"
```

Use an outer process-group deadline as well as XCTest's allowance, and record the actual command, source/package hashes, start/end timestamps, exit code, and log hash. Preserve failed attempts instead of overwriting their result bundles. Keep Xcode's default per-target Simulator signing. Inspect the produced test bundle's actual signature and distinguish local/ad hoc signing from a distribution-signed physical-device application.

Read the actual result bundle with `xcrun xcresulttool get test-results summary --path ... --compact`; a successful build alone does not pass this gate. Archive the closed xcresult and raw evidence, then shut down only the simulator created for this execution.

## Scope of acceptance

An executed passing result is iOS Simulator evidence for this standalone fixture. It does not prove physical-device behavior, Hanlin end-to-end integration, complete source reproduction, license approval, entitlement approval, or TestFlight eligibility. No production provider, package admission, or automatic engine selection is enabled by this source.

## Primary packaging references

- https://developer.apple.com/documentation/xcode/bundling-resources-with-a-swift-package
- https://developer.apple.com/documentation/packagedescription/resource/copy(_:)
- https://developer.apple.com/documentation/bundleresources/placing-content-in-a-bundle
