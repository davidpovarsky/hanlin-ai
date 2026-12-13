# Contacts native snapshot transfer

The original 658573ae native component compilation failed before tests because the CNContact fetched from the actor-owned CNContactStore was returned as a sending result while still connected to that actor's isolation region. The failed original receipt remains authoritative and preserved.

The public contactForNativePresentation signature and original store are unchanged. The exact verified native contact is copied immutably and encoded with Apple's NSSecureCoding implementation inside the store actor. Sendable Data forms the value boundary. A nonisolated decoder returns a newly owned native CNContact as a sending result. This does not declare CNContact Sendable, expose a general caller-controlled decoder, create a second contact store, or serialize authorization.

Cancellation and current native authorization are checked again after encoding. Exact identifier and required-key validation before the transfer remain intact, and the existing presentation initializer validates the decoded object again. There are no store mutations or implicit access prompts.

The existing 8-method/15-execution component suite retains all original assertions. Its native snapshot case additionally crosses an actual actor boundary using an in-memory CNMutableContact fixture, then checks immutable native type, exact identifier, fetched keys and independence from subsequent mutation. App lifecycle and live-device acceptance remain separate.

Validation is recorded in the task evidence; this source note alone is not a native pass.

The native key-descriptor factory explicitly returns a sending array. The installed iOS27/Swift6 SDK typecheck accepted this exact factory body; native descriptors are created for the consuming actor instead of inheriting an unspecified MainActor return region. Gate05 preserved the actual prior consumer diagnostic and zero executed tests. No key list or fetch requirement was changed.
