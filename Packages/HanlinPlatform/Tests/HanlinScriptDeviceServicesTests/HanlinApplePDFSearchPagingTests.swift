import Foundation
import Testing
@testable import HanlinScriptDeviceServices
#if canImport(PDFKit) && canImport(CoreText) && canImport(ImageIO)
@preconcurrency import PDFKit
import CoreGraphics
import CoreText
#endif

@Suite("Apple PDF native search continuation")
struct HanlinApplePDFSearchPagingTests {
    @Test
    func searchAcceptsNonnegativeMatchOffsetsAndCatalogExposesThem() throws {
        for offset in [0, 1, Int.max] {
            let request = try HanlinPDFOperationRequest.decode(
                "{\"operation\":\"search\",\"inputsBase64\":[\"AA==\"],\"query\":\"Needle\",\"limit\":2,\"offset\":\(offset)}")
            #expect(request.offset == offset)
        }
        for json in [
            #"{"operation":"search","inputsBase64":["AA=="],"query":"Needle","offset":-1}"#,
            #"{"operation":"search","inputsBase64":["AA=="],"query":"Needle","offset":null}"#,
            #"{"operation":"search","inputsBase64":["AA=="],"query":"Needle","offset":1.5}"#,
            #"{"operation":"highlight_text","inputsBase64":["AA=="],"query":"Needle","offset":1}"#
        ] {
            #expect(throws: (any Error).self) { try HanlinPDFOperationRequest.decode(json) }
        }
        let descriptor = try #require(HanlinAppleCapabilityCatalog.descriptor(for: "pdf.search"))
        let schema = try #require(try JSONSerialization.jsonObject(with: Data(descriptor.requestSchemaJSON.utf8)) as? [String: Any])
        let properties = try #require(schema["properties"] as? [String: Any])
        let offset = try #require(properties["offset"] as? [String: Any])
        #expect(offset["type"] as? String == "integer")
        #expect(offset["minimum"] as? Int == 0)
        #expect(Set(properties.keys) == HanlinPDFOperation.search.requestKeys)
    }

    #if canImport(PDFKit) && canImport(CoreText) && canImport(ImageIO)
    @Test(arguments: [1, 2, 4])
    func consecutiveWindowsPreserveEveryNativeMatchAndGeometry(limit: Int) async throws {
        let source = try Self.textPDF()
        let expected = try Self.nativeMatches(source)
        #expect(expected.count == 10)
        #expect(Set(expected).count == 10)
        #expect(expected.flatMap(\.locations).allSatisfy { $0.bounds.width > 0 && $0.bounds.height > 0 })
        let service = HanlinApplePDFService()
        var collected: [MatchKey] = []
        for offset in stride(from: 0, to: expected.count, by: limit) {
            let response = try await service.execute(Self.request(offset: offset, limit: limit), inputs: [.data(source)])
            let expectedWindow = Array(expected.dropFirst(offset).prefix(limit))
            #expect(Self.keys(response.matches) == expectedWindow)
            #expect(response.matches.count <= limit)
            #expect(response.hasMore == (offset + expectedWindow.count < expected.count))
            #expect(response.totalSelectedPages == 4)
            #expect(response.artifacts.isEmpty)
            collected += Self.keys(response.matches)
        }
        #expect(collected == expected)
    }

    @Test(arguments: [false, true])
    func selectedPagesAndBackwardsSearchCountEligibleMatches(backwards: Bool) async throws {
        let source = try Self.textPDF()
        // Reversed pageNumbers must not replace PDFKit's native search order.
        let expected = try Self.nativeMatches(source, pages: [2, 4], backwards: backwards)
        #expect(expected.count == 6)
        #expect(expected.map { $0.locations[0].pageNumber } == (backwards ? [4, 4, 4, 4, 2, 2] : [2, 2, 4, 4, 4, 4]))
        let service = HanlinApplePDFService()
        for offset in [0, 1, 2, 4, 6, Int.max] {
            var request = Self.request(offset: offset, limit: 2)
            request.pageNumbers = [4, 2]
            request.backwards = backwards
            let response = try await service.execute(request, inputs: [.data(source)])
            let expectedWindow = Array(expected.dropFirst(min(offset, expected.count)).prefix(2))
            #expect(Self.keys(response.matches) == expectedWindow)
            #expect(response.hasMore == (offset < expected.count && expected.count - offset > expectedWindow.count))
            #expect(response.totalSelectedPages == 2)
        }
        var range = Self.request(offset: 2, limit: 2)
        range.pageRange = .init(start: 2, end: 3)
        range.backwards = backwards
        let rangeResult = try await service.execute(range, inputs: [.data(source)])
        let rangeMatches = try Self.nativeMatches(source, pages: [2, 3], backwards: backwards)
        #expect(Self.keys(rangeResult.matches) == Array(rangeMatches.dropFirst(2).prefix(2)))
        #expect(rangeResult.hasMore == true)
    }

    @Test
    func zeroEndOversizedAndUnboundedTailPreserveAuthorizedSource() async throws {
        let source = try Self.textPDF()
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("hanlin-pdf-paging-" + UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("source.pdf")
        try source.write(to: url)
        let expected = try Self.nativeMatches(source)
        let service = HanlinApplePDFService()
        let defaultOffset = try await service.execute(Self.request(offset: nil, limit: 2), inputs: [.fileURL(url)])
        let explicitZero = try await service.execute(Self.request(offset: 0, limit: 2), inputs: [.fileURL(url)])
        #expect(Self.keys(defaultOffset.matches) == Array(expected.prefix(2)))
        #expect(Self.keys(explicitZero.matches) == Self.keys(defaultOffset.matches))
        #expect(defaultOffset.hasMore == true && explicitZero.hasMore == true)
        for offset in [expected.count - 1, expected.count, Int.max] {
            let response = try await service.execute(Self.request(offset: offset, limit: 2), inputs: [.fileURL(url)])
            #expect(Self.keys(response.matches) == Array(expected.dropFirst(min(offset, expected.count)).prefix(2)))
            #expect(response.hasMore == false)
            #expect(response.artifacts.isEmpty)
        }
        let tail = try await service.execute(Self.request(offset: 3, limit: nil), inputs: [.fileURL(url)])
        #expect(Self.keys(tail.matches) == Array(expected.dropFirst(3)))
        #expect(tail.hasMore == false)
        var missing = Self.request(offset: Int.max, limit: 2)
        missing.query = "absent-query"
        let empty = try await service.execute(missing, inputs: [.fileURL(url)])
        #expect(empty.matches.isEmpty && empty.hasMore == false)
        #expect(try Data(contentsOf: url) == source)
        let unchanged = try #require(PDFDocument(url: url))
        #expect(unchanged.pageCount == 4)
        #expect(unchanged.page(at: 0)?.rotation == 0)
    }

    @Test
    func cancellationAfterSnapshotInterruptsNativeContinuation() async throws {
        let source = try Self.textPDF()
        let request = Self.request(offset: Int.max, limit: 1)
        let task = Task {
            try await HanlinApplePDFService().execute(request, inputs: [.data(source)]) { progress in
                if progress.stage == "readingInputs" && progress.completed == 1 {
                    withUnsafeCurrentTask { $0?.cancel() }
                }
            }
        }
        do {
            _ = try await task.value
            Issue.record("Cancellation while continuing a PDF search must not return a successful page")
        } catch is CancellationError {}
    }

    private static func request(offset: Int?, limit: Int?) -> HanlinPDFOperationRequest {
        var request = HanlinPDFOperationRequest(operation: .search)
        request.query = "Needle"
        request.caseSensitive = true
        request.offset = offset
        request.limit = limit
        return request
    }

    private struct LocationKey: Hashable {
        let pageNumber: Int
        let bounds: HanlinApplePDFRect
    }

    private struct MatchKey: Hashable {
        let text: String
        let locations: [LocationKey]
    }

    private static func keys(_ matches: [HanlinApplePDFSearchMatch]) -> [MatchKey] {
        matches.map { match in
            MatchKey(text: match.text, locations: match.locations.map { .init(pageNumber: $0.pageNumber, bounds: $0.bounds) })
        }
    }

    private static func nativeMatches(_ data: Data, pages: Set<Int>? = nil, backwards: Bool = false) throws -> [MatchKey] {
        let document = try #require(PDFDocument(data: data))
        // The test's small, known fixture may collect PDFKit's reference result;
        // production continues through findString(fromSelection:) one match at a time.
        let forward = document.findString("Needle", withOptions: []).compactMap { match -> MatchKey? in
            let locations = match.pages.compactMap { page -> LocationKey? in
                let number = document.index(for: page) + 1
                guard pages?.contains(number) != false else { return nil }
                let bounds = match.bounds(for: page)
                return .init(pageNumber: number, bounds: .init(x: Double(bounds.origin.x), y: Double(bounds.origin.y),
                    width: Double(bounds.width), height: Double(bounds.height)))
            }
            return locations.isEmpty ? nil : .init(text: match.string ?? "", locations: locations)
        }
        return backwards ? Array(forward.reversed()) : forward
    }

    private static func textPDF() throws -> Data {
        let data = NSMutableData()
        let consumer = try #require(CGDataConsumer(data: data as CFMutableData))
        var mediaBox = CGRect(x: 0, y: 0, width: 612, height: 792)
        let context = try #require(CGContext(consumer: consumer, mediaBox: &mediaBox, nil))
        let font = CTFontCreateWithName("Helvetica" as CFString, 18, nil)
        for page in 1...4 {
            context.beginPDFPage(nil)
            for occurrence in 1...page {
                context.textPosition = CGPoint(x: 40, y: CGFloat(740 - occurrence * 32))
                let text = NSAttributedString(string: "Page \(page), occurrence \(occurrence): Needle", attributes: [
                    NSAttributedString.Key(kCTFontAttributeName as String): font
                ])
                CTLineDraw(CTLineCreateWithAttributedString(text as CFAttributedString), context)
            }
            context.endPDFPage()
        }
        context.closePDF()
        return data as Data
    }
    #endif
}
