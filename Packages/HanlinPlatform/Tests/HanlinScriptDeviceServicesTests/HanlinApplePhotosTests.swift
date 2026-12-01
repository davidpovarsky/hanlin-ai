import Foundation
import Testing
@testable import HanlinScriptDeviceServices

@Suite("PhotoKit native contracts")
struct HanlinApplePhotosTests {
    @Test(arguments: [
        #"{"operation":"image","assetID":"a","imageOptions":null}"#,
        #"{"operation":"image","assetID":"a","imageOptions":{"width":16}}"#,
        #"{"operation":"image","assetID":"a","imageOptions":{"width":16,"height":0}}"#,
        #"{"operation":"image","assetID":"a","imageOptions":{"compressionQuality":1.1}}"#,
        #"{"operation":"image","assetID":"a","imageOptions":{"format":"png","compressionQuality":0.8}}"#,
        #"{"operation":"image_data","assetID":"a","imageOptions":{"width":16,"height":16}}"#,
        #"{"operation":"image","assetID":"a","imageOptions":{"crop":{"x":0.9,"y":0,"width":0.2,"height":1},"width":16,"height":16}}"#,
        #"{"operation":"image","assetID":"a","imageOptions":{"targetHDRHeadroom":0.5}}"#,
        #"{"operation":"query_assets","query":{"assetIDs":null}}"#,
        #"{"operation":"query_assets","query":{"assetIDs":["a","a"]}}"#,
        #"{"operation":"query_assets","query":{"limit":0}}"#,
        #"{"operation":"query_assets","query":{"offset":-1}}"#,
        #"{"operation":"query_assets","query":{"minimumDuration":4,"maximumDuration":2}}"#,
        #"{"operation":"query_assets","query":{"creationStart":"2026-12-02T00:00:00Z","creationEnd":"2026-12-01T00:00:00Z"}}"#,
        #"{"operation":"query_assets","query":{"creationStart":"2026-12-01"}}"#,
        #"{"operation":"query_assets","query":{"sort":[{"key":"creationDate","ascending":true,"extra":1}]}}"#,
        #"{"operation":"update_assets","assetIDs":["a"],"fields":{}}"#,
        #"{"operation":"update_assets","assetIDs":["a"],"fields":{"location":null}}"#,
        #"{"operation":"update_assets","assetIDs":["a"],"fields":{"favorite":null}}"#,
        #"{"operation":"update_assets","assetIDs":["a"],"fields":{"rating":6}}"#,
        #"{"operation":"update_assets","assetIDs":["a"],"fields":{"caption":"x","clearFields":["caption"]}}"#,
        #"{"operation":"update_assets","assetIDs":["a"],"fields":{"keywordsToAdd":["x"],"keywordsToRemove":["x"]}}"#,
        #"{"operation":"update_assets","assetIDs":["a"],"fields":{"originalResourceChoice":"raw"}}"#,
        #"{"operation":"update_assets","assetIDs":["a"],"fields":{"location":{"latitude":91,"longitude":0}}}"#,
        #"{"operation":"delete_assets","assetIDs":[]}"#,
        #"{"operation":"reorder_album","albumID":"a"}"#,
        #"{"operation":"create_album","title":""}"#,
        #"{"operation":"create_asset","resources":[{"type":1}],"inputsBase64":[]}"#,
        #"{"operation":"create_asset","resources":[{"type":1,"filename":"../photo.jpg"}],"inputsBase64":["eA=="]}"#,
        #"{"operation":"create_asset","resources":[{"type":1}],"inputsBase64":["eA=="],"albumID":"a","accessLevel":"addOnly"}"#,
        #"{"operation":"read_resource","resource":{"assetID":"a","index":0,"assetRevision":1,"type":1,"contentType":"public.jpeg"}}"#,
        #"{"operation":"changes","changeTokenBase64":"not base64"}"#,
        #"{"operation":"authorization_status","assetID":"a"}"#
    ])
    func rejectsInvalidIntentBeforeNativeAccess(_ json: String) {
        #expect(throws: (any Error).self) { try HanlinPhotosOperationRequest.decode(json) }
    }

    @Test func selectionAndPaginationRetainCallerScopeWithoutProductCaps() throws {
        let request = try HanlinPhotosOperationRequest.decode(
            #"{"operation":"query_assets","query":{"assetIDs":[],"albumIDs":[],"limit":1000001,"offset":1000001,"includeAllBurstAssets":true}}"#)
        #expect(request.query?.assetIDs == [])
        #expect(request.query?.albumIDs == [])
        #expect(request.query?.limit == 1_000_001)
        #expect(request.query?.offset == 1_000_001)
        let all = try HanlinPhotosOperationRequest.decode(#"{"operation":"query_assets"}"#)
        #expect(all.query == nil)
    }

    @Test func exactInputCountIsValidatedBeforeResolvingAuthorizedFiles() throws {
        let json = #"{"operation":"create_asset","resources":[{"type":1},{"type":9}]}"#
        #expect(throws: (any Error).self) { try HanlinPhotosOperationRequest.decode(json, externalInputCount: 1) }
        let value = try HanlinPhotosOperationRequest.decode(json, externalInputCount: 2)
        #expect(value.resources?.count == 2)
        #expect(throws: (any Error).self) {
            try HanlinPhotosOperationRequest.decode(
                #"{"operation":"create_asset","resources":[{"type":1}],"inputsBase64":["eA=="]}"#, externalInputCount: 1)
        }
        #expect(throws: (any Error).self) {
            try HanlinPhotosOperationRequest.decode(#"{"operation":"authorization_status"}"#, externalInputCount: 1)
        }
    }

    @Test func directSDKRejectsIrrelevantFieldsAndNonfiniteValues() {
        var request = HanlinPhotosOperationRequest(operation: .deleteAssets)
        request.assetIDs = ["a"]; request.title = "ignored"
        #expect(throws: (any Error).self) { try request.validate() }
        var options = HanlinPhotosImageOptions(); options.compressionQuality = .nan
        #expect(throws: (any Error).self) { try options.validate() }
    }

    #if canImport(Photos)
    @Test func cancellationBeforeNativeIDStillCancelsInstalledRequestExactlyOnce() async {
        let pending = HanlinPhotosPending<Int>(), counter = PhotoKitTestCounter()
        pending.cancel()
        do {
            let _: Int = try await withCheckedThrowingContinuation { continuation in pending.install(continuation) }
            Issue.record("Cancelled native request returned a value")
        } catch { #expect(error is CancellationError) }
        pending.installNativeCancellation { counter.increment() }
        pending.finish(.success(42)); pending.cancel()
        #expect(counter.value == 1)
    }

    @Test func synchronousNativeCompletionBeforeIDDoesNotCancelCompletedRequest() async throws {
        let pending = HanlinPhotosPending<Int>(), counter = PhotoKitTestCounter()
        pending.finish(.success(42))
        let value: Int = try await withCheckedThrowingContinuation { continuation in pending.install(continuation) }
        pending.installNativeCancellation { counter.increment() }; pending.cancel()
        #expect(value == 42)
        #expect(counter.value == 0)
    }
    #endif
}

private final class PhotoKitTestCounter: @unchecked Sendable {
    private let lock = NSLock(); private var count = 0
    var value: Int { lock.withLock { count } }
    func increment() { lock.withLock { count += 1 } }
}
