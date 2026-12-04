# Agent Workspace through original Host Services

The Swift SDK issues `HanlinAgentWorkspaceAccess` from an original Session or validated canonical run. `agent.workspace` forwards to that handle through the existing Host broker. The wire command cannot choose an account, conversation, profile, run, store, directory, or authority closure.

## Consumers

| Consumer | Existing entry point |
| --- | --- |
| Native Swift SDK | `application.agentWorkspace(conversationID:runID:)`, then the handle's typed methods |
| Swift MiniApp | `SwiftMiniAppHostServicesAdapter(..., agentWorkspaceAccess: issuedHandle).invokeWorkspace(payloadJSON:)` |
| Expo | `HostServices.workspace.invoke(command)`, after the host supplies the issued handle |
| NativeScript | `createHostServices().workspace.invoke(command)`, after the host supplies the issued handle |
| Node / TypeScript | `import {workspace} from 'hanlin:runtime'`; await `workspace.invoke(command)` |
| Embedded Python | `from hanlin import workspace`; `workspace.invoke(command)` |
| JavaScriptCore | synchronous `workspace.invoke(command)` in the original runtime execution queue |
| Built-in agent tool | `agent_workspace`, issued from the actual original Host call |

MiniApps receive an explicit host-issued handle; merely naming `agent.workspace` or importing its facade grants no access. The original host validates its namespace and live authority on every operation. A handle bound to another original agent workspace is rejected.

## Contract

Commands are `list`, `get`, `read`, `create`, `register`, `update`, `export`, `restore`, `forget`, and `cleanup`. Native Swift validation rejects unknown top-level parameters, ambiguous content inputs, invalid retention, mismatched versions, and fabricated authority. JSON values are checked before transport; nonfinite numbers, cycles, non-JSON objects, and lossy encodings do not enqueue an operation.

`read` uses byte offsets and a caller-selected positive byte limit. Choose `encoding: 'base64'` for binary data or a range splitting a UTF-8 scalar. `nextOffset` is null at the end. Listing defaults to a page, not a product quota; the caller controls subsequent pages and page size.

Creating a new version supplies `artifactID` and `expectedLatestVersion`. Metadata changes and forgetting require `expectedMetadataRevision`. The original index preserves tombstones and never reuses an allocated version number. Durable artifacts are not evicted to meet a cache budget. Cleanup only removes eligible expired cache references; canonical effect receipts remain.

`restore` requires the retained source's `reference`, a reviewed `expectedLatestVersion`, and `fileName`. It verifies and streams the original bytes into a new version of the same artifact ID, preserving the selected version's title, MIME type and retention. The new version depends on the exact source version. Earlier versions and tombstones remain unchanged; removed bytes cannot be restored. A stale review is rejected before publication, and the original index performs the final version CAS after publication.

Native file imports, exports and restoration stream through the one original FileService writer. The SDK retains security-scoped access while importing, checks source identity and size, and publishes atomically. It registers provenance and metadata in the original tool-result index after publication.

## Acknowledgment and cancellation

The response has `schemaRevision`, `operation`, `effectState`, `authorityCurrent`, and the operation's actual `result`. Read-only calls report `confirmedNoEffect`; acknowledged mutations report `confirmedCommitted`.

An export/import/restore file receipt can contain an actual file together with `registrationError`, or `publicationDurable: false` after a directory fsync failure. Those fields do not mean publication failed. Preserve the receipt and reconcile it; do not automatically repeat the operation.

If a native command returns but its durable command receipt cannot be saved, Node exposes `error.requiresReconciliation`, `error.nativeResult` when readable, and the original output paths. Python exposes `requires_reconciliation`, `native_result`, and the original command identity. JSC preserves the same native envelope. No adapter retries the acknowledged native command.

The artifact browser retains its original publication receipts during its own lifetime, including refresh and same-workspace handle reissue. Unavailable handles show read-only receipt warnings; original application ownership failure clears this UI state. Registered versions reopen from the original registry. This does not add a persistent UI receipt database or automatically rediscover an unindexed direct-UI publication after process termination.

## Examples

Node or TypeScript in an original, authorized execution:

```ts
import {workspace} from 'hanlin:runtime';

const created = await workspace.invoke({
  operation: 'create', title: 'Notes', text: 'שלום'
});
const artifact = created.result;
const bytes = await workspace.invoke({
  operation: 'read', reference: artifact.referenceID,
  offset: 0, limit: 65536, encoding: 'base64'
});
const changed = await workspace.invoke({
  operation: 'update', reference: artifact.referenceID,
  expectedMetadataRevision: artifact.metadataRevision,
  title: 'Reviewed notes'
});
```

Python uses the same native contract:

```python
from hanlin import workspace

page = workspace.invoke({'operation': 'list', 'includeAllVersions': True})
for artifact in page['result']['artifacts']:
    print(artifact['referenceID'], artifact['version'], artifact['sha256'])
```

## Type generation and verification

The shared TypeScript facade lives in `Packages/HanlinExpoUI/src/apple-services.ts`. The original `Scripts/NativeScript/build-host-services.mjs` generator emits the shipped NativeScript JavaScript and declarations and the type-only Node/JSC overlay from that one source. It registers no new engine or service. Positive and negative contract fixtures run with strict TypeScript; generated output is checked for drift.

Node worker/port tests and Python language fixtures exercise the actual language adapters but use an explicit native responder fixture. They are transport evidence, not proof that an Apple API or the hosted Swift workspace works. `HanlinWorkspaceHostBridgeTests` exercises the real native store and embedded runtimes in the application test host; its execution result must be recorded separately for the tested SHA.

Changing the canonical workspace contract changes the generated source hash and the Node Host type asset fingerprint. Consumers must install the original producer's host support matching their composed source. An older native catalog or Host bundle is not byte-equivalent merely because the generic JavaScript transport is unchanged; native framework applicability and the updated host resources remain separate acceptance checks.
