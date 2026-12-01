# Original application CoreAI27 build profile

The optional `application-coreai27` profile builds the original application with
`AI_Hanlin` directly depending on `HanlinCoreAI`. The runtime uses the same
flattened `HanlinAgentCore` and `HanlinChatCore` modules, original engine, session,
and storage. The profile uses iOS27/macOS27 and pins Apple's `CoreAILM` product at
`https://github.com/apple/coreai-models`, revision
`d18e4ac0cd0f98ae086ad6d7294da8e14c7f235f`.

Ordinary generation retains its existing iOS27/macOS26 declaration and excludes
this optional dependency. The published Git `Package.swift` remains the default
graph. `Scripts/SDK/install.py` remains default-only; adding a profile field to a
consumer lock does not enable this application build profile.

## Create a private, recorded application source

Run the original helper from a clean checkout of the reviewed, committed source.
Its generator and helper must themselves match that commit. Use a full immutable
SHA and new destination/receipt paths whose existing parent directories are
separate from the canonical checkout.

```sh
profile_source_sha="$(git rev-parse HEAD)"
python3 Scripts/SDK/materialize_application_profile.py materialize \
  --source-sha "$profile_source_sha" \
  --profile application-coreai27 \
  --destination /absolute/private/hanlin-coreai27-source \
  --receipt /absolute/evidence/coreai27-profile.json
```

The helper performs a read-only admission before creating the private directory.
It verifies the canonical repository, exact HEAD/index, every tracked file's
content and Git mode, and extra files that would affect the original generator.
It does not trust `assume-unchanged` flags. Existing destinations, overlapping
paths, edited sources, unsupported profiles and mutable references are rejected.

It then obtains only the immutable local snapshot into an independent Git object
database, without a remote download or shared-object lifetime dependency. It runs
the original generator and `swift package dump-package`, verifies the graph and
official pin, and writes an external materialization receipt. The only managed
tracked differences are:

- `Package.swift`
- `docs/agent-sdk/unified-package-manifest.json`

The receipt binds the source SHA/tree, full committed-source inventory digest,
recipe input hashes, effective profile, original and derived output hashes, and
actual generation command. It is outside the checkout and is not a replacement
for the Git source identity. An interrupted attempt is retained for diagnosis;
the helper neither overwrites another checkout nor recursively cleans a failed
attempt.

The application profile requires the full original graph. Combining it with
`--products` is rejected, since the original project also consumes extension and
MiniApps products. It is not an alternative selected-product SDK installer.

## Read-only admission and original preparation

The check below validates exact receipt bytes, source identity and the two managed
outputs, then reruns the original generator's strict profile-aware `--check`.
A self-consistent edited manifest and edited receipt cannot replace canonical
generation. This reads source and may use Swift's normal manifest cache; it does
not resolve dependencies, compile application targets or run native tests.

```sh
python3 /absolute/private/hanlin-coreai27-source/Scripts/SDK/materialize_application_profile.py check \
  --source-sha "$profile_source_sha" \
  --root /absolute/private/hanlin-coreai27-source \
  --receipt /absolute/evidence/coreai27-profile.json
```

After the Apple queue owner admits the native job and its original prepared
dependencies, use the original application preparer from that derived checkout:

```sh
python3 /absolute/private/hanlin-coreai27-source/Scripts/CI/IntegrationValidation/run_cache_app_native.py \
  --phase prepare \
  --profile application-coreai27 \
  --source-sha "$profile_source_sha" \
  --profile-receipt /absolute/evidence/coreai27-profile.json \
  --derived /absolute/private/coreai27-DerivedData \
  --evidence /absolute/evidence/coreai27-native
```

Optional-profile admission runs before the runner creates its evidence folder,
captures source snapshots, creates `Config.xcconfig`, or invokes Xcode. The
original project check reads the derived root manifest and retains its existing
single local package reference to `.`. No direct CoreAI product is added to the
thin host. A project mismatch requires a reviewed source fix; it does not expand
the two-file generated-output allowance.

The optional prepare phase requires genuinely fresh, empty DerivedData, separate
from source and evidence. Its receipt records profile, source, external receipt
digest, derived output hashes, and a cache-input digest. This managed preparer
does not restore a compiled cache from another profile. Existing general GitHub
workflow cache keys do not expose this optional mode; a future workflow route
must explicitly carry the profile and generated graph digest before cache use.

Run the original `--phase test` only through the assigned Apple owner, with the
same profile, source SHA, external receipt, evidence and DerivedData arguments.
The runner compares their recorded identities before any native test or prior
descriptor move and retains the receipt digest through phase completion.

## Source and lock transitions

Normal default preparer invocations retain their existing interface. Optional
receipt/SHA arguments cannot silently apply to default mode.
The existing `--phase configure-simulator` command remains a default-only blank
configuration operation. It rejects optional profile, receipt and source-SHA
arguments before any configuration write. Preparation retains the original
atomic Config creation and canonical `--libffi-only` producer after the manifest
and project checks; both the Libffi lock and producer remain cache inputs.

The original source rules remain: prepare may update active package locks and
`Config.xcconfig`; test may not mutate source. Historical evidence locks do not
receive a resolver exception. The canonical generated provenance JSON is now
also a prepare/test input.

If resolution changes a tracked lock, review and commit that lock in the
canonical source under integration ownership, then materialize and prepare a new
profile at the new SHA. Do not commit the derived optional `Package.swift` as the
published default, change a receipt to match a new HEAD, or bypass the original
lock review gate. Other tracked changes similarly require an explicit source
revision. Native artifacts remain subject to their original preparation and
provenance requirements; this helper does not authorize new source exceptions.

## Evidence scope

Generator/profile/source admission and `dump-package` establish graph provenance.
They do not establish SDK compilation, model export/loading, actual inference,
cancellation, tool behavior, UI behavior, physical-device operation or release
acceptance. The preparer's existing four cache suites remain those original
suites. CoreAI component and original-app runtime cases require separate native
queue admission and their actual original tests.

## Canonical standalone dependency lock — 2026-12-01

The optional Packages/HanlinCoreAI/Package.resolved is the exact 16-pin output
of the original Xcode resolver, SHA256
466113493d4f055c20236309c83b8d674465c3a3cd983c182cf0444a9fab689e.
It is the first committed lock for this standalone optional package. The
existing HanlinAgentSDK, HanlinPlatform and default application locks are unchanged.
This file is not a resolved lock for the separate flattened optional application
profile; that combined application graph still requires its own actual resolution
and source-bound qualification.

The canonical review retains Apple's CoreAILM revision
d18e4ac0cd0f98ae086ad6d7294da8e14c7f235f, the original swift-ai-sdk revision,
Transformers 1.4.0, Jinja 2.5.2 and XGrammar 0.2.2. ZIPFoundation 0.9.21 is within the
existing Platform up-to-next-minor-from-0.9.19 constraint and is explicitly selected
only in this optional graph. Selected EventSource 1.6.1, argument-parser 1.8.2,
ASN1 1.7.6, Atomics 1.3.1, Collections 1.7.7, Crypto 4.5.2 and HuggingFace 1.0.1
differ from the upstream development lock; no previous pass is attributed to
those changed inputs. The actual pinned OpenTelemetry 2.6.0 manifest requires
Atomics from 1.3.1, so blindly restoring the upstream 1.3.0 selection is invalid.
The installed Swift 6.4 compiler selects the Transformers Swift 6.1 manifest,
whose exact yyjson requirement is 0.13.0 rather than the legacy manifest's 0.12.0.

All 16 actual prepared checkout revisions and manifest variants were inspected.
Dependency resolution and scheme discovery are preparation evidence, not native
runtime acceptance. The original 11-case standalone gate still requires actual
compilation, all 10 boundary cases, and licensed real-model streaming,
cancellation and resume with the original limits. Keep the exact source SHA,
this lock, model file hashes, native result IDs and measured resource evidence
together; a skipped real-model case cannot qualify the runtime.
