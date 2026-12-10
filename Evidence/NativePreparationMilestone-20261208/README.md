# Native preparation milestone — 8 December 2026

This packet records actual native preparation and the failures that still block runtime acceptance. The application candidate remains `85f65dcc13da3810dc8bd59d1b9fc8ecc9afd005`, with source tree `6b172faf59f1cf922cc68ddf1d0aab44dfdc97e8`. This publication changes evidence and exact evidence-routing entries only. It does not move the native checkout or inherit earlier test results.

## Accepted preparation

| Operation | Actual outcome | Evidence |
| --- | --- | --- |
| Whole-host source update | Source 85 was fetched and checked out; all 23,846 source files (741,727,678 bytes), Git tree/index and original protected receipts were verified. The controller and its observed processes closed. | [Root acceptance](../WholeHostSource85-20261208/ROOT-ACCEPTANCE.json), [native result](../WholeHostSource85-20261208/RESULT.json), [independent closure](../WholeHostSource85-20261208/INDEPENDENT-CLOSURE.json) |
| Original native-artifact installer | The original installer, source verifier and catalog inventory all exited 0. All 15 selected artifacts, 15 exact cache ZIPs, 16 catalog inputs and 36 slice identities were checked. | [Root acceptance](../WholeHostNativeArtifacts-20261208/ROOT-ACCEPTANCE.json), [native result](../WholeHostNativeArtifacts-20261208/Native/RESULT.json), [artifact custody](../WholeHostNativeArtifacts-20261208/Native/ARTIFACT-CUSTODY.json) |
| Source59 source staging | The exact 203-file producer package was staged and independently verified. This was source materialization, before native preparation, generation or compilation. | [Scope](../NativeSchemaQuota-20261208/ProducerStage01/SCOPE.json), [root acceptance](../NativeSchemaQuota-20261208/ProducerStage01/Authority/ROOT-STAGE-ACCEPTANCE.json), [publication index](../NativeSchemaQuota-20261208/ProducerStage01/PUBLICATION-INDEX.json) |
| Source59 preparation configuration | The owned configuration change preserved the original configuration and changed only the reviewed four fields. Preparation was authorized separately; this configuration operation did not run preparation. | [Root readback](../NativeSchemaQuota-20261208/PrepareConfig01/ROOT-READBACK.json), [actual configuration receipt](../NativeSchemaQuota-20261208/PrepareConfig01/Native/SOURCE-PREPARE-ACTIVATION01.json) |

The artifact install used the original Hanlin catalog and installer, including the reviewed Libffi framework classification fix. It introduced no second installer, component catalog, dependency resolver or native runtime. The 85 source files and previously accepted source receipts remained unchanged. The whole-owned-directory peak increase was 910,479,360 bytes within the 1.25 GiB allowance. Root readback verified process closure and the installed receipt after the owner review.

Artifact installation is not a successful whole-app resolve, compile, ABI consumer test, Shortcuts execution or signed distribution. Those gates remain separate.

## Failures retained with their actual scope

### Source59 prepare01: refused before preparation

The one original prepare01 invocation (`job_6f53ca3563ab`) stopped at its first resource predicate at 14:04:04 UTC. Its measured available-page estimate was **3,132,456,960 bytes**, below the original **4,294,967,296-byte** minimum, a shortfall of 1,162,510,336 bytes. Earlier configuration-operation samples are not substituted for this later measurement.

Only `ADMISSION-FIRST.json` was created in the phase directory. There was no second admission, guardian, preparation child, 112-object archive, generated project, compiler or test execution. The original failure has no phase `RESULT.json`; none was fabricated. The exact 203 source files, 80 original headers and external dependencies were verified unchanged. Both the controller and readback observer were absent at independent closure and root kernel readback. The owner released the unused 512 MiB future allowance.

See [first admission](../NativeSchemaQuota-20261208/PrepareAttempt01/Native/execution-prepare01/ADMISSION-FIRST.json), [actual terminal](../NativeSchemaQuota-20261208/PrepareAttempt01/Transport/TERMINAL.json), [closure](../NativeSchemaQuota-20261208/PrepareAttempt01/Native/prepare01-readback01/POST-REFUSAL-CLOSURE.json), and [root readback](../NativeSchemaQuota-20261208/PrepareAttempt01/ROOT-READBACK.json). No automatic retry or lower resource threshold is authorized by this packet.

### Lower19 readiness02: failed; owned recovery closed

The one readiness02 attempt (`job_3280551a1fe7`) failed when complete resource probes exceeded the original four-second limit. Diagnostic 004 captured the Apple Python stack in the owned device filesystem walk, at `posixpath.islink`. The incomplete captures for 005/006 do not establish their underlying cause, and this observation does not explain all earlier failures.

The original guardian did not issue shutdown after its identity observation failed. The separately reviewed original owned recovery then shut down the exact owned device `F240BF28-7B1A-45F1-9388-4D3065E2E15B`. Recovery exited 0; independent closure and root readback found all recorded 18 PIDs and 12 process groups absent, with that device shut down. No product was installed or tested. The failed readiness remains failed.

See [actual phase result](../Lower19Readiness02-20261208/Phase/RESULT.json), [diagnostic 004](../Lower19Readiness02-20261208/Phase/PROBE-DIAGNOSTIC-004.json), [owned recovery](../Lower19Readiness02-20261208/Cleanup/RESULT.json), [independent closure](../Lower19Readiness02-20261208/EXISTING-DEVICE-READINESS02-INDEPENDENT-CLOSURE.json), and [root readback](../Lower19Readiness02-20261208/ROOT-READBACK.json). The retained truncated transport response is explicitly not used as a complete result.

## Acceptance still open

| Gate | Status at this publication |
| --- | --- |
| Whole-host dependency resolution and native consumer build on 85 | NOT_RUN |
| Lower19 native interactive cases (15 methods / 19 cases) | NOT_RUN |
| Share11 native cases (9 methods / 11 cases) | NOT_RUN |
| Source59 schema/quota producer cases (34 methods / 59 cases) | NOT_RUN |
| Shortcuts → interactive Share or Snippet → exact result → following Shortcuts action | NOT_RUN |
| Physical iPhone/iPad, additional SDK host, language/RTL/accessibility and recovery acceptance | Not established by this packet |
| Signing, export, Apple validation and TestFlight availability | Not performed by this packet |

Earlier RC/source-integrity tests, older builds and source-level checks are not counted as tests of this combined candidate.

## Evidence custody and publication

[MANIFEST.json](MANIFEST.json) records exact repository-relative payload paths, lengths and SHA-256 values. [COPY-CUSTODY.json](COPY-CUSTODY.json) preserves the initial 178-file transfer, and [REFUSAL-COPY-CUSTODY.json](REFUSAL-COPY-CUSTODY.json) adds the actual preparation refusal and root readback. Original source manifests and their scope statements are retained within each packet.

The source-update packet publishes compact raw evidence and a clearly identified compact custody projection. Its full 7,633,162-byte source-custody document and full native raw archive remain on the owned Mac. The attempted full archive bridge reported `agent_offline` across the existing host-account boundary; this is recorded in [FULL-RAW-ARCHIVE-TRANSFER.json](../WholeHostSource85-20261208/FULL-RAW-ARCHIVE-TRANSFER.json). No successful full transfer or encrypted archival is implied.

The artifact packet explicitly omits the two 3,743,503-byte index stdout files from this compact publication; both exact originals remain on the owned Mac. All 15 installed artifacts and their ZIP cache remain protected there. No unique native product, failed attempt or foreign worktree was deleted for this publication.
