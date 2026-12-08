# Ordinary compatibility attempt r1 — retained first failure

The one authorized operation `job_77731285f61f` built the exact standalone consumer and booted the original0804 native runtime with JIT disabled. Original `apk --version` succeeded. Original `apk --help` emitted normal command-list help, empty stderr, and exit1; the harness had incorrectly required exit0. This is a harness CLI-exit/scope assumption mismatch. It is not an observed package-install or tool-compatibility failure.

No CLI gate was admitted. No repository update, dependency solver operation, APK payload download, installation, or sh/git/bash/python/node/npm/pip fixture ran. No retry occurred. The original failed receipt remains unchanged.

The original `apk.c` `usage()` returns1. The original renderer selects only the APK command-list group without an applet; applet help adds GLOBAL and supported COMMIT/QUERY groups. A separately frozen correction is required before another operation. All package/tool command failures must remain fail-closed.

The 17:49:17 UTC cleanup receipt finds all11 distinct observed PIDs absent. Its45 identity records include repeated observations; they are not45 distinct processes. Both shared-watchdog threads closed without a resource-stop reason. The historical success-path inputs-after receipt is absent. A separately timestamped, read-only post-failure verification rechecked the original source/framework inputs against before; its proof matches14be98be unchanged.

The exact binary, original captured apk executable, frozen controller sources and complete selected raw receipts are retained only in the private closed bundle. Public Git contains text/source/metadata only. Native binaries, third-party payloads and the guest image are not published. Root owns any future archive upload.
