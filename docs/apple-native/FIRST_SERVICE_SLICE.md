# Unified Apple API: first executable service slice

The native source belongs to the existing HanlinScriptDeviceServices module. The
host invokes these services through its existing system/host brokers. No new
execution engine, handler registry, or business-service copy is introduced.

## Native interfaces

- EventKit: HanlinAppleCalendarService.execute(HanlinCalendarOperationRequest).
  All 24 existing operations retain their native implementation. The single
  request schema moved to HanlinCalendarOperationSchema.toolSchema(); the app's
  manage_calendar declaration must delegate to it.
- System: await HanlinAppleSystemService.information().
- Notifications: the existing HanlinAppleNotificationService actor now exposes
  authorizationStatus(), pending(), delivered(), and removeDelivered(ids:), in
  addition to requestAuthorization(), schedule(_:) and remove(ids:).
- Schedule wire conversion:
  HanlinAppleNotificationScheduleRequest.decode(json).notification.
  It validates input before scheduling or requesting system permission.

Stable operation IDs are calendar.<existing enum rawValue>, system.information,
and notifications.authorization_status/request_authorization/pending/delivered/
schedule/remove_pending/remove_delivered.

The host transport is apple.invoke with operationID, parameters and
schemaRevision=1. The native catalog describes service payloads. A host may add
a transport envelope; it must not change native parameter/result semantics.

## Catalog and generated artifacts

HanlinAppleCapabilityCatalog derives the EventKit entries from the actual enum
and the shared schema. Search is read-only and does not request permission.
Schema, implementation, host exposure, runtime availability, and test evidence
are separate fields. Swift/SDK source access is known; other consumer bindings
must be decorated by the host only after wiring those actual paths.

The catalog exports JSON, Markdown, and TypeScript operation maps through
json(), markdown(), and typeScriptDeclarations(). Those outputs all use the
same request and response schema values. Generated types contain no any escape.

This first source slice covers 32 implemented operations. It does not assert
completion of the six Apple waves, host bridges, all UI surfaces, or TestFlight.
Build, simulator, device and E2E statuses are intentionally NOT_RUN until the
coordinator records actual acceptance at the integrated source revision.

## Behavioral notes

- The caller chooses EventKit page size. The arbitrary 2000-record ceiling was
  removed from both schema and native validation; positive size, offset and the
  existing 200-item default remain. Pagination is still recommended.
- Notification repeating intervals of at least 60 seconds are an Apple API
  requirement. Negative, zero, nonfinite and contradictory trigger input is
  rejected before UNUserNotificationCenter constructs a trigger.
- Scheduling confirms acceptance by the OS, not actual future delivery.
- Snapshot triggerType preserves unsupported location/other producers without
  mislabeling them as immediate notifications.
- System battery and storage values are optional. Unknown values are never
  manufactured as zero.

## Validation obligations

HanlinAppleCapabilityCatalogTests covers native-operation/catalog drift,
exact schema operation IDs, unknown capability handling, conservative
availability/exposure, machine-readable export, generated TypeScript types,
caller-sized pagination, Unicode notification round trips, malformed values,
and system-enforced interval constraints. Source checks are separate from
running those Swift tests.

Apple API compilation, real notification read/schedule/cancel, EventKit
authorization/readback, cross-consumer parity, performance, native UI, and
release gates belong to the coordinator's Mac/integration lane.

## Authoritative references inspected

- https://developer.apple.com/documentation/usernotifications/untimeintervalnotificationtrigger
- https://developer.apple.com/documentation/usernotifications/unusernotificationcenter
- https://developer.apple.com/documentation/usernotifications/unnotificationsettings
- https://developer.apple.com/documentation/foundation/processinfo
- https://developer.apple.com/documentation/uikit/uidevice

The installed Xcode compiler remains the authority for platform acceptance.

## Contacts service extension

The Contacts slice adds 16 operations to the same catalog (48 total), with a
single HanlinAppleContactsService actor. It supports limited access, scoped
search/pagination and contact reads; creation/field patches/deletion; groups and
membership; containers; and vCard import/export. Stable IDs and committed state
are preserved. A failed post-commit readback returns a warning with committed=true.

The first Contacts field set includes personal/phonetic names, organization,
department/job, phone/email/URL labels, structured postal addresses, Gregorian
birthday and optional image data. Restricted contact notes, social/IM profiles,
alternate calendars and live ContactsUI selection remain explicit subsequent
coverage; this slice does not claim their completion.

Contact tests exercise malformed mutations before authorization, field-patch
preservation against actual CNMutableContact values, exact clearing and
cancellation before a service call. Native tests remain NOT_RUN until Mac
acceptance. The actual iPhoneOS27.0 SDK headers were read: Contacts enumeration
is implemented with the Swift-supported enumerateContacts API; the enumerator
alternatives are marked NS_SWIFT_UNAVAILABLE and were not used.

## Shared notification mutation acknowledgment

Schedule and removal wire results now use the same Codable HanlinAppleMutationReceipt as direct Swift. scheduleWithReceipt waits for the existing native schedule implementation and returns committed=true, meaning=acceptedBySystem; this confirms acceptance, not delivery. removePendingWithReceipt and removeDeliveredWithReceipt wrap the existing native removal methods and return committed=false, meaning=requested, because Apple exposes no completion callback. Callers may reconcile with pending/delivered reads. Contract tests cover roundtrip and reject contradictory acknowledgment claims. Native execution of these tests remains pending the coordinator-owned exact-source Mac gate.

## MapKit navigation slice

Six operations reuse one native MapKit service: search, nearby POIs, directions, ETA, installed public POI category discovery, and official unified Maps URLs. Search supports bounding regions, region priority, result types, inclusion/exclusion of all 84 public iPhoneOS27 POI categories. Directions preserve route alternatives, toll/highway preferences, departure/arrival hint, steps and optional full geometry. No caller result count or geometry cap is added. Native cancellation reaches the underlying MapKit request. Transit is ETA-only in MKDirections; official Maps links support transit and cycling navigation. Direct Swift and existing host broker consumers use searchNative/execute from this implementation. Maps URLs use the currently documented /place and /directions paths.

Not yet included: live autocomplete sessions, snapshots/Look Around, live turn-by-turn activity, address-filter granularity. Runtime network, UI and device validation remain NOT_RUN until coordinator receipts. Contract tests cover invalid coordinates and per-operation inputs, zoned timestamps, real SDK category discovery, cancellation and URL roundtrips; no mocked map response is counted as end-to-end evidence.

## Existing Core Location service expansion

Seven operations now share the existing HanlinAppleLocationService: observed authorization, permission, temporary full accuracy, current location, geocoding, reverse geocoding and native straight-line distance. CLServiceSession is owned per request and invalidated on completion/cancellation. Cached data is checked against current authorization and caller freshness/quality constraints. The wire defaults to a 30-second sample age (caller may choose any finite nonnegative value); no arbitrary timeout or result ceiling is added. Optional native speed/course/vertical accuracy values preserve unavailable state as absent. Existing geocoding/currentLocation entry points remain available, and all native geocode results replace the old prefix(32) truncation. Background streaming/monitoring and persistent geofences are still separate remaining scope. Contract and native nonnetwork distance/cancel tests added; execution remains pending exact-source coordinator verification.

## Native WeatherKit forecasts

Eight native operations provide current, hourly, daily, minute, alert, availability, attribution and aggregate forecasts. All explicit measurements convert through Foundation Measurement and carry unit identifiers; precipitation intensity is depth/hour rather than wind speed. Hourly/daily intervals are sent to native WeatherQuery APIs. Daily output includes day parts, altitude cloud layers, precipitation by type, snowfall bounds, visibility, sun/moon events and temperature occurrence times. Minute/alert unavailability remains absent with actual provider availability states. Original alert source/text/details URLs and Apple Weather marks/legal attribution are preserved. Native provider limits/entitlements/errors remain visible; no Hanlin quota or page-size ceiling is introduced.

Unit-conversion, payload and cancelled-before-provider tests were added, but have not yet run on this commit. Historical statistics, summaries, changes/trends and physical WeatherKit/network/UI acceptance remain outstanding. Existing SystemBroker weather facade must delegate here during integration.

## Export the actual native catalog

On the coordinator-owned Mac, run the HanlinAppleCatalogExporter executable product with --output DIRECTORY and optionally --source-revision FULL_SHA. It depends only on HanlinScriptDeviceServices and directly calls its production JSON, Markdown and TypeScript generators. It writes apple-capabilities.json, apple-capabilities.md, apple-capabilities.d.ts and, last, export-manifest.json. The optional suppliedSourceRevision is caller-provided provenance; exact checkout/build verification remains the coordinator receipt. Export success proves catalog generation, not native device execution or consumer exposure. Generated DTO aliases use local JSON Schema definitions and typed dictionary values.

## Live native capability observations

The shared async liveSnapshot API reads existing native service authorization snapshots without prompting or contacting network providers. runtimeObservation records observation time, actual permission/settings strings, host usage-description presence and facts that remain unknown. Static catalog operations remain immutable and the CLI exporter never calls liveSnapshot. Notification Center probes are skipped outside an app/extension bundle. EventKit authorization mapping and required entity scope are extracted from the existing implementation and reused by both the status operation and discovery; no independent permission implementation was added to the host broker. Consumer exposure and user/profile capability scope remain the host adapter responsibility. Live status is not a native execution or E2E receipt. New runtime snapshot/cancellation tests are pending the coordinator-owned native gate.
