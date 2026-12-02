# External AI Bridge — implementation contract v1

Owner: new Hanlin × iTorah PRO-03. Task: https://app.asana.com/0/0/1221075810967698
Conversation: conv-80005acccef14dd4b3fda5d735ec00a1.
Base: f2e6b256ae7b94a0da938f30bd2998d1003fe71c, existing Wave 2 source.
This additive branch is not a release candidate or a transfer of existing release ownership.

## Ownership

- Root: new Packages/HanlinExternalBridge core, package manifest, integration contract.
- gateway: Services/HanlinExternalGateway, real HTTP/security tests.
- native_readiness: new HanlinExternalBridgeUI sources and UI tests after core interface handoff.
- requirements: protocol/platform verification, OAuth/Keychain, independent core security review and integration guide.
- PRO-01 retains conversation identity/history and presentation contract.
- PRO-02 retains Torah domain catalogs and Notebook/Pinkha/Maktabah host adapters.
- Existing release owners retain final applications, signing, pins and release admission.

## Invocation contract

The bridge wraps the existing HanlinHostIntegration, HanlinHostCatalog and
HanlinHostDispatcher. The host's original dispatcher instance is injected.
The bridge does not implement domain tools or a grant store, does not change
HanlinConversationNamespace and does not import ChatGPT transcripts.

An externally enabled session is a narrow local opt-in bound to original
app/account/workspace/space, scene, generation, document, catalog revision and
device. Selected text requires explicit local opt-in. Writes require explicit
local external-write permission plus the original host's live consent/atomic
mutation and receipt authority.

Remote clients never create a native execution context. The host issues it.
Backgrounding revokes the live route before any asynchronous transport cleanup.
Resume requires a newly issued host session and freshly validated current context/generation. Uncertain writes are
retained as metadata and are never automatically replayed.

## Native status interface

HanlinBridgeConnectionSnapshot is the single renderable state:
phase, leaseExpiresAt, host app/device labels, actual client names, allowed tool
metadata, selection/write opt-ins, safe error code and metadata-only audit.
hasLiveLease(at:) is false after expiry even if a UI update did not arrive.
The strip is visible only with a current authenticated connected/busy lease.
Settings remain available independently. No UI action constitutes host consent.

## Evidence and release

Native package, HTTP protocol, app integration, physical iPad, real ChatGPT,
signed entitlement and TestFlight evidence are distinct gates.
No connected physical iPad was found at initial preflight. Installed Notebook
and Pinkha profiles do not yet grant the common shared group. These findings do
not block independent source implementation; they keep device/release gates open.
