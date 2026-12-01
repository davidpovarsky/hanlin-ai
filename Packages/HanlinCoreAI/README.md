# Hanlin Core AI adapter

This optional product runs original Apple Core AI language model exports through the
existing Hanlin SDK engine. It requires iOS 27 or macOS 27. The shared
HanlinAgentSDK/HanlinPlatform products retain their existing platform minimums and
do not acquire a CoreAILM dependency.

The dependency owner pins Apple's original
[coreai-models](https://github.com/apple/coreai-models/tree/d18e4ac0cd0f98ae086ad6d7294da8e14c7f235f)
at d18e4ac0cd0f98ae086ad6d7294da8e14c7f235f. Its product is CoreAILM; its
Swift module is CoreAILanguageModels.

## SDK use

Import the optional runtime along with the existing SDK:

    import HanlinCoreAI
    import HanlinAgentCore
    import HanlinChatCore

    let configuration = HanlinCoreAIProvider.configuration(
        modelID: "my-local-model",
        resourcesURL: exportedResources,
        temperature: 0.2,
        maxTokens: 128
    )
    let engine = try await HanlinCoreAIProvider.makeEngine(configuration: configuration)
    let events = try await engine.stream(
        messages: [.init(role: .user, text: "Hello")],
        baseSystemPrompt: nil,
        tools: [],
        prepareStep: { HanlinAISDKStepPreparation(activeToolAliases: []) }
    )
    for try await event in events {
        // Consume the same typed events as other Hanlin providers.
    }

Use the engine with the original HanlinAgentSession for persisted conversations,
host authorization, delegation and tools. Cancel the consuming task to stop a
generation through the original engine/native cancellation chain. There is no
network fallback or separate conversation store.

## Export and resource contract

Supply the complete resource directory from the original Apple exporter, or its
main .aimodel/.aimodelc asset with accessible sibling resources. A nonempty
weights file alone is insufficient. The original Apple LanguageModelBundle
parser and validateModelAssets() validate the export. An embedded tokenizer is
required so the runtime does not download a tokenizer during local generation.

Resource paths and nested symbolic links must stay inside the selected export.
The SDK's portable resourcesDirectory(for:) and resourceURL(for:in:) helpers
check path boundaries; those helpers alone do not validate model weights.
makeEngine performs upstream asset validation and real eager loading.

The adapter accepts text and only the native tool calls supported by the loaded
model. Set supportsToolUse: true explicitly when selecting such a model; the
factory checks its real native capability. All tool calls still pass through the
existing Hanlin schema, numeric input, approval and execution gates. Unsupported
reasoning output, nondefault top-p, vision input, structured response schemas and
incremental tool argument events are not advertised or silently converted.
The original Apple System provider keeps its existing model identity and text-only
factory.

## Original application integration

HanlinCoreAIModelCatalogAdapter.importAndRegister copies a complete export into
the original LocalModels/CoreAI directory, loads/validates it, atomically publishes
the directory and registers one original AllModels row. Cancellation and errors
remove only the import's unpublished or newly published uncommitted files. Saved
models use stable UUID-based identities; existing catalog positions are retained.

PRO-01 owns the original model-import UI and should invoke this method with a
folder security scope. The original primary chat, delegated child factory,
MiniApp assistant and conversation metadata paths select this adapter without
resolving cloud credentials. A host without this optional product receives an
explicit unavailable error.

The compatibility CoreAILanguageModelProvider delegates to the same factory and
engine, retaining at most one idle engine handle. Its callback can stop generation;
unload() drops that handle without changing an already active call's ownership.

## Acceptance

HanlinCoreAIProviderTests covers configuration/native injection, missing export
metadata, path boundaries, unsupported settings and cancelled loading.
HanlinCoreAIRealModelTests requires HANLIN_COREAI_MODEL_DIR pointing to an
admitted, licensed export and exercises actual shared-engine streaming,
cancellation and subsequent generation. Fixture-free execution does not establish
native inference acceptance.

The original app tests are HanlinCoreAIModelCatalogTests and
HanlinCoreAIOriginalAppTests in AppleLocalProvidersTests.swift. The latter uses
a real export to exercise import, the actual primary APIManager route without API
keys/HTTP, and compatibility callback stop. Primary profile settings also have an
actual plain-text transport assertion in ProductionProviderConformanceTests.

Keep source/revision/license, weights/export hashes, exact source/dependency locks,
toolchain, native command and raw results with the run. The initial source delivery
is unexecuted until the integration owner supplies the optional package manifest
and admits the native job.
