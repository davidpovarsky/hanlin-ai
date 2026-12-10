# Original Libffi installer repair: source and acceptance evidence

The clean Hanlin source tracks Libffi's Info.plist and four headers but does not track its two native libraries. The original installer treated that directory as unmanaged and refused replacement. The retained original Mac verifier and baseline protocol test show that failure.

## Integrated source

Source commit [3b3b4358a4bc13dfca10b4cb228082f414bc5a40](https://github.com/davidpovarsky/hanlin-ai/commit/3b3b4358a4bc13dfca10b4cb228082f414bc5a40) was reviewed independently by root and the Share agent, then cherry-picked with provenance as [85f65dcc13da3810dc8bd59d1b9fc8ecc9afd005](https://github.com/davidpovarsky/hanlin-ai/commit/85f65dcc13da3810dc8bd59d1b9fc8ecc9afd005). Both exact source blobs match the tested candidate. Only Scripts/SDK/native_artifacts.py and its existing test file changed.

The narrow Libffi branch accepts only the complete pristine Git-tracked subtree, checks tracked bytes, modes, files and directories against the already verified published archive, rejects dirty, missing, additional and symlinked entries, then uses the original backup, rename, rollback and receipt mechanism. Other unmanaged targets retain their original refusal. Catalog inputs, release identities, public installer commands, SDK API and dependency locks are unchanged.

## Actual results

| Gate | Observed result |
| --- | --- |
| Original Mac source verifier | Failed because the native library is missing; retained |
| Original installer baseline | One method ERROR at unmanaged-directory refusal; retained |
| Candidate focused protocol suite | Nine methods passed, zero failures/errors/skips; 17 observed subtests plus four direct methods = 21 leaf executions |
| Genuine published Libffi archive | Original checksum/extraction/slice verification passed for 52,120 bytes and both original native slices |
| Original candidate CLI in disposable GCP Git fixture | install, verify-source and inventory passed; all 23 tracked fixture files preserved; only Libffi installed and other 14 targets correctly reported missing |
| Integration source routing | Original automatic push planner passed for 531956a to 85f65dc, selecting ci_router; no native execution |
| Publication | Source and integration branches pushed normally and remote heads read back |

Raw evidence is copied byte-for-byte under Raw. RAW-CONTENTS.json is its original source manifest. Review contains independent root and peer reviews; Publication contains actual source push, integration planner and push receipts. ROOT-INTAKE.json binds this publication to the frozen evidence and source bytes.

Raw/FACTS.json and Raw/README.md describe the earlier evidence collection point, including sourceCommitPending=true and the unchanged Mac47b3 source. Those original bytes are preserved; Publication contains the later successful commits and push receipts.

## Remaining gates

This evidence qualifies the original installer correction under the tested Git/ZIP protocol cases and one real published archive on Linux. It does not qualify Mac S2, all 15 native artifacts, Swift package resolution, Apple compilation, simulator execution, physical-device acceptance, or release. The original single-writer contract remains; no new cross-process lock or crash transaction is claimed. The Mac source update and original S2 installation are separate admitted phases. Historical source47b3 receipts remain immutable.
