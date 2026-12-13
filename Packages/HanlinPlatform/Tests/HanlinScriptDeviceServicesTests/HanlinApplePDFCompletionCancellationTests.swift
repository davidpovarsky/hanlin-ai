import Foundation
import Testing
@testable import HanlinScriptDeviceServices
#if canImport(PDFKit) && canImport(CoreGraphics) && canImport(ImageIO)
@preconcurrency import PDFKit
import CoreGraphics
import ImageIO

@Suite("Original PDF completion cancellation", .serialized)
struct HanlinApplePDFCompletionCancellationTests {
    @Test(arguments: [HanlinPDFOperation.info, .renderPages, .export, .split, .createFromImages])
    func completeCancellationRejectsInlineResult(_ operation: HanlinPDFOperation) async throws {
        let fixture = try Self.fixture(operation)
        let probe = CompletionProbe()
        let task = Task {
            try await HanlinApplePDFService().execute(fixture.request, inputs: [.data(fixture.bytes)]) {
                probe.receive($0, cancel: true)
            }
        }
        switch await task.result {
        case .success(let result):
            Issue.record("PDF_COMPLETE_CANCELLED_RESULT_DELIVERED: \(result.operation.rawValue)")
        case .failure(let error):
            #expect(error is CancellationError)
        }
        let observed = probe.state()
        #expect(observed.completions.count == 1)
        #expect(observed.cancelledCurrentTask)
    }

    @Test(arguments: [HanlinPDFOperation.export, .createFromImages])
    func completeWithoutCancellationReturnsNativeOutput(_ operation: HanlinPDFOperation) async throws {
        let fixture = try Self.fixture(operation)
        let probe = CompletionProbe()
        let result = try await HanlinApplePDFService().execute(fixture.request, inputs: [.data(fixture.bytes)]) {
            probe.receive($0, cancel: false)
        }
        let observed = probe.state()
        let completion = try #require(observed.completions.first)
        #expect(observed.completions.count == 1)
        #expect(!observed.cancelledCurrentTask)
        #expect(completion.operation == operation)
        #expect(completion.completed == 1 && completion.total == 1)
        #expect(completion.pageNumber == nil)
        #expect(result.operation == operation)
        #expect(result.artifacts.count == 1)
        let artifact = try #require(result.artifacts.first)
        let bytes = try #require(Data(base64Encoded: artifact.dataBase64))
        let document = try #require(PDFDocument(data: bytes))
        #expect(document.pageCount == (operation == .createFromImages ? 1 : 2))
        #expect(artifact.pageCount == document.pageCount)
        #expect(artifact.byteCount == bytes.count)
        #expect(artifact.mimeType == "application/pdf")
    }

    @Test(.enabled(if: ProcessInfo.processInfo.environment["HANLIN_PDF_COMPLETION_TEST_TMP"] != nil,
        "Requires the dedicated runner-owned PDF fixture directory."),
        arguments: [HanlinPDFOperation.export, .createFromImages])
    func cancelledCompletionCleansOriginalFileSnapshot(_ operation: HanlinPDFOperation) async throws {
        // Foundation chooses the native user's temporary directory independently
        // of TMPDIR. Read only snapshot entry names there; never remove them.
        // The dedicated runner owns a separate empty directory for source fixtures.
        let configured = try #require(ProcessInfo.processInfo.environment["HANLIN_PDF_COMPLETION_TEST_TMP"])
        try #require(configured.hasPrefix("/"))
        let fixtureRoot = URL(fileURLWithPath: configured, isDirectory: true)
        let rootValues = try fixtureRoot.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
        try #require(rootValues.isDirectory == true && rootValues.isSymbolicLink != true)
        let existingFixtures = try FileManager.default.contentsOfDirectory(atPath: fixtureRoot.path)
        try #require(existingFixtures.isEmpty)
        let temporaryRoot = FileManager.default.temporaryDirectory
        try #require(temporaryRoot.resolvingSymlinksInPath().path != fixtureRoot.resolvingSymlinksInPath().path)
        let fixture = try Self.fixture(operation)
        let directory = fixtureRoot.appendingPathComponent("pdf-completion-fixture-" + UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: directory) }
        let source = directory.appendingPathComponent(operation == .createFromImages ? "source.png" : "source.pdf")
        try fixture.bytes.write(to: source)
        let before = try Self.snapshotPaths(in: temporaryRoot)
        let probe = CompletionProbe()
        let task = Task {
            try await HanlinApplePDFService().execute(fixture.request, inputs: [.fileURL(source)]) {
                probe.receive($0, cancel: true, snapshotRoot: temporaryRoot)
            }
        }
        switch await task.result {
        case .success(let result):
            Issue.record("PDF_FILE_COMPLETE_CANCELLED_RESULT_DELIVERED: \(result.operation.rawValue)")
        case .failure(let error):
            #expect(error is CancellationError)
        }
        let observed = probe.state()
        #expect(observed.completions.count == 1)
        #expect(observed.cancelledCurrentTask)
        #expect(observed.snapshotError == nil)
        let created = observed.snapshotPaths.subtracting(before)
        #expect(created.count == 1)
        for path in created { #expect(!FileManager.default.fileExists(atPath: path)) }
        let after = try Self.snapshotPaths(in: temporaryRoot)
        #expect(after == before)
        let unchanged = try Data(contentsOf: source)
        #expect(unchanged == fixture.bytes)
        let remaining = try FileManager.default.contentsOfDirectory(atPath: directory.path)
        #expect(remaining == [source.lastPathComponent])
    }

    private static func fixture(_ operation: HanlinPDFOperation) throws -> (request: HanlinPDFOperationRequest, bytes: Data) {
        var request = HanlinPDFOperationRequest(operation: operation)
        if operation == .createFromImages {
            request.imagePageSize = .init(width: 64, height: 48)
            return (request, try nativePNG())
        }
        if operation == .renderPages {
            request.pageNumbers = [1]
            request.dpi = 72
            request.maximumPixelDimension = 64
        }
        if operation == .split { request.pageGroups = [[1], [2]] }
        return (request, try nativePDF())
    }

    private static func nativePDF() throws -> Data {
        let data = NSMutableData()
        let consumer = try #require(CGDataConsumer(data: data as CFMutableData))
        var box = CGRect(x: 0, y: 0, width: 64, height: 48)
        let context = try #require(CGContext(consumer: consumer, mediaBox: &box, nil))
        for shade in [0.25, 0.75] {
            context.beginPDFPage(nil)
            context.setFillColor(CGColor(gray: shade, alpha: 1))
            context.fill(CGRect(x: 8, y: 8, width: 24, height: 16))
            context.endPDFPage()
        }
        context.closePDF()
        return data as Data
    }

    private static func nativePNG() throws -> Data {
        let context = try #require(CGContext(data: nil, width: 16, height: 12, bitsPerComponent: 8,
            bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setFillColor(CGColor(red: 0.1, green: 0.4, blue: 0.7, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 16, height: 12))
        let image = try #require(context.makeImage())
        let bytes = NSMutableData()
        let destination = try #require(CGImageDestinationCreateWithData(bytes as CFMutableData, "public.png" as CFString, 1, nil))
        CGImageDestinationAddImage(destination, image, nil)
        #expect(CGImageDestinationFinalize(destination))
        return bytes as Data
    }

    private static func snapshotPaths(in directory: URL) throws -> Set<String> {
        Set(try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
            .filter { $0.lastPathComponent.hasPrefix("hanlin-apple-snapshot-") }.map(\.path))
    }

    private final class CompletionProbe: @unchecked Sendable {
        struct State {
            var completions: [HanlinApplePDFProgress] = []
            var cancelledCurrentTask = false
            var snapshotPaths: Set<String> = []
            var snapshotError: String?
        }
        private let lock = NSLock()
        private var value = State()

        func receive(_ event: HanlinApplePDFProgress, cancel: Bool, snapshotRoot: URL? = nil) {
            guard event.stage == "complete" else { return }
            var paths: Set<String> = []
            var error: String?
            if let snapshotRoot {
                do { paths = try HanlinApplePDFCompletionCancellationTests.snapshotPaths(in: snapshotRoot) }
                catch let failure { error = String(describing: failure) }
            }
            let cancelled = cancel ? withUnsafeCurrentTask { current in
                guard let current else { return false }
                current.cancel()
                return current.isCancelled
            } : false
            lock.lock()
            value.completions.append(event)
            value.cancelledCurrentTask = value.cancelledCurrentTask || cancelled
            value.snapshotPaths.formUnion(paths)
            value.snapshotError = error
            lock.unlock()
        }

        func state() -> State {
            lock.lock()
            defer { lock.unlock() }
            return value
        }
    }
}
#endif
