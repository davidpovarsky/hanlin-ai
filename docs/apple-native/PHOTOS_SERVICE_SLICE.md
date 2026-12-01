# PhotoKit shared native service — delivery slice

## Implemented native surface

HanlinApplePhotosService in the existing HanlinScriptDeviceServices target owns PhotoKit business. The typed operation enum and capability catalog expose 22 operations:

- Authorization status and explicit read/write or add-only authorization.
- Asset queries and metadata: type/subtype/source, dates, dimensions, duration, favorite/hidden state, burst membership, location, editing capabilities and available OS27 extended metadata.
- User/smart album queries, optional exact native counts and native editing permissions.
- Original/edited/RAW/Live Photo resource discovery, rendered JPEG/PNG, native image bytes and exact resource reads.
- Asset creation from image/video/paired resources, metadata updates, explicit original-content reversion and deletion.
- Album creation/rename/deletion, membership addition/removal and complete-snapshot reordering.
- Securely serialized native change tokens and persistent insert/update/delete history for assets, albums and collection lists.

Generated schemas, TypeScript types and Markdown describe the exact DTOs. Implementation, actual host/profile exposure and executed tests remain separate facts.

## Host boundary and large resources

The execute(_:inputs:progress:) entry point accepts existing HanlinAppleResourceInput values. The canonical decoder's externalInputCount validates the request before adapters resolve attachments. Raw paths are never a wire parameter.

The host owns profile policy, existing grants, artifact storage and UI. Creation resources and authorized inputs match by index. Sources use the existing coordinated immutable snapshot helper; PhotoKit shouldMoveFile remains false.

The streamResource(_:networkAccessAllowed:progress:receive:) helper sends native chunks to a caller's authorized sink without buffering a complete video/RAW resource. The JSON read_resource operation returns actual bytes. Hosts can materialize large artifacts through the same streaming implementation. The sink owns incomplete-artifact cleanup after failure/cancellation.

## Selection and filtering

Omitting both query.assetIDs and query.albumIDs searches the OS-granted library. Supplying either applies the union of the explicit selections. An explicit empty selection matches nothing; it never broadens an application-owned empty grant.

Filters compose with AND; media/source selections use OR within each set. All requested subtype bits must be present. Date bounds are inclusive RFC3339 timestamps with an explicit timezone. Caller sorting uses exact identifier bytes as a stable tie-breaker. Offset and limit are caller-controlled; omitted limit returns the complete match. Total count, offset, truncation and inaccessible native selection IDs remain explicit.

Resource references include asset revision, one-based native resource index, type, content type and filename. Reads compare them with the current native resource. Stale references fail instead of silently selecting another resource.

## Authorization and cancellation

Read/write, limited and add-only access remain distinct. Reads never prompt. Explicit authorization requires the host application and the matching NSPhotoLibraryUsageDescription or NSPhotoLibraryAddUsageDescription. Add-only creation cannot read back an asset or add it to an existing album. Limited access does not imply all assets/albums. Live metadata reports both native authorization levels and both usage-description facts without requiring both keys for every request.

Image/resource operations own and cancel their actual native request IDs. Exactly-once continuation state covers cancellation before ID assignment, synchronous callbacks and late callbacks. A public resource sink receives owned chunk bytes because Apple's callback buffer lifetime ends with the callback.

Mutations preflight inputs and native edit capabilities before PhotoKit's atomic change block. Cancellation before admission prevents changes. Apple exposes no cancellation API after admission; the service awaits the real callback and returns the actual committed receipt, with a cancellation warning when necessary. It never throws generic cancellation after a confirmed commit that could cause duplicate writes.

History resumes from the last enumerated token, never a newer currentChangeToken that could skip concurrent changes. Expired/invalid tokens surface errors and require an explicit rescan.

## Original widget integration

ScriptWidgetRuntimePhotos delegates native metadata, images and permission requests to this service. It retains original selected-source storage/CAS, manifest checks, execution identity, callback queue, read-only timeline/live-activity snapshots and scope revalidation.

Removed photo-specific ceilings on selection counts, candidates, results, cache bytes and fixed image/query deadlines. Existing session cancellation now cancels the underlying native request. Preview dimensions remain presentation defaults; the typed image API accepts caller dimensions. Cross-service original session quotas are an immediate separate follow-up in that original file.

## Verification and remaining acceptance

Source diff validation has run. Native compile/test receipts must be attached to the exact integrated SHA by the parent build owner.

Authored package checks cover invalid/null/unknown fields, paired-resource input counts, empty scope, large caller pagination, nonfinite values and native-ID cancellation races. Hosted PhotoKit acceptance requires the actual app identity, native read/write OS authorization and a disposable simulator library; its fixture owns only UUID-named assets/album. Permission failures are not skipped or counted as mutation success.

Folder organization, content-adjustment editing pipelines, video playback objects, PhotosUI presentation, change callbacks through the existing agent ingress, image/HDR fidelity variants and real device/iCloud tests remain approved work. They are not cataloged as executable in this slice.

## Apple sources

- https://developer.apple.com/documentation/photos/phphotolibrary
- https://developer.apple.com/documentation/photos/phasset
- https://developer.apple.com/documentation/photos/phassetresourcemanager
- https://developer.apple.com/documentation/photos/phassetcreationrequest
- https://developer.apple.com/documentation/photos/phassetcollectionchangerequest
- https://developer.apple.com/documentation/photos/phpersistentchange

Source also follows installed Xcode27 public Photos headers, including public resource dataSize and OS27 extended metadata. No private KVC file-size/URL access is used.
