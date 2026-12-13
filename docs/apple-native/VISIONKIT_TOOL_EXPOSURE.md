# VisionKit Tool, Composer and original Host exposure

## Integrated source and native boundaries

The integration retains the original VisionKit SDK, exact Host/NativeApp leaf
621d7aa343940349d0f473803170abf191d07098 qualified at
a6eac7d8fe31810e2753874351e9dbf89b85ec5d, and the original shared capability
catalog. Root merge 11a08cbe728b8d0d766bbda275a57c86f753a7d2 preserves all nine
Host leaf blobs. Global descriptor registration and the original
visionkit-to-camera capability alias were installed at 0e630e901a40bf0c47abae670a4c653ff791af28.

The new shared SDK decoder is source
b6607e96b70ad02590c32f173347814cbf06d570. The original Tool and generic Broker
both use it. It checks the original 65,536-byte UTF-8 request budget before
creating Data or parsing JSON, accepts exactly the three original operation
identifiers, requires zero resources, rejects conflicting operation fields and
delegates document/live options to the original closed native decoders.
Capability reads accept no extra fields. Native defaults remain absent; no
serialized caller, presenter, grant, path or trusted policy is admitted.

The outer Tool envelope has the same 65,536-byte budget plus 4,096 bytes for its
header before the shared argument parser. The typed parameter limit is applied
again after Composer admission. The preexisting generic apple.invoke envelope
still uses its original shared parsing path; this change does not claim a new
universal outer-envelope limit. Its executeApple boundary applies the typed
VisionKit decoder before generic parameter decoding or any scanner operation.

## Installed behavior

apple_visionkit is registered through the original AppleNativeTool.Kind registry.
Its schema comes from the three original global VisionKit descriptors:

- visionkit.capabilities reads actual native hardware/scanner support,
  availability, camera authorization and supported recognition names. It never
  prompts for permission, presents a controller or starts capture.
- visionkit.scan_document and visionkit.scan_data validate original options and
  return an openAppRoute action for hanlin.apple.visionkit / scan.
- The continuation receipt explicitly records operationExecuted=false,
  cameraStarted=false, automaticRetryAllowed=false and
  continuationScope=nativeApplicationSession. Creating the receipt does not
  execute a capture.
- The existing original NativeApp registry and canonical provider registry each
  install the native scanner once on iOS with UIKit/VisionKit, excluding Catalyst.
  Other platforms do not advertise an installed VisionKit Host.
- The existing generic JSON Broker accepts capability inspection only. Even a
  valid, authorized scan request is rejected without the original visible
  NativeApp continuation. No presenter can be manufactured from a JSON request.

Installed capability exposure keeps scans available to the agent only as these
explicit continuations. It does not expose scan execution to Expo, NativeScript,
free-code, Node, TypeScript, Python or JSC. Capability inspection may use the
existing admitted native transport. Every installed exposure retains the
original Apple policy and canonical camera capability; catalog metadata is not
a grant and does not establish native runtime or physical-device acceptance.

The original NativeApp handles passive launch, explicit camera-permission
action, explicit scanner opening and separate live Start/Finish/Cancel controls.
Its typed broker uses the original Vision service, session and FileService.
Document capture and publication remain separate receipts, including partial
publication and post-commit authority withholding. See
VISIONKIT_HOST_CONTINUATION.md for these existing lifecycles and receipts.

## Composer and result presentation

Document controls cover images/PDF/both, JPEG/PNG and optional JPEG quality.
Live controls cover text/barcode/both, exact language and barcode names, native
text-content filter and recognition quality. All five native Boolean scanner
controls use From your message / On / Off, preserving absent native defaults
and explicit false. Text lists preserve case and ordered names; native closed
validation rejects duplicate/empty names and incompatible combinations. The original
configuration UI removes optional empty text. Each list therefore has an explicit
From your message / Use native defaults / Choose a list mode. Native defaults
remove any model-supplied override; choosing a list requires a nonempty visible
value. The optional native text filter also has an explicit native-default choice.
This restores absent native defaults without changing the shared Composer UI.

All candidate overrides are validated before the original request is updated.
Unchanged Composer defaults preserve every model-selected native option.
Passive capability reads do not inherit scan settings. Native availability
cards keep document support, live hardware support, live availability and
camera authorization separate and never add a capture action.

The original localization resource adds exactly 91 EN/HE keys: the 65-key
NativeApp handoff and 26 Tool/Composer strings. All prior 531 entries remain
byte-for-value unchanged, bringing the table to 622 keys. The original 531-key and 620-key tables
both passed their own native xcstringstool compile/readback. The two new clear-mode
labels require the 622-key successor's original-toolchain compilation/readback.

## Validation ledger

- Original native VisionKit source: 17 methods / 39 simulator executions PASS,
  exact source and custody documented in APPLE_VISIONKIT_20261204.md.
- Original integrated four-module production closure at frozen0e630: generic
  iOS27 arm64 build-for-testing PASS in job_a41cec9ccccf, 09:42:00–09:42:47 UTC
  on 4 December2026. This compiled the original production modules together and
  executed zero tests. Product SHA51c7e04ff296f1dc3671378204e3c67b18c456c4023654b0d9d3306bf2230ee8.
- Original 531-key xcstringstool compile/readback: PASS for all1,062 EN/HE values.
  This does not cover later keys. The c656620-key resource separately passed
  all1,240 values, receipt SHA33b9fcc48b23a64332b14f1dba51e5d4003ff03c4d570d88133ff3b498c78e66.
- Shared Host decoder:10 methods /38 actual native executions PASS at exactb660.
  Original job_2e2406c79e67 ran09:51:15–09:52:00 UTC, all206 source hashes unchanged,
  no old suite or simulator. Native log SHA13235581fd776ecbf114b7a611098b4be1c34886869a39cb990c2fdeefb28a95.
  Custody/lock-release handoff SHA f810f14c4dd351937651e9e30e664ca15b71cc2ba0c63d731960d79928571a2f.
- Original NativeApp/Host leaf:23 methods /38 planned original App executions.
- New Tool integration tests:15 methods /28 planned original App executions.
  They cover real original routes and schemas, absence of resource reads,
  explicit continuation receipts, native-option defaults/overrides, transactional
  rejection, actual original empty-text removal with explicit list/filter clearing,
  installed registries and generic Host/capability exposure.
- Combined new VisionKit App scope is38 methods /66 planned executions.
  These App tests remain NOT_RUN until the actual original full App gate.
  No replacement Host model or alternate App harness is used.
- Physical camera, permission UI, visible native presentation, real document/live
  capture, lifecycle acceptance on a physical device and release acceptance
  remain separate open gates. A simulator fixture or grammar check is not
  credited as any of those flows.

This source is composed only in the isolated completion branch. The original
shared App merger, UI owners and TestFlight release owner retain their existing
allocations; no active owner source or build is replaced.
