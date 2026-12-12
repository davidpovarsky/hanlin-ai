# Original Torah declarations before Host preparation

This leaf exposes the existing schema owner's declaration metadata through:

```swift
public enum HanlinTorahToolSchema {
    public static func declaration(
        for operation: HanlinTorahOperation
    ) throws -> HanlinHostTool
}
```

The implementation calls the original `HanlinTorahToolDefinition(operation:)`.
That definition continues to own the `torah.shared` logical identity, descriptor
revision 2, original aliases, bilingual metadata, original input JSON, portable
schema, approval metadata and read-only or atomic-revision write guarantee.
The original definition and schema data/metadata bodies are unchanged.

The declaration requires no Host session, provider registry, credentials, native
writer, executor or authority callback. It does not register a tool or authorize
a provider request, model request or native effect. The existing contributor
still controls its live catalog and execution through the real Host authority,
provider capabilities, exact source/lifetime checks, original dispatcher,
effective consent and native insertion anchor.

The API is available for the original H preparation/refresh migration to select
the real shared-Torah declaration before schema and route metadata are frozen.
This leaf does not implement that migration, remove legacy aliases, change
descriptor revisions, or alter an Application configuration or consumer.
The original duplicate-alias refusal remains intact.

## Source and scope

Parent: `6f1bd7c78a28053fb540edc9068ad02d0d6db56f`.
Parent tree: `45b7103e6429c25eb706424239f0d260a6c480a6`.

The original schema is Git blob
`ef9892904b27259766a68b3bc9d9ae7d4eae0643`, 5,966 bytes, SHA-256
`38ffee4715602ff30e8fc0bd1613d5f14c3f68fb1e3dac36d6de24a9eb33dfdb`.

Only the existing schema file, a new focused test file and this documentation
are authored here. The package manifest, original contributor, original
authority and original thirteen test methods and fixtures are unchanged.
The H-owned preparation, API manager, canonical authority, composer, profile,
Host and tool-catalog paths are outside this leaf.

## Focused cases

Two methods are authored in the existing `HanlinTorahToolsTests` target:

- Obtain declarations before constructing the existing domain fixture, then
  compare every route, descriptor, write guarantee and original schema byte
  against the original contributor's admitted catalog. Catalog enumeration must
  invoke neither source reads, search execution nor native writes.
- Keep unsupported search/native-write routes absent despite their available
  declarations, retain refusal of a missing original quote writer, and refuse
  catalog/execution after original authority revocation without provider work.

These use the existing explicitly synthetic domain-boundary fixture. They are
not production credentials, a native editor, a physical corpus, a model session,
or evidence of the complete Notebook Application path.

Compilation and both new test methods are **NOT_RUN**. No Mac or CI operation
is performed by this leaf. Source inspection is not runtime acceptance; the
original H migration and actual affected validation remain separate.
