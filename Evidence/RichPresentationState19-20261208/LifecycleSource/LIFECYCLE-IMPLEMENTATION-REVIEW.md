# Lower19 test lifecycle source cut — review only

No test, boot, install, app launch, termination, shutdown, or signing has been performed by this cut. The 19 original authored cases remain NOT_RUN. The existing build-only controller and all failed/successful historical phases are unchanged.

## Concrete files and ownership

This extends the existing lower19 run_phase.py/phase_guard.py test branch in controller-test-proposal. It does not create a second runtime, task store, renderer, or background service. owned_workers.py and the unused test-copy prepare_native.py retain their exact reviewed source. The only new helper, test_app_identity.py, is read-only: it observes the original diagnostic host's existing record and public CoreSimulator container/state APIs. It never boots, installs, launches, terminates, shuts down, or sends a nonzero signal to an app.

Production source7e906, all 145 original Swift inputs, original host sources, all assertions, and the original producer plist/product bytes remain unchanged.

## Admission is still locked

The test-only CLI requires an exact externally reviewed BUILD_ADMISSION.json hash, actual package/link/resource/signature flags, a hash-bound explicit device handoff with postTestLifecycleApproved, actual runtime app and xctestrun manifests, and a separately measured device-growth allowance. These future acceptance files are deliberately not fabricated or populated by this source cut.

Only preserved device1BD85C21-37D8-42FB-85A8-369C6D01FE63 and new bundle com.hanlin.richstate.lower19.conv3be487f3 are permitted. Existing ActionsLab apps, App Groups, workflows and data are preserved. No erase, reset, uninstall, service restart, shared-service signal or foreign PID operation is present.

## Existing xctestrun environment, actual per-execution identity

The original scheme already defines HANLIN_RICH_STATE_ADMISSION_RUN with a source/attempt candidate constant. That constant alone is not a per-execution proof.

Installed Apple Xcode27.2 man page xcodebuild.xctestrun.5, SHA8499de84ffca0fc5619bb7e14fea1bc7b31fa5e798cc7d091cedd3a5f1bcf687, lines153–156 documents EnvironmentVariables as the environment supplied to the test host. The implementation requires the actual generated version2 xctestrun's sole original HanlinScriptExtensionsTests target and original key. It derives one private sibling plist by changing only that existing key to the controller's actual run UUID. Plist structural equality after restoring that key proves no other metadata changed; original bytes remain hash-bound. Keeping the copy beside its producer preserves __TESTROOT__ resolution. The original Swift host already reads this environment key and requires no source edit.

Actual propagation is still NOT_RUN. Acceptance requires the original runtime file to contain this new UUID, exact bundle, actual PID and one loaded dynamic image with the three original type identities. A unique-bundle absence check before install, absence of an old record after install, and observed live process start no earlier than this Xcode launch prevent accepting an old matching host or record.

## Independent deadlines and early-failure authority

The same guardian owns each direct helper group and the native Xcode group. Its test branch has a 440-second overall workflow ceiling, a separate maximum240-second native stage (soft237/hard240), and a maximum52-second cleanup interval. Pre-native bounds are device query6, boot20, readiness60, absence check6, install20 and installed-product verification10 seconds. Every helper has a finite direct-parent drain; the overall cap prevents accumulating extra native time.

Only small nonblocking events are sent during the live deadline loop. Full argv/results remain in memory and are reported after cleanup. Original file hashing, container queries and process-record reads run in bounded child helpers; they cannot block the guardian's deadline. The parent serializes both initial resource samples before assertions and continues normal pressure, available-memory, swap, disk and global/UID headroom checks. Initial boot headroom requires at least512 and the actual approved device-growth cap is monitored separately from the existing2GiB workspace cap.

The guardian does not assume application ownership when boot or installation fails. Before any exact-bundle terminate, it requires a verified absent baseline, an actual install attempt, and a fresh full current container/bundle/executable/runtime-manifest match. A missing or stale app acknowledgement never becomes a clean-closure proof. The exact device can be shut down only after this owned workflow attempted its boot under the explicit lease.

Public exact-bundle terminate and exact-device shutdown are separately bounded. App PID absence is checked separately from Xcode/helper PGID absence. EPERM, unknown identity, lost record, surviving process, cleanup signal/error or missing Shutdown evidence fails the control gate. Shared CoreSimulator/Xcode services are never signalled.

## Remaining review and actual gates

All Python files parse successfully; no lifecycle branch has executed. Source review is required before staging. Actual successful build, link maps, runtime signing, generated xctestrun, complete runtime payload manifest and device-growth admission remain prerequisites. Native case success must later be reconciled from the actual named15methods/19expanded cases; command exit0 or zero discovered tests is insufficient.

This gate covers the lower original rich-state/authority contract only. It does not qualify OpenUI47, mounted forms, Snippet UI, system Share, real Shortcuts, physical devices or a shipping application.
