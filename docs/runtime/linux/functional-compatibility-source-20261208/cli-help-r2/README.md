# Narrow original-apk help correction — r2 source freeze

The first operation remains FAILED_HELP_EXIT_ASSUMPTION. Its exact binary, raw output and cleanup are preserved by d4c02253. No package installation or seven-tool compatibility result is inferred from that attempt.

The correction is confined to three source files: the canonical POC's compatibility command status check, the pure compatibility contract, and its affected tests. The driver, launcher, shared watchdog, original SDK/frameworks/rootfs, signed index pins, all11 owned fixtures, package solver/install commands, budgets and prior POC modes remain byte-identical.

The original apk.c usage() returns1. Only the five exact predeclared help ID/argv pairs expect1; malformed or unknown help commands are rejected. Version, query, simulation, fetching, verification, installation and every normal tool still require0. Timeout, signal, mismatched shell status or unexpected stderr are not accepted as help success.

Original applet.c is_group() selects only APK without an applet; a named applet selects its own group plus GLOBAL and applicable COMMIT/QUERY groups. The renderer never examines verbosity. Accordingly top-level help is qualified for its command-list usage and expected command names. Actual add-help must carry GLOBAL and COMMIT flags; query-help must carry its QUERY options; fetch and verify each require their own usage and GLOBAL scope. Required option tokens are checked at actual option-line boundaries, preventing prefix or unrelated-description matches. No -v workaround is used.

Eight directly affected pure controls passed once: positive/negative help status and scope, preservation of normal-command failure handling, and the two existing canonical-source preservation assertions. Three meaningful new tests bring the compatibility module to34 tests; the entire module was not rerun locally. There was no new compiler, guest, index, payload, installation or fixture execution.

The separate r2 spec has new run identity and code hashes. Proposed execution after root authorization: the same run_poc.py --compatibility-spec entry point, a new private /Users/m1/builds/hanlin-linux-compatibility-0804-ff770f81-r2 workspace, one consumer-only build and one fresh original native runtime under the unchanged540-second campaign and shared resource/cancellation watchdog. No automatic retry or index/pin fallback. Root owns external archival and dispatch authorization.
