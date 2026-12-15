# Public original MCP administration and conversation selection

`HanlinApplicationContext.mcp` exposes the original Hanlin MCP provider without mounting the settings or chat UI. Import `AI_Hanlin` from product `HanlinApplication`. The facade retains its context, and every facade shares the same original process-owned provider, registry, Keychain environment writer, installer and Node/MCP lifecycle. It does not create another registry, tool adapter, runtime or conversation selection store.

## Read and observe the original services

~~~swift
let mcp = context.mcp
try await mcp.load() // Original persistent load; does not start Node.
let installed = mcp.servers
let runtime = mcp.runtime
let currentStatuses = mcp.statuses
~~~

`servers`, `statuses`, `configuration`, `runtime`, `installState`, `persistentLoadState`, `lastError` and `isPerformingAdministration` read the original provider's observable properties. A SwiftUI host can observe these getters. The public server/compatibility/tool/preview value types are the original types, with externally read-only installed metadata. Secret references remain references; listing the registry does not resolve Keychain values. Non-secret environment values remain original metadata.

A failed persistent load throws. Use `load(retryFailedLoad: true)` only when the underlying storage issue has been addressed. Administration methods return their request's actual result or throw its error; a caller does not infer success from the mutable UI `lastError`.

## Configure, install and control

~~~swift
try await mcp.setEnabled(true)
let spec = try MCPPackageSpec("@scope/original-server@1.2.3")
let preview = try await mcp.preview(spec)
let server = try await mcp.install(spec, entryPointOverride: nil)

var settings = MCPServerSettings(server: server)
settings.displayName = "Reader tools"
settings.arguments = ["--workspace", hostWorkspace.path]
let updated = try await mcp.updateServer(server.id, settings: settings)

try await mcp.updateEnvironment([
    MCPEnvironmentDraft(name: "API_TOKEN", value: hostCredential, isSecret: true)
], for: updated.id)
try await mcp.start(updated.id)
let tools = try await mcp.tools(for: updated.id)
~~~

The example package is illustrative, not a recommendation or a package installed by the SDK. The original parser also accepts original supported remote/local `.tgz` sources. Preview, archive validation, compatibility checks, install transaction, protected environment persistence and runtime validation use the existing implementations.

`replacePackage(id, latestCompatible: false)` repairs/reinstalls the currently installed exact version; `true` follows the original update policy. `refreshTools`, `restart`, `stop`, `uninstall` and `setDebugLoggingEnabled` expose their original services. Tool descriptors retain exact input-schema bytes and the original verification, approval and rich-presentation metadata. They are metadata, not grants of tool execution authority.

A settings snapshot captures its installed package identity. The original registry applies editable fields to its current row, preserving current protected environment references. If the installed package changed, saving the old snapshot throws `installationChanged`; reload the actual server and construct new settings. Original entry-point/path validation still occurs in the original runtime.

Environment drafts use the original writer: new Keychain references are staged, the actual registry commits and is read back, and only unreachable old references are removed. An empty secret draft retains its current reference, matching the original editor. Duplicate normalized names are rejected before staging. Already-persisted duplicate environments produce a controlled runtime error instead of a `Dictionary(uniqueKeysWithValues:)` process trap.

## Read original resources and prompts

Import `MCP` when naming these result types. The facade returns the complete
types from the pinned Swift MCP SDK, including their `_meta` fields, through
the original client and embedded transport.

| Public method on `HanlinApplicationMCP` | Original result |
| --- | --- |
| `capabilities(for serverID: UUID)` | `MCP.Server.Capabilities` |
| `resources(for serverID: UUID, cursor: String? = nil)` | `MCP.ListResources.Result` |
| `resourceTemplates(for serverID: UUID, cursor: String? = nil)` | `MCP.ListResourceTemplates.Result` |
| `readResource(_ uri: String, from serverID: UUID)` | `MCP.ReadResource.Result` |
| `prompts(for serverID: UUID, cursor: String? = nil)` | `MCP.ListPrompts.Result` |
| `prompt(_ name: String, arguments: [String: String]? = nil, from serverID: UUID)` | `MCP.GetPrompt.Result` |

All six methods are `@MainActor public async throws`. Each explicit call may
lazily start its chosen installed server. They require the original persistent
load, enabled feature and current globally enabled server, and use the same
administration admission as other original lifecycle operations. Merely
loading or observing the registry still does not start a server.

~~~swift
import AI_Hanlin
import MCP

let declaration = try await mcp.capabilities(for: server.id)
if declaration.resources != nil {
    let page: MCP.ListResources.Result = try await mcp.resources(for: server.id)
    // Preserve page.nextCursor exactly if the host explicitly requests a next page.
    if let cursor = page.nextCursor {
        let next = try await mcp.resources(for: server.id, cursor: cursor)
        // Present next.resources and its original metadata.
        _ = next
    }
    // Read a resource only after the host has selected the intended original URI.
    if let chosen = page.resources.first {
        let content: MCP.ReadResource.Result =
            try await mcp.readResource(chosen.uri, from: server.id)
        // content.contents retains original text/blob fields and content metadata.
        _ = content
    }
}
if declaration.prompts != nil {
    let page: MCP.ListPrompts.Result = try await mcp.prompts(for: server.id)
    // After choosing an actual prompt and arguments:
    if let chosen = page.prompts.first {
        let result: MCP.GetPrompt.Result =
            try await mcp.prompt(chosen.name, arguments: hostArguments, from: server.id)
        // The host decides whether and where to use result.messages.
        _ = result
    }
}
~~~

The host chooses when to request another page, read a listed URI or retrieve a
prompt. List results preserve server order and opaque cursors; resource
templates remain original URI-template strings. Read/get preserve original
ordered text, image, audio, embedded resource and resource-link content as
supported by the pinned SDK. Returned URIs are not followed and returned
scripts are not executed. Prompt retrieval does not activate the prompt,
dispatch tools or insert messages into a conversation.

A server advertising only resources, only prompts or neither may initialize
successfully with an empty tool catalog. Startup and explicit tool refresh
send `tools/list` only when tools are advertised. Requesting an unadvertised
content capability throws `MCP.MCPError.methodNotFound` before the content
request; an actual server error remains its original typed error.

Cancelling the calling task or its original `RuntimeUserOperation` uses the
pinned client's request context and cancellation ID. Late responses cannot
turn cancellation into successful content. The original controller also
rejects a response from a stopped/replaced generation. No new content cache,
registry or runtime is introduced.

The complete capability value reports what the server declared. Subscription,
resource-update and live list-change APIs are outside this content unit even
when the declaration advertises those flags.

## Select servers for one actual conversation

~~~swift
let selected = try await mcp.selectedServers(for: conversationID)
try await mcp.setServer(server.id, selected: true, for: conversationID)

// The same selection is used by the original UI and the headless engine.
let controller = try context.conversationController(conversationID)
let updates = try controller.send(.init(
    text: userText, modelRecordID: model.id, tools: true
))
~~~

The facade validates the actual conversation in its retained context before and after asynchronous operations. Selection changes use the original atomic intent writer and original per-conversation observation. An absent selection uses original defaults; a persisted empty selection stays empty. Other conversations and concurrent selection intents are preserved. Selecting a UUID is a preference, not permission to execute tools: original current eligibility, host consent and run authority still apply.

An unreadable or duplicate-identity selection store no longer restores default MCP authority. The original request scope records the error and supplies an empty, disabled MCP scope. Original registry decoding also rejects ambiguous duplicate server identities.

## Administration ownership and cancellation

One original provider admission covers installation/replacement, lifecycle-changing tool and content discovery/retrieval, configuration, environment/settings changes and uninstall through their final recovery/readback. Overlapping administration throws `operationInProgress`; hosts can disable corresponding controls while `isPerformingAdministration` is true. This prevents a replacement from restoring an old, already-removed credential reference or resurrecting a concurrently uninstalled server.

`cancelInstall()` stays outside that admission. A cancellation before the installer has reported its first operation ID is retained for the correct installation and prevents the first runtime action. Later original progress IDs receive that same cancellation. Late progress or cancellation from a completed installation cannot rewrite a newer one's state. Failures restoring the package, registry or previous server are returned as explicit recovery failures. A durable completed installation is not reported as rolled back because of a later cancellation.

Foreground optional preload uses the same admission and its own lifetime token. Backgrounding invalidates pending preload before checking the original OS continuation. Original background stopping remains responsive and does not wait for or steal another operation's admission; in-flight user work retains its original continuation policy.

## Verification boundary

The new public Foundation-only MCP models were type-checked together using Swift 6 without substitute types; changed Swift sources passed syntax checks. Independent review identified and corrected the credential replacement, stale entry-point, foreground-preload, early-cancellation, rollback-reporting and duplicate-environment defects described above.

`HanlinMCPEmbeddingTests` contains ten focused native cases using the original isolated file stores/provider and controlled admission timing. They cover persisted/default/explicit-empty selection, foreign/deleted conversation acknowledgements, real read/write failures, stale package settings, disabled lifecycle, overlapping administration, early cancellation and duplicate identity/environment failures. These cases require their actual Apple execution; no native PASS is claimed by this source receipt.

The existing actual transport test in `RuntimeAutonomyV3Tests` changes only to acknowledge the now-throwing original configuration constructor; its transport, large-result, renderer and persistence assertions are preserved. The full native gate must also retain its original source/runtime binding.

### Resource/prompt source and execution boundary

The initial content unit added ten methods with nineteen expanded native cases
to `MCPResourcePromptTests`.
The tests call the original public SDK facade, original temporary metadata
stores/provider and real embedded MCP transport. Each server uses a unique
owned UUID under the actual Host package root, and original request/Worker
drain finishes before cleanup. The internal defaulted `serverFileLayout`
initializer seam only chooses the existing controller's path resolver;
production callers retain the original `fileLayout` default. Missing-layout
and cross-root cases exercise the unchanged original path/Host validation.

The suite covers capability-aware startup, full result metadata and opaque
pages, text/blob and prompt content, original typed errors, in-flight and
pre-admission task/user interruption, disabled/admission handling and stale
generation rejection. Its Apple execution is a separate coordinated gate:
source authoring or Linux syntax/fixture checks do not constitute native PASS.

### Cancellation before SDK request registration

The pinned client's `send` returns a request context before its nested task
registers that request. The original transport now witnesses that registration
and coordinates one request-local cancellation ticket. The ticket is armed
before `send`, with the outer task cancellation handler already installed.

Cancellation while registration is pending, or after registration but before
submission, records the intent and rejects the unsent frame through the pinned
SDK's original send-failure handler. That handler removes and resumes a pending
continuation only when it still owns it. Once the original Host submission has
begun, cancellation uses the original `cancelRequest` exactly once. The local
context is settled by that original client; delivery of its cancellation
notification waits for its own request's submission path so the notification
cannot arrive first. An admitted send failure is not treated as proof that no
bytes were delivered, and no request is replayed.

Once a context exists, the session joins it even if the owner has just been
interrupted. Active submission and cancellation delivery retain their own
ticket until they terminate. Original disconnect releases only that
connection's matching waiters and completes its original request/Worker drain.
The same internal helper serves tools and content; tool arguments, optional
strict capability checks, original parameter metadata and full result types
retain their original behavior. No dependency, Host, permission, registry or
public API is replaced.

Four additional native methods contain eight expanded cases. A non-suspending
test extension on the actual pinned `MCP.Client` creates the original context
and synchronously cancels the ticket before the SDK's nested actor task can
register. Further original-transport continuation gates cover cancellation
after registration, sibling/next-request isolation and disconnect waiter
drain. Gates are internal, per request and default to nil in production; they
do not supply another client or execution path. All nineteen initial cases
remain, giving fourteen methods and twenty-seven expanded cases, plus the
existing original tool/transport/store acceptance gate. Actual Apple
execution remains a separate coordinated requirement.

### Original Host submission ordering after observer interruption

The original Host can acknowledge a queued stdin operation before that job
enters the server's stdin queue. A failed or interrupted Swift observer is
therefore not a submission witness. The transport retains the exact original
stdin operation UUID. After an ambiguous admitted send it joins one existing
authenticated Host interruption request with the original owner reason, or
one cancellation request when no owner reason is present.

A required positive acknowledgement establishes controller cancellation,
a durable never-started record, or prior entry into the original stdin queue.
This is an ordering barrier, not proof that the full operation and output
journal have drained. A false acknowledgement requires one status read with
the same operation UUID, terminal state, completion time and matching original
result. No request is reposted and no additional polling loop is introduced.

Missing or malformed acknowledgement data, failed requests, HTTP 404,
timeouts and incomplete receipts remain unresolved. The original request cause
and confirmation cause are retained in a typed submission-ordering error,
with the exact operation UUID in the transport diagnostic. The matching
cancellation-notification waiter fails without sending an unordered frame.
Local SDK cancellation may already have settled; that does not imply remote
rollback or confirmed remote cancellation. This recovery affects only the
exact stdin operation and does not stop the shared server or cancel siblings.

The separate `mcp-cancellation-ordering.test.mjs` fixture controls actual
original Host stdout-file creation after its POST header and before stdin
entry. Its scheduling preload eventually calls each original filesystem
operation and observes actual authenticated routes, journal publication and
Worker stdin. Five Linux cases establish the old header-only ordering gap,
positive cancel/interruption barriers with unaffected sibling and next
requests, the false-acknowledgement terminal-receipt path, and an unknown
status with failed cancellation persistence. These original Host checks do
not execute the Swift client/transport. The existing fourteen native methods
and twenty-seven expanded cases remain unchanged and still require their
coordinated Apple execution.
