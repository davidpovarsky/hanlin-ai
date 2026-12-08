# Request artifact lifetime: original-source trace

Source reviewed: af437518b474f38bacec7325d0fc888d1b79483c (parent d411).
This is a read-only architecture/retention review. No cleanup API, storage
policy, deletion, native test or device operation was executed.

## Existing authorities

| Original source | Observed behavior | Consequence for prepared requests |
| --- | --- | --- |
| HanlinScriptExtensionStore.swift, storeArtifact/materializeResources | Stores verified immutable bytes in Packages/<installed>/generations/<generation>/artifacts/<digest>. The resource filename is only a returned dictionary key. | Distinct encoded invocation IDs produce distinct URLs. This is the existing store used by af437. |
| Same store, loadVerifiedArtifact | Binds path to installed ID, generation and SHA; rejects symlinks/nonregular files and verifies actual bytes. | Reuse this authority for any future lifecycle operation. A path or filename alone cannot authorize deletion. |
| Same store, recovery/save | Removes pending publication metadata or the v1 shadow during recovery; there is no artifact TTL or purge API in the reviewed source. | Expiry currently does not erase the new request artifact. |
| HanlinAtomicScriptStore.swift, uninstall/restore | Owns a separate Installed/packages tree. Uninstall journals a move into its tombstones tree; recovery reconciles that transaction and staging. | It is not an existing purge operation for ScriptingExtensions/Packages. |
| HanlinScriptingPlatform.swift, initialization/uninstall | Initializes Installed and the App Group extension store separately. Uninstall invalidates widget exposure, calls the installed-store uninstall, then refreshes the publication. | The reviewed upper uninstall does not delete extension artifacts. |
| HanlinShareInboxStore.swift, removeFromInbox | Adds a visibility tombstone. The original immutable files intentionally remain readable by queued invocations, previews and drafts. | This operation must not be repurposed as physical deletion or cleanup of ordinary shares. |
| HanlinInvocationDelivery/Queue | Preserves the whole original invocation in the queue/receipt record. Expiry changes admission/status. isTerminal includes deferred and needsForeground as well as success/failure/cancellation. | Do not use isTerminal alone to authorize deletion. Removing a prepared artifact is not complete erasure of input already retained by the original Inbox/receipt. |

The af437 candidate sets removedOnCompletion=false because the file belongs
to the original artifact store. It preserves public.json and the public
filename. The source-scope lifetime test is not proof of Apple's completion
or Share-prewarm behavior; that remains a separate real Shortcuts gate.

## Concrete bounded direction for a successor

First add bounded accounting/admission in the **same original artifact
store**, not a new queue, result catalog, inbox or cleanup service. Use the
existing canonical one-MiB envelope limit. A host-selected total byte/count
budget across an installation's generations should reject a new request
before writing when capacity is exhausted or accounting is incomplete.
A scan must have explicit file/byte/time budgets and report continuation
or incomplete accounting; an incomplete scan cannot be called a complete
quota check. Concrete production budget defaults still need agreement and
measured native behavior. There is no currently enforced aggregate quota.

Physical purge needs a stronger ownership boundary before it is safe:

1. Select only an exact original prepared-request reference and original
   strict envelope, with matching installed ID, generation, content hash,
   invocation ID and expiry. Preserve unknown, corrupt or future formats.
2. Preserve every unexpired request. For admitted requests, inspect the
   exact original record and retain running, deferred, needsForeground and
   unreadable/ambiguous states. A stale lease is not proof that a reader or
   handler has drained.
3. Protect program/resource references, including resource manifests and
   retained/publication state. A format marker is not exclusive ownership:
   the same content-addressed namespace also carries general resources.
4. Fence materialization and deletion with the existing store transaction
   boundary. storeArtifact itself currently has no withLock wrapper.
   Adding a lock only around purge would not serialize existing writers or
   the interval between an artifact write and a later catalog publication.
5. If exclusive request ownership cannot be proven from current records,
   add purpose/reference ownership metadata **inside the original artifact
   store's write protocol** before enabling deletion. Generic/preexisting
   artifacts must remain protected; do not infer ownership from mtime,
   filename or a JSON marker.
6. Bound work and deletion counts on an existing explicit lifecycle path.
   No timer, cron job, automation or independent cleanup process is needed.
   Retain original Inbox/receipt behavior until their owners separately
   define user-visible history/erasure policy.

This recommends accounting first and deletion only after an explicit,
tested ownership protocol. It does not authorize a broad sweep of the
generation directory. AtomicScriptStore's journal/tombstone approach is a
useful original design to extend, but its existing methods operate on a
different tree and cannot simply be called to clear these artifacts.

## Acceptance required before such a policy ships

Use original stores and exact bytes to verify: live requests survive;
expiry never removes a running or ambiguous request; concurrent prepare and
publication cannot lose files; same-digest generic/resource owners survive;
a rejected quota performs no write; bounded/incomplete scans fail closed;
symlink/path/hash corruption does not delete anything; only expired,
exclusively owned requests are removed; ordinary Inbox items, receipts and
rollback/resource references remain unchanged. Test crash recovery if a
new artifact metadata transaction is added.

These are proposed successor obligations, not tests already authored or
passed. The current frozen request-file candidate remains af437 and its
11 focused native cases remain NOT_RUN.
