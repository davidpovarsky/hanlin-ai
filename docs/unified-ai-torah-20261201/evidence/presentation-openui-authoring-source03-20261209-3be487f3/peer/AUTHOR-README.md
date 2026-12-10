# Original OpenUI authoring contract — final source 03

## Review scope and result

This is the source and portable-check handoff for the original Node authoring implementation on c45647429f16ad77da8a307c3bd3cd4af4678040. Publication still requires the independent Source peer and Root review. No commit, push, shared integration-worktree change, Mac call or native allocation is part of this packet.

The public OpenUI descriptor and native Share implementation already exist. The original authoring validator nevertheless required a widget engine/source format for every native presentation. The actual original-source baseline rejected a valid OpenUI declaration. This change connects that existing declaration to the original authoring and package-copy path.

Only two original files are authored:

- AI_HLY/Downstream/RuntimeCore/Node/Host/miniapp-authoring.mjs
- AI_HLY/Downstream/RuntimeCore/Node/Host/Tests/miniapp-authoring.test.mjs

Current source SHA256: 3df2eabc8a3dfca2e422b5bed491c21482af36ede02d3cf826d7a151b790c08e, 102,252 bytes.
Current test SHA256: 2bdcd4613f3b24926ed28106f5c33bcb0ca71d07de883b51909bee02b467fc1a, 53,432 bytes.
Complete c456 diff: candidate-source03/PRODUCT.patch, SHA a9ae4457a7b8f52e3a6657af687955c1e95e04b102c991cb19394471ec62348b.

## Contract and implementation

OpenUI declarations use contentType=openUI, exactly one appIntent entrypoint, a contained normalized relative source path, a positive exact integer profileVersion, and nonempty profileID/resultStateKey values within the original 256 UTF-8-byte/control-character contract. Engine, sourceFormat, actions and input remain widget-only fields. The original UTF-8 program is copied verbatim; its interpretation, installed profile/version/capability resolution and rendering remain native responsibilities.

The existing native-presentation copier now protects its actual output destinations when it copies OpenUI files. The retained-source writer returns its existing destination together with unchanged source hashes. The sole caller passes that path and the existing later authoring/validation receipt paths to the copier. Existing generated outputs are discovered through their actual filesystem state. No separate output-name registry or compiler is added.

The guard rejects protected-path overlap, non-directory ancestors, symlinks, nonregular destinations and differing existing regular-file bytes. Only ENOENT means absence. Identical regular files are preserved without rewriting. The final original NativeScript resource-copy pass receives the same optional pre-write hook when OpenUI is present, so that pass cannot undo the earlier protection. Legacy callers keep their default behavior.

Source03 adds just one comparison correction to source02. HanlinArchivePolicy.swift SHA57b142d4770a8f8916d3d651f1a727a0ae55254cc05a082db12e1c5d22f30ba2 already uses canonical composition and en_US_POSIX lowercase for archive collision identity (174–197 and359–382). The new private comparison applies NFC plus locale-independent lowercase only to the protected-path overlap operands. It does not change inside()/child(), actual filesystem paths, source spellings, profile/result keys, writers, lstat checks or resource-copy behavior. All three actual protected names are ASCII.

This is deterministic portable policy enforcement, not an actual Apple filesystem test or a claim about every filesystem's Unicode equivalence.

## Preservation

Source03's single inverse restores the entire source02 body. Its ten inverses restore source01. Source01's two inverses restore the complete c456 original: 13 groups in total. The complete original 38,723-byte test prefix, source01's 47,058-byte prefix and source02's 51,582-byte prefix are preserved exactly.

All 27 original methods remain unchanged. Source01 added four methods, source02 added four, and source03 adds two; the final file has 37 authored methods. These counts are source inventory, not a full-suite result.

The post-run custody record df3ef7af verifies all 304 materialized tracked inputs. Exactly the two owned paths differ; 302 inputs remain byte/mode exact. It verifies HEAD, empty index, complete diff, all reversal stages, test prefixes, frozen driver hashes and raw result/log joins. No third product path changed.

## Actual test record

The original Node file harness was used with method selection. Each invocation retained the same 120-second child deadline and five-second TERM/KILL drains. Current source03 had no timeout, signal, test failure or remaining fixture.

| Current run | Selected scope | Reported methods | Outcome | Duration |
|---|---|---:|---|---:|
| successor03-alias01 | Four protected-file/directory aliases | 1 | PASS | 25.154 s |
| successor03-reference02 | Canonical protected paths and two ordinary mixed-case sibling controls | 2 | PASS | 41.573 s |
| successor03-positive03 | Existing OpenUI build/revalidation and identical-resource/sibling positives | 2 | PASS | 35.515 s |

Five reported methods passed on the final source. The two new methods contain six authored scenarios; those are not six reported Node tests. Current PIDs/PGIDs3716221,3716571 and3718859 were each absent twice after return and in the final readback. All new tmp directories were empty. This is known-process closure, not an all-descendant assertion.

History remains separate and immutable:

- Original baseline: zero PASS / one FAIL, rejecting the valid OpenUI descriptor.
- Source01 candidate01: overall 120-second timeout, with five completed methods and one cancelled method. Two continuation runs each completed one remaining method. The seven unique completed methods do not turn the timed-out invocation into PASS. Source01 was rejected after the copy-collision review.
- Source02: six selected methods passed in four natural invocations, including the original ScriptWidget retention case, generated/retained/future-path refusals, final-resource refusal and identical/sibling positives. Source02 was then held for the portable path-identity edge. Those six results remain source02 evidence.
- Source03: five selected methods passed in the three runs above. Canonical protected-path and directly affected positive cases were rechecked. Unchanged long schema/profile/path groups and unaffected widget cases were not replayed.

Prior results are not relabeled as executions of final bytes. The full 37-method file was not run. No old collision or case-alias path was executed as a reproduction.

The candidate01 timed-out fixture remains at its original own tmp path. Its recorded lstat/file inventory is preserved; symlinks were not recursively followed. All tmp directories are excluded from immutable evidence copies, and no cleanup/reclamation claim is made.

## Boundaries

The original fixture used the supplied actual TypeScript5.9.3 override and Node24.22.0. This does not qualify the declared installed TypeScript6.0.3/Node24.5.0 environment. The borrowed compiler bytes remained exact and were not copied, chmodded or otherwise changed.

The positive NativeScript path uses the original synthetic SDK/compiler fixture. Expo descriptor validation ran; an actual Metro Expo build did not. Native profile availability/capabilities, native program limits, Swift compilation, Mac/device rendering, Snippet/TSX support and native parity remain NOT_RUN or outside scope. No renderer, catalog, public declaration, Share runtime, generator, new export or dependency was added.

The earlier NFC-source-path question was resolved without changing public source paths: native Swift String equality treats canonical equivalents as equal. Comparison normalization here is limited to protected output identity and is a separate concern.

Root owns final integration and original catalog/reachability/CI actions. Source owns the independent review of this exact frozen cut.
