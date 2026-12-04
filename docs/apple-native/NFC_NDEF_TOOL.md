# NFC NDEF: original Tool and Host continuation

## Original implementation

The apple_nfc Tool uses the existing Core NFC service and the original NFC
NativeApp. The only shared request binding is
HanlinSystemServicesBroker.nfcRequest(operationID:parametersJSON:inputCount:).
The Tool helper serializes its already bounded parameter object and calls that
binding. It creates no NFC reader, permission store, file authority or parser.

The Tool has three native operation IDs: nfc.capabilities, nfc.read_ndef and
nfc.write_ndef. Their schemas come from the original capability descriptors.
Descriptors must be composed by the original catalog owner; this leaf never
injects a private fallback catalog or bypasses registered-operation admission.

The native request remains strict about operation-specific fields, canonical
Base64 records, message and record limits, finite timeouts and unknown authority
fields. The Tool outer envelope allows only operationID and parameters. It
checks UTF-8 bytes against the original 262,144-byte native request budget plus
4,096 bytes of envelope overhead before creating Data or parsing JSON.
The shared Host decoder applies the original, tighter native request bound.

## Interactive operations

Read/write returns requiresInteractiveSession with operationExecuted,
sessionBegan and writeSubmitted all false. requiresExplicitAction is true and
automaticRetryAllowed is false. Exactly one original openAppRoute action carries
the immutable validated requestJSON to hanlin.apple.nfc / ndef. Tag payloads
remain data; the Tool does not interpret or open a URL from a tag.

The original NativeApp reviews the request and requires an explicit Scan/Write
button. Its original NativeAppSession, visible foreground presentation and
immutable Host context own admission. Rendering or opening a continuation never
starts a scan. On platforms without the original iOS Core NFC presentation,
continuation creation throws unsupportedPlatform.

The generic JSON Host refuses nfc.read_ndef and nfc.write_ndef with the explicit
original-visible-NativeApp requirement. It does not fabricate presentation
authority even if the JSON caller has an NFC capability. Interactive native
execution exists only in the typed broker extension, with mandatory original
HanlinAppleNFCPresentation and current-session checks.

## Passive discovery and rich results

The generic Host admits nfc.capabilities through the shared strict decoder,
calls the original passive nfcCapabilities method on its required actor and
rechecks original authority before returning the original DTO.

The rich card displays six original facts: platform support, native reader
availability, configured usage description, required visible action, whether app
access was verified and the maximum native session duration. The native service
does not claim entitlement verification. Availability has no scan/write action
and makes no claim about a tag or a granted permission. The complete native
response remains available through the existing result store.

The installed Host catalog projection maps this family to apple_nfc. Passive
capabilities retain the existing permitted consumers. Read/write are exposed
only as an Agent continuation on a supported presentation platform; generic
Expo/NativeScript/free-code callers do not acquire a headless reader.

## Localization

The existing AppleNativeLocalizable.xcstrings receives 81 additive EN/HE keys:
71 from the separately reviewed original NativeApp and ten Tool strings.
All 745 existing entries and top-level metadata are preserved exactly as JSON
values. The total is 826 keys. Existing RuntimeL10n.appleNative renders both
surfaces. The canonical mini-app descriptor's native localized values remain in
the original module.

## Verification and remaining integration

The new HanlinAppleNFCToolIntegrationTests suite contains eight methods and
21 planned executions. These are AUTHORED_NOT_RUN until the original App gate
runs them against the composed source. Cases cover exact read/write routes and
false-effect receipts, forbidden input/authority fields, multibyte preparse
overflow, shared binary-preserving binding, truthful passive facts, actual
catalog-derived schemas, generic-Host interactive rejection and passive native
availability. Tests require the original catalog composition; they never install
test-only descriptors or claim physical NFC behavior.

Source review checks exact existing Tool/Broker preimages and whole-file inverse
equality. Grammar validation is a source syntax check, not an App build or test.
The original 25-method/86-execution iOS Simulator service evidence is retained
at native source 7ad11a65005c8a8f14b0778a26bd70c1573fe973 and is not replayed.
The NativeApp's 34 methods / 79 planned App executions also remain unrun.

The retained original PRO03 owner must apply the additive catalog, capability
metadata/projection and native index/provider bindings, and qualify the actual
signed host usage description and NFC entitlement. The review-only proposal is
in nfc-nativeapp/OWNER-ADDITIVE-PROPOSAL-01.diff, with exact original preimages.
No global file, entitlement or project membership is changed by this Tool leaf.

Actual original App compilation, integrated NativeApp/Tool tests, physical
iPhone/tag read/write, device UI/accessibility and the full SDK/release gates are
separate. No TestFlight or complete feature acceptance is inferred from source
publication or syntax checks.

Canonical source/evidence:
 /mnt/development/projects/evidence/hanlin-completion-a88b616f/nfc-tool/
