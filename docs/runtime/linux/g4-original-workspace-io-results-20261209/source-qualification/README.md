# Original Worker workspace I/O — source qualification only

The proposed command selects the unchanged original Tests/workspace-io.test.mjs file. Its two top-level tests check named fs/fs-promises imports and relative sync/async copy/rename destinations, native realpath and promisified exists against the execution workspace.

Both tests create benign temporary files, run the original execution-worker.mjs, require exact completed results and retain original Worker termination and temporary-directory cleanup. The import chain uses the original execution context/module hooks and already-closed Fetch compatibility module. No new shell, package, Worker helper, adapter or runner is proposed.

The prior seventeen scoped desktop passes did not select this file. This adds named-import and paired-path regression assertions, without claiming that earlier cases never performed I/O. Both proposed outcomes remain NOT_RUN.

## Inputs and bounds

Five exact maintained source files are retained under sources/ with SHA-256 and Git blob identities. Their whole Host tree is 68c3114d, materialized at 7b71827e and covered by the supplied closed 3717cb0f reconciliation. No fresh reference query occurred. The original package test script already includes Tests/*.test.mjs.

Use the existing authenticated desktop Node 24.22.1 and original --test --test-concurrency=1 --test-reporter=tap invocation selecting only this file. The declared version is 24.5.0; exact declared-version acceptance stays false.

Preserve the original 180-second command guard, 200-second caller, 240-second outer, 2 GiB owned allocation, 4 GiB RSS, 6 GiB runtime free-disk floor, 20% runtime memory floor, 32 MiB log cap and original initial 8 GiB/40% capacity checks. The fixture has no separate per-test deadline; the existing command guard bounds a stalled Worker promise. No timeout extension or retry is proposed.

The future owned work directory was not created or probed. Root must separately bind a concrete invocation and fresh source/lock/binary/resource/ownership evidence before dispatch. Successful original cleanup removes temporary files; a separate filesystem trace or final Worker exit table is not promised.

## Alternative prerequisite

The original eight-case portable-shell file was inspected but not selected: its module requires the custom hanlinCommandAdapterVersion export from patched Yarn. The saved npm installation alone does not establish that prerequisite. This is an evidence gap, not proof that the installed patch is absent. No patch, import or install was attempted. Source copies and disposition are retained under inspected-not-selected/.

## Scope and history

This is ordinary file-I/O functional regression work, not proof of a security boundary or absolute-path/symlink confinement. No physical-device, embedded-engine, Swift Broker, both-app, full G4, performance, licensing or security acceptance follows.

No test, Node invocation, helper import, dependency operation, binary rehash, process/device query, network request or root mutation occurred. A JavaScript template quoting error happened before any remote writer dispatch; read-history.json preserves that authoring failure and its data-serialization correction. No operation was repeated.
