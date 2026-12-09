# Original Kit 1742 dependency cohort — source preparation

## Change

This isolated Hanlin successor selects the already published original
TorahInspectorKit commit `1742ca3814f4722cc180c351c1e65ec54fd6b6fb` from
Hanlin source base `284b54803ab9708526cb19afcd5b89f36b72b141`. The canonical
`Packages/HanlinTorahTools/Package.swift` dependency changes from `fc4b0aca`
to `1742ca38`; the original generator produces the matching root
`Package.swift` and input provenance. The application lock's existing
TorahInspectorKit entry follows the exact same revision. All other lock fields,
generated source bytes and generated receipt fields are unchanged.

The original Kit implements per-note unlink visibility, Notes refresh/lifetime
corrections, exact source/section/segment identity and reader page-retry fixes.
The coupled original Anytype consumer is
`a6d0a26a54269dc7667a4b7f7d6b8c54c5138abd`, whose two Notes projections pass
the original `spaceReference?.canUnlink ?? true` into the Kit row capability.
Original legacy-local-note behavior and authoritative unlink validation stay
with their original owners. No replacement renderer, engine, corpus or store
is introduced.

The application lock change is a pinned source-cohort proposal. No package
resolution or complete consumer build has been performed for this new graph.

## Actually executed

`MANIFEST-GENERATION.json` is the unchanged result of job
`job_aba388c4d38c`, completed 2026-12-09 12:58:30 UTC, exit 0. The original
`Scripts/SDK/generate_manifest.py` is unchanged (SHA-256
`edf657f0ddf9db379a3a1ce82f8e19076a44d6c347bb4cd02da895cb7c4a4bd3`).
It performed **25 actual Swift dump-package evaluations**, retained all
**643 application source paths, 127 targets, 56 public products**, two local
package roots and four retained local package edges. The exact original
generated manifest differs only in the Kit revision; the receipt differs
only in the canonical manifest's input hash.

All manifest caches, module cache and scratch paths belonged to this isolated
lane. The retained manifest-only wrapper rejects commands other than
`swift package … dump-package`; it only passes standard installed
SwiftPM cache/scratch/config/security options. It does not substitute
package declarations or override generated values. No dependency fetch,
SDK/native producer, application compile, simulator or archive ran.

`KIT-SOURCE-READBACK.json` records a separate read at 12:54:46 UTC: all
**55 package/source/test/resource files, 617,912 bytes**, at the original
Mac2 frozen source path match the exact public Kit1742 Git blobs. The frozen
source and its old cache were not modified.

## Original evidence reused

`ORIGINAL-KIT-R9.json` and `ORIGINAL-KIT-R9.log` retain the exact
December 4 final page-retry observation: Swift child 0, terminal validator 0,
two methods / four cases. Both complete source and test hashes still match
the frozen files and public1742. The raw log hash is
`58832e3e85ea474c33f897b7b9a11ec0fd6142b96585ec4c6e960e821ac56ef6`.
Its literal diagnostic output and original time/toolchain remain intact.
This is reused original macOS component evidence, not a new run or new Hanlin
consumer acceptance. Earlier failed phases remain in the original Kit
repository and are not relabelled.

The original Anytype whole-file grammar receipt is retained separately.
Both fetched consumer bodies match their exact a6d Git blobs and the original
grammar receipt's hashes. Grammar parsing does not establish full target
typechecking, UI, storage authority or binary ABI compatibility. No old test
was repeated merely because this source cohort was prepared.

The complete earlier Kit component acceptance remains in task
[1221155239678734](https://app.asana.com/0/1219604672449660/1221155239678734)
and its original commits. This packet independently rebinds only the stated
R9 source/test/raw proof and the two consumer grammar inputs; it does not
claim to have rerun or re-audited every earlier method.

## Coherent activation remains required

The already admitted OTZ generation remains original Anytype
`917570b6e00a86235f62261ea31e4f0277f0a42d`, Hanlin284 and Kitfc4. Its accepted
Debug, Release-device and Release-simulator packages, cached distributions,
receipts and source pins were not changed. Anytype917's original tree does
not contain the later PinkhaAnyUI/Native modules. The newer a6d consumer cannot
be treated as a declaration-only swap over those accepted native binaries.

The original producer/integration owner must adopt this source together with
Kit1742 and the genuine a6d consumer changes on the current compatible producer
source, verify the complete source graph, produce and qualify affected original
artifacts, then perform original consumer typecheck and mounted readonly-note
acceptance. Existing native Expo or other artifacts may be reused only through
their original unchanged-input admission gates; this source record grants no
artifact qualification.

Full application typecheck, mounted note unlink visibility and current authority,
physical iPad/shared AppGroup, installed live corpus/T7 and release gates remain
**OPEN / NOT_RUN for this successor**. This commit is not installed in the
current TestFlight candidate and does not close the coherent-adoption task.

## Reproduction and ownership

Branch: `otz/kit1742-cohort-05536079` in `davidpovarsky/hanlin-ai`.

The exact command, controller, manifest-only wrapper, raw generator stdout,
stderr, command list and content hashes are retained here. To validate the
checked-in source later, use the original generator's `--check` mode in a
separate compatible environment; a check does not resolve dependencies or
grant native acceptance.

Actual worker: `/root/sdk_completion`, parent
`conv-05536079ea71494bb9862d9f36d2bbcd`; reporter
`agent-e7478202dac64d6baa1a736171cf07df`.
The current release/build owner retains the first-release pipeline and all
accepted SDK artifacts.
