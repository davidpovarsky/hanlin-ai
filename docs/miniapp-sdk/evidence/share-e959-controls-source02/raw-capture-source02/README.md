# Bounded original SSH capture adapter

This source-only successor repairs Root's proposed capture wrapper `800d2c17262cc186aeff1a63e7821c7fd03a4f10`. It changes local transport storage and process handling; the remote observer, generator, dispatch bytes and original operation deadlines are not changed.

Only the collector owns the raw-file descriptors. SSH uses nonblocking pipes, and a selector enforces the existing shared capture allowance while delivering stdin and retaining stdout/stderr. At overflow, the exact retained prefix and one observed overflow byte are kept, and the attempt is explicitly incomplete. Timeout closes stdin, kills only the directly owned Popen process if needed, and permits a separately bounded two-second reap. Descendant pipe writers cannot hold the retained raw files open. No group or remote closure is inferred.

The original 4 MiB relay cap remains in force. With the currently retained 114,688-byte allocation, the maximum 2 MiB raw capture and 64 KiB metadata/alignment reserve project to 2,277,376 bytes. Future phases must include every retained relay file in a fresh preflight. No cleanup or overwrite is performed.

Stable stream identities are read in bounded chunks. Finalization errors produce a failure terminal, and a terminal-retention failure emits a small fallback rather than a successful receipt. The unchanged original observer terminal fields are supplied from actual results. Incomplete captures have an empty `files` array, so they cannot satisfy the original successful-stdout join.

The source, full patch and complete inverse were parsed and checked as data only. **No wrapper, SSH, observer, generator or native execution occurred.** The first author checker had an AST-literal bookkeeping error, preserved in `Proof/CHECKER-DIAGNOSTIC.json`; the corrected checker made no candidate change.

Root owns fresh resource admission, exact phase binding, any single runtime dispatch, raw artifact anchoring and independent known-process closure. Source peer and Root review remain required before execution. The complete observer packet94c2 and its independent peer remain separate and unchanged.
