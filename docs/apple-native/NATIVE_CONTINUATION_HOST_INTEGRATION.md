# Original Apple native Host integration

This integration extends the existing AppleNativeTool, HanlinSystemServicesBroker,
NativeApp module index, canonical MiniApp registry and HanlinLocalization bundle.
It does not create a second tool registry, permission authority or capture engine.

## Original execution and navigation

- NativeToolRegistry already enumerates AppleNativeTool.Kind.allCases. The new
  screenCapture case therefore registers through that original path.
- screen_capture operations dispatch through the original broker with the
  immutable caller context and the original native ScreenCapture service.
  A serialized session ID cannot issue ownership. Typed input attachments are
  not accepted by this family.
- A builtin request_selection validates the closed native request and returns
  an original openAppRoute action. Its structured response explicitly says
  operationExecuted=false and continuationScope=nativeApplicationSession.
  The visible native application owns its own original session; the agent
  context is never copied with UI authority enabled.
- music.request_authorization follows the same truthful navigation contract.
  The route has no payload. The native Music screen reads passive authorization
  status on open and requests permission only from its explicit user action.
- Contacts, Music and ScreenCapture are registered in both original native app indexes.
  Existing Alarm, Photos, Translation and other registrations are preserved.
- The Screen broker retains its original FileService output lease. A committed
  capture/recording remains a receipt if a later stop, naming or artifact
  registration fails. Such a response is reported as incomplete, never success
  and never automatic authorization to repeat the capture.
- Screen phase/output labels, controls and new Music access labels use the
  original SDK resource bundle through RuntimeL10n.appleNative. The new
  AppleNativeLocalizable table now has 314 English/Hebrew entries and preserves
  the original RuntimeLocalizable fallback. No locale store is added.

## Verification and its limits

On 2026-12-04 at 05:24:08 UTC, original Apple tools on Mac2 completed:

- Swift syntax parsing of 24 exact source files against iPhoneOS27.
- xcstringstool compilation of all 288 entries in each language, with every
  compiled English and Hebrew key/value compared to the source catalog.

Receipt: native-continuations/UI-SYNTAX-LOCALIZATION-RESULT.json.
Source manifest SHA256:
f207834d3b9abd6f80a9933f1f897d9bfbfd47687a2c46e9607efc8445ad99a6.

At source1590, five original App integration methods (11 cases) cover both original
registries, builtin continuations without permission/capture, seven forged or
invalid input forms, native partial output states and unpublished file receipts.
These tests and original App typechecking are NOT_RUN by this component check.
The tests are AI_HLYTests/HanlinAppleNativeContinuationTests.swift.

Separately accepted source receipts remain separate:

- Music native access state and original passive service: 8 methods/45 cases,
  local91319b4 / publicce6aba60.
- Screen native gate: 49 previous cases retained without replay; 2 affected new
  cases passed and actual iPhoneOS27 compilation passed, public4e0259f6.
- Root input/Composer boundary: 10 methods/25 cases, locald7957a2.
- Cloud Int64 boundary: 7 methods/23 cases plus real JavaScript round trips for
  7 Swift-emitted boundary values and both original TypeScript compilers with
  17 consumed negative assertions, local3370dd3 / public615d547a.

These results do not establish whole-App compilation, rendered UI, physical
screen capture, a live Music account, or TestFlight acceptance. The existing
FINAL04/PRO03 App and SDK producer queue retains sole ownership of those gates.
New original SDK symbols and resources must be included in the next coherent
producer/consumer tuple; an older binary framework is not sufficient evidence.

## Contacts and canonical transport successor

Source d5bf17d528af74700aec94f64b9b08f287abc993 includes the original Contacts
presentation leaf7632 (public97b45b7d), Cloud formatter/schema leafc486, original
Screen receipt transport a20c, Files capability projection a2eb and the bounded
FaceGroup process guard1c2b. FaceGroup remains a native leaf without global
catalog or Host exposure.

The Contacts builtin projects the original typed HanlinContactOperationResult.
Only exact contact records with authorized/limited status receive a contact
route; groups and containers have distinct row identities and cannot borrow
contact actions. Limited access offers the original empty-payload access route.
The actual native viewer refetches through the same Contacts service and Host
authority, preserves immutable contact snapshots, and invalidates them when the
session, foreground state or store changes. Opening does not request permission.
The explicit native button and Apple's real limited-access picker own that UI.

The current App continuation suite is six methods/fifteen planned cases.
The new four-case contact projection test includes contact/group/container ID
collisions and denied/notDetermined states. It remains NOT_RUN together with
the original full App gate. The Contacts leaf adds eight native methods/fifteen
planned cases and twelve App methods, also NOT_RUN at this checkpoint.
The 26 added English/Hebrew strings have not yet passed xcstringstool; the
05:24 receipt above applies only to its exact earlier 288-entry catalog.

Cloud and Screen now share an explicit transport adapter at declared
HanlinJSONValue fields, using the original value codec and original DTOs.
Ordinary native receipts are not replaced by tagged Codable storage envelopes.
Cloud timestamps use native Foundation calendar precision and the original
temporal parser, preserving legacy ISO inputs. Earlier real native metadata
passes did not establish wire compatibility: the independent source28be wire
gate exposed three fixture failures and TypeScript failures; a subsequent
production formatter test exposed lost .125-second precision. Those failures
are retained. Sourcec486 corrects both; its focused Cloud/Screen gate is ready,
not run: twelve methods/twenty-nine planned executions, including the original
production formatter, four date fractions and generated Screen receipt metadata.

The original Mac2 queue is retained: AgentCore7089, then Presentationecdb22,
with the original ready-App priority. A foreign Notebook archive caused the
original queue preentry rejection; Mac1 has the original Markdown endurance
test. No competing full App, SDK producer, simulator, Archive or TestFlight job
was launched. The new SDK symbols/resources and actual native wire projection
require the original producer and App consumer to adopt one coherent source
tuple before product acceptance. Source publication is not that acceptance.
