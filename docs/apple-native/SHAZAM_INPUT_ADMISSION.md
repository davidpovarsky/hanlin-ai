# Original Shazam input admission

This family extends the existing seven ShazamKit operations with the original trusted `HanlinAppleMediaInputBudget`, call-local input ledger and bounded `HanlinAppleResourceAccess` snapshots. It does not add an engine, recognizer, file service, parser, permission store, model setup or catalog. The original result DTOs, custom identifiers, returned native metadata, explicit custom-versus-Apple catalog choice, signature slicing and matching cancellation remain in place.

## Wire and typed request policy

The existing public request `decode`/`validate` and service `execute` signatures forward to `.standard`. Required `inputBudget:` overloads allow the original trusted Swift Host to select a policy. The policy is not Codable and cannot be granted or enlarged through request JSON.

All raw Shazam requests use the shared aggregate-inline UTF-8 wire ceiling before allocating `Data` or parsing JSON. This applies even when an external audio resource exists: `match_audio` can combine that resource with `customCatalogBase64` inside JSON. Treating such a request as options-only would incorrectly reject a supported native operation. The family therefore always passes `externalInputs: false` to the shared public wire validator. The original outer generic Tool envelope remains a separate boundary for central integration.

Typed admission bounds already-owned text fields, encoded lengths, logical input count and the sum of encoded payloads before the original JSONEncoder runs. Exact serialized overhead is then checked using `.withoutEscapingSlashes`, and Foundation decodes actual Base64 bytes sequentially. Malformed or empty Base64 retains the existing family error. Request keys, explicit null rejection, one authorized audio source, original time/slice validation and unique reference identifiers remain strict.

Standard shared policy values are 64 MiB per inline input, 128 MiB aggregate inline data, 2 GiB per authorized file, 4 GiB total acquired input bytes, 64 input entries and 1 MiB metadata/JSON overhead. These are configurable trusted Host policy values, not native Apple format, signature or catalog limits. The policy and ledger are reused unchanged.

## Actual bytes and mixed inputs

Audio is one input, classified by its actual original resource kind: Base64 and caller-owned `Data` use the inline allowance; an authorized file uses the file allowance. Each signature, custom-catalog blob and reference signature is also an inline input. Repeated byte-identical reference signatures consume separate input slots and byte counts; distinct caller identifiers do not deduplicate their payloads.

Validation reserves the actual decoded non-audio bytes before an audio snapshot is copied. The original resource helper receives the remaining input-kind and aggregate byte allowance, so a mixed catalog/audio request cannot materialize an over-budget file before discovering its additional catalog cost. The service opens the completed call-owned snapshot to record its actual length before native media parsing. Its runtime ledger separately records each acquired input once; validation reservations are not another read or file grant.

Native signature and custom-catalog constructors receive data through the same bounded decoder. Matching carries only the existing input ledger values to the original native session owner, where the actual catalog input is charged against the already acquired signature or audio. There is one native matching operation, no replacement session registry and no additional capture or playback path. The original deadline and cancellation cleanup stay intact.

Input admission does not bound native signature generation time, decoded PCM/model/process memory, returned signature/catalog sizes, signature slice output count or server work already submitted by an explicit Apple-catalog operation. It does not undo allocations of an already-owned caller `Data` value. No network recognition is used in the focused fixtures below.

## Focused verification

The new suite checks policy-before-JSON ordering, raw UTF-8 limits, external audio plus inline catalog envelopes, exact metadata escaping and Hebrew text, padding-sensitive actual byte sums, repeated inputs and input counts, preserved malformed-Base64 errors, and rejection of serialized policy. It also verifies original public signatures and cancellation before an unissued resource.

Small generated local WAV fixtures exercise exact input-kind limits and native signature generation. A real original custom catalog and real matching exercise the exact combined audio/catalog allowance through both file and `Data` sources. Reducing that allowance by one byte must fail in the bounded resource read before native parsing. Native metadata and Hebrew custom identifiers are retained, source bytes are unchanged, and signature-plus-catalog matching also uses the exact sum. Fixture generation reuses the accepted original suite's native AVAudioFile/PCM technique in a newly created UUID directory.

The existing 25-case Shazam cohort and all prior Media/Resource receipts are retained without rerunning them. The results below apply to this new input-admission suite and its exact source.

## Verified source and results — 4 December 2026

The tested source is `62aaa9e5cc666c541902381aef728773e8fa487f`, tree `3034f1828103cbb460805c72bf3c9f21e673adfe`, based on `af474dbca48360e433db59ae5af415c5aca3c4de`. The delivery successor changes this document only; both production files and the new test file remain identical to the tested source. Portable Swift 6.4.3 parsing passed for those three Swift files.

Native job `job_45b501432512` ran from 12:22:39.371 to 12:23:23.680 UTC and exited 0. It compiled the complete original four-module closure: 213 production/resource files and this one new test file, without production-source exclusions or replacement dependencies. All 214 manifest hashes and the focused package hash were verified before and after execution. The original package's README exclusion remains unchanged; its absent staged README warning and the pre-existing SoundAnalysis weak-capture warning are preserved in the raw log.

| Acceptance scope | Actual result |
| --- | --- |
| New input-admission suite | 13 methods, 27 executions, 0 failures, 0 skips; planned and observed counts agree |
| Native signature from authorized file | 1,540,096 source bytes; exact 1,540,096-byte allowance; one input; native signature duration 7.999625205993652 seconds; original source unchanged |
| Native signature from caller-owned `Data` | 1,540,096 source bytes; exact 1,540,096-byte allowance; one input; native signature duration 7.999625205993652 seconds; original source unchanged |
| Native custom-catalog match from authorized file | 1,540,096 audio bytes plus 882 actual native catalog bytes; exact 1,540,978-byte allowance; two inputs; actual native match with original custom identifier and Hebrew title |
| Native custom-catalog match from caller-owned `Data` | 1,540,096 audio bytes plus 881 actual native catalog bytes; exact 1,540,977-byte allowance; two inputs; actual native match with original custom identifier and Hebrew title |
| Original forwarding entry points | Compiled and exercised; cancellation and passive discovery behavior preserved |
| iOS, App/Host/Tool/SDK/Expo/NativeScript runtime, physical-device and live Apple-catalog acceptance | Not run by this leaf |

The 882-byte and 881-byte catalog values are separate actual native serializations, not a fixed catalog-size claim. The mixed cases also exercised native signature information, custom-catalog information and signature-plus-catalog matching under the exact actual-byte sum. A one-byte-short combined allowance was rejected before native parsing, and the opposite audio input kind was rejected under its independently smaller allowance. Signature slicing and the earlier 25-case cohort were not rerun.

The native environment was Xcode 27.0 build 27A266a, Apple Swift 6.4 (`swiftlang-6.4.0.34.1`), macOS 27.0 build 26A428, arm64. The SwiftPM filter selected only `HanlinAppleShazamInputAdmissionTests`, with two compiler jobs in its own managed workspace/cache. No simulator, microphone, playback, model installation or network recognition was used. Both owned processes ended, the lease became terminal, and both owned locks were reacquired to verify closure.

The generated audio SHA256 was `024b74b0e85835f136628e916455363813c937b5771d2df920e44f15e998ed84`; the original bytes remained unchanged in all four positive native cases. The raw log SHA256 is `ffcf80744bc458f4c205ecabec2e97070412682664ba05e72ab1b2895f49bc4f`; the native test executable SHA256 is `14302d3d58f277d1e5589c0a81c6df547e91643545e4b9cc32a66d69e9abf497`. The compact native manifest SHA256 is `619a666a182ee46cfd012935d4e27611c416ed5206bc0b5c5e473950a274952e`; the GCP manifest also includes source paths and therefore has a different serialization hash, while every staged byte hash agrees.

Thirteen raw package, manifest, admission, start, result, log and closure artifacts were copied to the durable project evidence directory and every expanded file was independently SHA256-verified. The custody archive SHA256 is `0a672d389859097729c5a140694226ef556bf60088b69acd17df537ad98f9b88`; `NATIVE-CUSTODY-VERIFIED-01.json` has SHA256 `f1f74535fba6d4c35c4a82450cf733ef8e269673925d718cfedd2ed2f327ed61`. Evidence resides under `/mnt/development/projects/evidence/hanlin-completion-a88b616f/media/shazam-input-admission/`, with the original artifacts in `native-62aaa9e5/`.

The original response DTO tail, native media-item projection, matching cancellation/delegate/finish code, original Shazam test file, shared Media policy/ledger and ResourceAccess implementation remain unchanged. Central Tool/Broker wire admission is a separate root-owned integration step; it must use the aggregate-inline wire policy even when an authorized audio resource is present. No App, physical-device or live Apple-catalog success is inferred from these native local-fixture results.
