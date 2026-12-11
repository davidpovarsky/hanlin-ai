# Exact 0804 continuation of the original Simulator fixture

This directory contains an opt-in consumer manifest and a frozen staging plan for the SAME original XCTest at `../Tests/SwiptermSimulatorTests/NativeRuntimeSimulatorTests.swift`. It is not a second runtime or a rewritten test. The one semantic manifest change is the original dependency revision from 3ddefa0 (0801) to 12384d7 (0804). All other manifest bytes and the entire original 11-row workload remain unchanged.

This is a genuine `Package.swift` and therefore a new original-inventory input. It is a staging manifest: copy it to a fresh owned native workspace alongside the exact original Tests source and verified resource before invoking Xcode. The baseline Package.swift, Package.resolved, old workspace, UDID and all 0801 evidence remain unchanged. No candidate Package.resolved is authored here.

## What is established

The closed rollback donor exists at the exact 0804 checkout, has a clean full Git status and the original upstream manifest. The two published authenticated ZIPs and their private cache entries are available, as is the original Alpine rootfs. The existing consumed-identity receipt supplies the specific iOS Simulator slice hashes. These binary identities are inherited during this source-only preparation; actual staging must verify the newly consumed bytes.

The donor workspace-state contains absolute artifact paths; its checkout has absolute object alternates and a local origin pointing into the donor repository. Consequently the staging plan copies only artifact/repository CACHES into a new private PackageCache and lets original Xcode/SwiftPM produce the new checkout, workspace state and lock. It never reuses the donor in place or manufactures an originHash.

The original current `xcodebuild -help` confirms -skipPackageUpdates and the private cache/resolution/test flags. Only that read-only help command ran during preparation. Cache-only resolution remains an unexecuted setup gate; if it fails, preserve the first outcome and stop rather than silently downloading, substituting a target or rewriting upstream sources.

## Scope and next authorization

`specification.json` binds the exact source, candidate, asset, rootfs and donor receipts; it records the proposed single resolver/boot/test commands and finite resource bounds for root review. The root owns the future native dispatch after source review and fresh measured ownership/resource checks. No resolve, build, boot, test, signing command, source/archive download or simulator mutation has occurred in this preparation.

A passing future result would be original 0804 standalone Simulator evidence only. Physical device, product integration, full G1, licensing, security and distribution remain separate gates. The old 100 ms PTY drain remains part of the functional fixture and is not used for comparative performance claims.
