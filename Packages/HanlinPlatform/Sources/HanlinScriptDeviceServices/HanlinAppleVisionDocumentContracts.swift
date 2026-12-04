import Foundation

/// Native document geometry in the same normalized, oriented-image, top-left
/// coordinate system as the other Vision results. A region may be nonrectangular.
public struct HanlinAppleVisionDocumentRegion: Codable, Sendable {
    public let bounds: HanlinAppleVisionRect
    public let points: [HanlinAppleVisionPoint]
}

public struct HanlinAppleVisionDocumentLine: Codable, Sendable {
    public let id: UUID
    public let text: String
    public let confidence: Double
    public let region: HanlinAppleVisionDocumentRegion
    public let candidates: [HanlinAppleVisionTextCandidate]
    public let recognitionLanguages: [String]
    public let isTitle: Bool
    public let shouldWrapToNextLine: Bool?
    public let direction: String?
}

public struct HanlinAppleVisionDocumentText: Codable, Sendable {
    public let text: String
    /// Native line bounds for selecting the recognized text.
    public let region: HanlinAppleVisionDocumentRegion
    /// Original native layout bounds, which can cover the containing table cell.
    /// Optional so results persisted by earlier SDK versions still decode.
    public let layoutRegion: HanlinAppleVisionDocumentRegion?
    public let lines: [HanlinAppleVisionDocumentLine]
    public let alignment: String?
}

/// A native table cell may span several rows or columns. These indices retain
/// Vision's zero-based, inclusive ranges; they are not PDF page numbers.
public struct HanlinAppleVisionDocumentCell: Codable, Sendable {
    public let rowStart: Int
    public let rowEnd: Int
    public let columnStart: Int
    public let columnEnd: Int
    public let content: HanlinAppleVisionDocumentContainer
}

public struct HanlinAppleVisionDocumentTable: Codable, Sendable {
    public let region: HanlinAppleVisionDocumentRegion
    public let rowCount: Int
    public let columnCount: Int
    public let rows: [[HanlinAppleVisionDocumentCell]]
}

public struct HanlinAppleVisionDocumentListItem: Codable, Sendable {
    public let marker: String?
    public let markerText: String
    public let text: String
    public let content: HanlinAppleVisionDocumentContainer
}

public struct HanlinAppleVisionDocumentList: Codable, Sendable {
    public let region: HanlinAppleVisionDocumentRegion
    public let items: [HanlinAppleVisionDocumentListItem]
}

/// Recursive arrays preserve native nested tables/list contents without a second
/// document parser, guessed reading order or caller-invisible truncation.
public struct HanlinAppleVisionDocumentContainer: Codable, Sendable {
    public let region: HanlinAppleVisionDocumentRegion
    public let text: HanlinAppleVisionDocumentText
    public let title: HanlinAppleVisionDocumentText?
    public let paragraphs: [HanlinAppleVisionDocumentText]
    public let tables: [HanlinAppleVisionDocumentTable]
    public let lists: [HanlinAppleVisionDocumentList]
    public let barcodes: [HanlinAppleVisionObservation]
}

public struct HanlinAppleVisionDocument: Codable, Sendable {
    public let id: UUID
    public let confidence: Double
    public let content: HanlinAppleVisionDocumentContainer
}
