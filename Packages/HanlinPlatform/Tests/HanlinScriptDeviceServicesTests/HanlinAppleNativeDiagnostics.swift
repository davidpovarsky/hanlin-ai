// Temporary exact-fixture diagnostics, invoked only after an acceptance mismatch.
// These probes never supply replacement results or satisfy a test assertion.
import Foundation
#if canImport(UIKit) && canImport(PDFKit) && canImport(Vision)
import UIKit
import PDFKit
import Vision
import CoreML
import CoreImage
import ImageIO

enum HanlinAppleNativeDiagnostics {
    @MainActor
    static func outlines(source: Data, serviceOutput: Data) {
        func describe(_ document: PDFDocument?, stage: String) {
            guard let document else { print("HANLIN_PDF_PROBE \(stage): invalid PDF"); return }
            let root = document.outlineRoot
            print("HANLIN_PDF_PROBE \(stage): pages=\(document.pageCount) root=\(root != nil) children=\(root?.numberOfChildren ?? 0)")
            var pending: [(PDFOutline, Int)] = root.map { [($0, 0)] } ?? []
            while let (node, depth) = pending.popLast() {
                let destination = node.destination ?? (node.action as? PDFActionGoTo)?.destination
                let index = destination?.page.map { document.index(for: $0) }
                print("HANLIN_PDF_PROBE node depth=\(depth) label=\(node.label ?? "<nil>") parent=\(node.parent != nil) document=\(node.document != nil) childCount=\(node.numberOfChildren) open=\(node.isOpen) action=\(String(describing: node.action)) destination=\(destination != nil) pageIndex=\(String(describing: index))")
                pending.append(contentsOf: (0..<node.numberOfChildren).reversed().compactMap { node.child(at: $0).map { ($0, depth + 1) } })
            }
        }
        describe(PDFDocument(data: serviceOutput), stage: "service-output")
        for mode in ["destination", "action"] {
            guard let document = PDFDocument(data: source), let first = document.page(at: 0), let second = document.page(at: 1) else { return }
            let root = PDFOutline()
            let child = PDFOutline(); child.label = "Probe first"
            let grandchild = PDFOutline(); grandchild.label = "Probe second"
            root.insertChild(child, at: 0)
            child.insertChild(grandchild, at: 0)
            let firstDestination = PDFDestination(page: first, at: CGPoint(x: 0, y: 792))
            let secondDestination = PDFDestination(page: second, at: CGPoint(x: 0, y: 792))
            if mode == "destination" {
                child.destination = firstDestination; grandchild.destination = secondDestination
            } else {
                child.action = PDFActionGoTo(destination: firstDestination)
                grandchild.action = PDFActionGoTo(destination: secondDestination)
            }
            child.isOpen = true
            document.outlineRoot = root
            describe(document, stage: "direct-\(mode)-before")
            if let data = document.dataRepresentation() {
                describe(PDFDocument(data: data), stage: "direct-\(mode)-default-serialization")
            }
            if let data = document.dataRepresentation(options: [:]) {
                describe(PDFDocument(data: data), stage: "direct-\(mode)-empty-options-serialization")
            }
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("hanlin-outline-probe-" + UUID().uuidString + ".pdf")
            defer { try? FileManager.default.removeItem(at: url) }
            if document.write(to: url) { describe(PDFDocument(url: url), stage: "direct-\(mode)-file-serialization") }
        }
    }

    static func barcodes(data: Data) async {
        await Task.detached(priority: .userInitiated) {
            print("HANLIN_VISION_PROBE home=\(NSHomeDirectory()) homeWritable=\(FileManager.default.isWritableFile(atPath: NSHomeDirectory())) bytes=\(data.count) currentRevision=\(VNDetectBarcodesRequest.currentRevision)")
            guard let source = CGImageSourceCreateWithData(data as CFData, nil),
                  let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
                print("HANLIN_VISION_PROBE invalid image"); return
            }
            print("HANLIN_VISION_PROBE pixels=\(image.width)x\(image.height) colorSpace=\(String(describing: image.colorSpace?.name)) alpha=\(image.alphaInfo.rawValue)")
            let ci = CIImage(cgImage: image)
            if let detector = CIDetector(ofType: CIDetectorTypeQRCode, context: CIContext(options: [.useSoftwareRenderer: true]),
                                         options: [CIDetectorAccuracy: CIDetectorAccuracyHigh]) {
                let payloads = detector.features(in: ci).compactMap { ($0 as? CIQRCodeFeature)?.messageString }
                print("HANLIN_VISION_PROBE core-image-native-qr=\(payloads)")
            }
            for mode in ["automatic-data", "cpu-data", "cpu-cgImage"] {
                let request = VNDetectBarcodesRequest()
                request.symbologies = [.qr]
                do {
                    let stages = try request.supportedComputeStageDevices
                    for (stage, devices) in stages {
                        print("HANLIN_VISION_PROBE \(mode) stage=\(stage.rawValue) devices=\(devices)")
                        if mode.hasPrefix("cpu"), let cpu = devices.first(where: { if case .cpu = $0 { return true }; return false }) {
                            request.setComputeDevice(cpu, for: stage)
                        }
                    }
                    let handler = mode == "cpu-cgImage" ? VNImageRequestHandler(cgImage: image, orientation: .up, options: [:])
                        : VNImageRequestHandler(data: data, orientation: .up, options: [:])
                    let start = Date()
                    try handler.perform([request])
                    print("HANLIN_VISION_PROBE \(mode) revision=\(request.revision) seconds=\(Date().timeIntervalSince(start)) resultsNil=\(request.results == nil) count=\(request.results?.count ?? 0) payloads=\(request.results?.compactMap(\.payloadStringValue) ?? [])")
                } catch {
                    let native = error as NSError
                    print("HANLIN_VISION_PROBE \(mode) error=\(native.domain):\(native.code) description=\(native.localizedDescription) underlying=\(String(describing: native.userInfo[NSUnderlyingErrorKey]))")
                }
            }
        }.value
    }
}
#endif
