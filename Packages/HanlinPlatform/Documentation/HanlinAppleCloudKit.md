# Original CloudKit API for approved logical collections

## Ownership and current integration

This implementation extends HanlinScriptDeviceServices with Apple's original CloudKit objects and operations. It does not create a CloudKit container, migrate data, configure SwiftData, create a CKSyncEngine, or enqueue offline writes.

The source at base 3e1af93a72c00db3f942bd618ba497a4171e79ec contains the existing iCloud container identifier iCloud.com.itorah.chavrusachat in AI_HLY/AI_HLY.entitlements, HanlinMiniAppsApp/HanlinMiniApps.entitlements, and the widget entitlements. AI_HLY/Downstream/SDK/HanlinApplicationData.swift owns the original SwiftData ModelContainer: production uses cloudKitDatabase .automatic, while native acceptance uses .none. The original HanlinSystemServicesBroker currently offers CKContainer.default().accountStatus(). None of those files is modified here.

Entitlement source files are not evidence of a provisioned signed development host. No live CloudKit account, user record, production record, subscription, share, or zone has been mutated by these tests.

A host constructs HanlinAppleCloudService with existing CKContainer instances keyed by host-local aliases and an immutable list of HanlinAppleCloudCollection configurations. The collection configuration is not Codable and cannot be installed from model arguments. It binds an approved record type, zone and owner, field kinds, allowed comparisons and sorts, write permissions, database scopes, resource limits and explicit sharing permissions.

There is no built-in default collection. SwiftData CD_ record types and its internal CloudKit zones are rejected. A host must approve its own schema outside that managed store before exposing a collection. The global catalog/broker/SDK owners remain responsible for caller, workspace, operation and resource grants; these files do not register a second host authority.

## Implemented native surface

| Surface | Implementation and outcome |
| --- | --- |
| collections | Returns only configured logical collection metadata; no native account access. |
| status | Calls the host container's native accountStatus; does not request a permission prompt. |
| fetch | Original CKFetchRecordsOperation; approved record type/zone/fields; ordered per-record outcomes. |
| query | Original CKQuery/CKQueryOperation; typed approved filters and sorts; bounded page sizes and native cursors. |
| modify | Original CKModifyRecordsOperation; create/update/delete and partial receipts; .ifServerRecordUnchanged saves. |
| Asset upload | Mutation asset fields resolve call-local host resource handles and reuse HanlinAppleResourceAccess snapshots for CKAsset. |
| exportAsset | Fetches an approved CKAsset and writes through HanlinAppleResourceOutput to a new host-authorized destination; never overwrites. |
| prepareShare | Creates or retrieves the exact root record's CKShare in an approved private custom zone; returns native preparation receipts. |
| Sharing UI | A successful context supplies the original UICloudSharingController with private participant permissions; no invitations are sent automatically. |
| changes | One bounded native CKFetchRecordZoneChangesOperation page in an approved private/shared custom zone; separate opaque account-scoped change handles. |
| ensureZone | Observes or explicitly creates only the configured current-user private custom zone when the host granted zone creation and writes. |
| ensureSubscription / removeSubscription | Observes, installs or removes the fixed host-owned private record-type zone subscription; native silent notification, no arbitrary IDs or replacement of a different subscription. |

Record metadata contains logical collection ID, native record name, change tag and dates. Value payloads are tagged objects with kind/value; Int64 values remain integers, dates use ISO8601 in the canonical request decoder, bytes are base64, and references stay inside the configured zone. CKAsset outputs expose availability and byte count, not native filesystem URLs.

Private is the default scope. Public/shared require both an explicit request and a host allowlist entry. Shared collections require the exact owner of an accepted shared zone. Anonymous public reads follow CloudKit's native account policy; they never grant public writes or private/shared access.

## Query and account boundaries

Raw NSPredicate formats, key paths, selectors, expressions, native archives, record types and container identifiers are not accepted in requests. Approved field names and values become native predicate arguments. CKQuery securely copies its predicate with local evaluation disabled; the service submits that original query to CloudKit without enabling evaluation.

Query cursor handles are random, service-local capabilities, not serialized CKQueryOperation.Cursor objects. A handle is bound to the collection, database scope, observed account record identity and Apple's CKAccountChanged revision. It expires after 15 minutes, with at most 64 retained handles. A successful continuation consumes the previous handle. The query is sealed inside the native cursor; continuation requests cannot supply replacement filters or sorts. Fresh account status/identity is checked before and after reads. Account changes invalidate access to old cursors and suppress stale record data.

## Mutation and cancellation semantics

The entire typed request and host field/scope policy are validated before a CloudKit operation is submitted. Updates require the change tag observed by the caller. The original record is fetched, its type and zone are checked, the expected tag is compared, and only approved fields are patched. Unapproved native fields are preserved. .ifServerRecordUnchanged remains the server's final conflict authority.

Creates use a new CKRecord with the caller's stable record name and .ifServerRecordUnchanged. They do not silently replace an existing record. Update/delete targets must exist with the approved type and zone; an absent update is never converted into a create.

CloudKit does not offer conditional delete-by-change-tag. Delete requests explicitly reject expectedChangeTag and are documented as unconditional after native identity preflight.

Cancellation calls cancel() on the actual CKOperation. Before submission it throws CancellationError. Once a mutation has been submitted, the service waits for native terminal callbacks and returns saved/deleted acknowledgments even if cancellation or an overall error occurred. Missing or ambiguous acknowledgments remain unknown and require reconciliation. Per-record conflicts remain failed. There is no automatic mutation retry. Read failures may carry retryAfterSeconds and mayRetryRead; those are advisory metadata, not a retry loop.

Asset snapshots remain alive until native terminal completion. Export uses the existing coordinated snapshot and exclusive output commit, preserving a successful filesystem write if late cancellation arrives. Outputs and inputs still require the host's existing resource authorization.

The sharing grant authorizes the native record hierarchy, not a redacted result DTO. The root record cannot contain unapproved or unreadable fields. The host must own the approved hierarchy and its custom private zone. Public share permission remains none, and Apple's UI manages participant invitations and permissions only after an explicit host/user action. CKRecord is not an iCloud Drive file and no fake Drive Open action is produced.

## Zones, subscriptions and incremental change pages

Zone creation is a distinct host operation. Ordinary reads and mutations never create a missing zone. The collection must explicitly allow both zone creation and writes, use the current user's private custom zone, and already be permitted by the host's container/schema configuration. The API does not delete zones.

Subscriptions use only the collection's fixed host-configured subscriptionID. CKRecordZoneSubscription is supported in the private database, so public/shared collections cannot implicitly create a subscription. The native subscription is restricted to the approved record type and exact zone, with shouldSendContentAvailable and no user-visible alert or sound. An existing subscription is checked for matching native type, identifier, zone and record type before it is reported present or removed. It is never overwritten to repair a collision.

Control receipts distinguish observedPresent/observedAbsent from actual saved/deleted acknowledgments. If native cancellation or transport failure leaves a submitted change unresolved, the result remains unknown and requires native reconciliation. No successful mutation is invented from observed absence. No automatic write retry is introduced.

changes(_:) accepts a logical collection ID, explicitly permitted private/shared scope, a limit between 1 and 200 and an optional opaque changeToken. A nil token explicitly requests a native page from the beginning of that approved zone's history. The operation uses fetchAllChanges=false; it neither polls nor advances through extra pages automatically. Successful results contain only the collection's approved record type and readable fields. Deletion tombstones are filtered by both type and exact zone. A failed native record whose type is unavailable does not disclose its ID and prevents token advancement.

Native server change tokens remain inside the service. Their handles are separate from query cursors, bounded to 64 live entries, expire after 15 minutes and bind account identity/revision, collection and scope. Only a fully resolved page produces the next handle and consumes the old one. A partial page or expired server token requires explicit caller reconciliation/refresh; the service never resets tokens automatically, mirrors records or competes with the existing SwiftData owner.

The host retains its original push delivery and synchronization ownership. A silent notification can prompt that host to request an explicit change page; this component does not register a second push delegate, background monitor, CKSyncEngine, polling loop or pending-write store. The status surface reports native account state, while network failures and retry timing come from actual native receipts. It does not claim that path availability proves CloudKit server reachability or that it controls the host's synchronization queue.

## Host usage

Construct the collection only from a schema already approved by the embedding app, and pass the container already owned by that app:

    let service = try HanlinAppleCloudService(
        containers: ["host": existingAuthorizedContainer],
        collections: approvedCollections
    )

    let request = try HanlinAppleCloudRequest.decode(
        #"{"operation":"query","collectionID":"documents","filters":[{"field":"title","comparison":"beginsWith","value":{"kind":"string","value":"Trip"}}],"limit":50}"#
    )
    let result = try await service.execute(request)

The documents collection and title comparison above are illustrative host configuration; this change does not install that schema. If the host has not approved the collection/field/scope, execution rejects the request.

For a mutation with assets, the host resolves each handle to HanlinAppleResourceInput using its existing resource authority before passing authorizedAssets. For export, the host resolves a new output destination before calling exportAsset. The returned fileURL is a Swift host result to register as an artifact, not an unchecked agent path. For sharing, present makeSharingController() on the main actor only when prepareShare returns a native context with authoritative receipts.

For advanced operations, the same approved collection configuration supplies its fixed zone and optional subscriptionID. Native changes may be read from approved shared zones using the exact host-verified owner. Zone creation and silent subscription installation remain private/current-owner operations:

    let page = try await service.changes(
        HanlinAppleCloudChangesRequest(collectionID: "documents", limit: 50)
    )
    let zoneReceipt = try await service.ensureZone(collectionID: "documents")
    let subscriptionReceipt = try await service.ensureSubscription(collectionID: "documents")

These calls still require the embedding host's operation grants; constructing a service does not authorize an agent caller.

The global catalog owner registers HanlinAppleCapabilityCatalog.cloudOperations (five core operation descriptors) together with cloudHostOperations (six explicit host-native entrypoint descriptors). Both sets advertise requiresHostConfiguration and do not claim an installed agent, JavaScript, Expo, NativeScript or SDK handler. For export, outputResourceID in descriptor arguments must be resolved by that host to an authorized new output URL. A descriptor is not an alternate resource authority.

## Native component verification

Original Swift 6 sources compiled under Xcode 27.0 / iOS 27.0 for arm64 simulator. Core checkpoint evidence: 18 unique methods / 33 cases passed. The following control/change-feed gate adds seven unique methods / 13 cases, with one impacted receipt-reducer method rerun. The cumulative verified set is 25 unique methods / 46 cases, zero remaining failures/skips.

The first run passed 13 methods / 28 cases and exposed one test misuse of CKQuery's evaluation-disabled predicate. The repaired test independently evaluates the original trusted NSPredicate and inspects the native CKQuery's type/sorts without enabling a decoded predicate. The second focused run passed that method plus four new host-boundary tests. The previously passing 13 methods were not rerun.

Coverage includes Int64.max (above binary64 precision), Data/date/string/reference round trips, typed predicate literal handling, rejected raw authority/schema input, private/public separation, native CKRecord identity/field checks, native CKAsset metadata and real exclusive file export, cancellation without output, native CKShare private defaults and hidden-field rejection, actual CKAccountChanged notification handling, bounded cursor context checks, native error/rate-limit mapping, and partial receipt preservation after cancellation.

Evidence:
- Mac2 /Users/m1/builds/hanlin-completion-cloud-a88b616f/evidence/cloud-native-01.xcresult
- Mac2 /Users/m1/builds/hanlin-completion-cloud-a88b616f/evidence/cloud-host-02.xcresult
- Mac2 /Users/m1/builds/hanlin-completion-cloud-a88b616f/evidence/cloud-control-03.xcresult
- Native source manifests SOURCE-EXPECTED.json, SOURCE-EXPECTED-02.json and SOURCE-EXPECTED-03.json in that workspace.

This is original component verification. Actual live development-container CRUD/readback, server cursor pagination, batch partial failures from CloudKit, offline transport recovery, conflict with a concurrent server writer, share acceptance across accounts, signed cross-application access, native UI presentation and physical-device production acceptance remain NOT_RUN.

The third focused run (cloud-control-03) passed eight methods / 14 executions: seven new methods for configured zones, private silent subscriptions and explicit private/shared record-zone change feeds, plus the existing partial-receipt method whose offline outcome assertion was extended. It validates real CKRecordZone, CKRecordZoneSubscription and CKFetchRecordZoneChangesOperation objects, exact private/shared scope, one-page configuration, silent notifications, collision rejection, native operation cancellation, logical-collection/tombstone filtering, unresolved page boundaries and acknowledged versus unknown write receipts. The previous 17 unchanged core methods were not rerun. The original SwiftData synchronization engine stays with its existing owner. Global catalog registration and agent/SDK/Expo/NativeScript/UI adapters are coordinated integration work and are not claimed exposed by these files.

## Apple sources

- https://developer.apple.com/documentation/cloudkit/ckcontainer
- https://developer.apple.com/documentation/cloudkit/ckdatabase
- https://developer.apple.com/documentation/cloudkit/ckqueryoperation
- https://developer.apple.com/documentation/cloudkit/ckmodifyrecordsoperation
- https://developer.apple.com/documentation/cloudkit/ckshare
- https://developer.apple.com/documentation/uikit/uicloudsharingcontroller

- https://developer.apple.com/documentation/cloudkit/ckfetchrecordzonechangesoperation
- https://developer.apple.com/documentation/cloudkit/ckrecordzonesubscription
