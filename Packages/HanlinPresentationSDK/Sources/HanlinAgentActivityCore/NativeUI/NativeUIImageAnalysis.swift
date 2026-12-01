import Foundation

/// Presentation geometry only. The native service has already converted its
/// observations to this coordinate system; renderers must not flip Y again.
/// A source file is comparison metadata, never an authority to read that file.
public struct NativeUIImageAnalysis: Codable, Hashable, Sendable {
    public enum CoordinateSpace: String, Codable, Hashable, Sendable {
        case orientedImageTopLeftNormalized
    }

    public struct Point: Codable, Hashable, Sendable {
        public var x: Double
        public var y: Double
        public var confidence: Double?
        public init(x: Double, y: Double, confidence: Double? = nil) {
            self.x = x; self.y = y; self.confidence = confidence
        }
        public var isFinite: Bool {
            x.isFinite && y.isFinite && (confidence.map { $0.isFinite && (0...1).contains($0) } ?? true)
        }
        public var isInsideUnitImage: Bool { isFinite && (0...1).contains(x) && (0...1).contains(y) }
    }

    public struct Rect: Codable, Hashable, Sendable {
        public var x: Double
        public var y: Double
        public var width: Double
        public var height: Double
        public init(x: Double, y: Double, width: Double, height: Double) {
            self.x = x; self.y = y; self.width = width; self.height = height
        }
        public var isFinite: Bool {
            [x, y, width, height, x + width, y + height].allSatisfy(\.isFinite)
                && width >= 0 && height >= 0
        }
        public var isInsideUnitImage: Bool {
            isFinite && x >= 0 && y >= 0 && x + width <= 1 && y + height <= 1
        }
        public func contains(_ point: Point) -> Bool {
            isFinite && point.isFinite && point.x >= x && point.y >= y
                && point.x <= x + width && point.y <= y + height
        }
    }

    public struct Source: Codable, Hashable, Sendable {
        public var pixelWidth: Int
        public var pixelHeight: Int
        public var originalPixelWidth: Int
        public var originalPixelHeight: Int
        /// The effective EXIF orientation used by the native analysis, including
        /// an explicit request override. It applies to the raw source exactly once.
        public var orientation: Int
        public var wasDownsampled: Bool
        public init(pixelWidth: Int, pixelHeight: Int, originalPixelWidth: Int,
                    originalPixelHeight: Int, orientation: Int, wasDownsampled: Bool) {
            self.pixelWidth = pixelWidth; self.pixelHeight = pixelHeight
            self.originalPixelWidth = originalPixelWidth; self.originalPixelHeight = originalPixelHeight
            self.orientation = orientation; self.wasDownsampled = wasDownsampled
        }
        public var isValid: Bool {
            pixelWidth > 0 && pixelHeight > 0 && originalPixelWidth > 0 && originalPixelHeight > 0
                && (1...8).contains(orientation)
        }
    }

    public struct Observation: Codable, Hashable, Sendable, Identifiable {
        public var id: String
        public var kind: String
        public var label: String?
        public var confidence: Double?
        public var bounds: Rect?
        public var corners: [String: Point]
        public var points: [String: Point]
        public var landmarks: [String: [Point]]
        public init(id: String, kind: String, label: String? = nil, confidence: Double? = nil,
                    bounds: Rect? = nil, corners: [String: Point] = [:],
                    points: [String: Point] = [:], landmarks: [String: [Point]] = [:]) {
            self.id = id; self.kind = kind; self.label = label; self.confidence = confidence
            self.bounds = bounds; self.corners = corners; self.points = points; self.landmarks = landmarks
        }
        public var isValid: Bool {
            !id.isEmpty && (confidence.map { $0.isFinite && (0...1).contains($0) } ?? true)
                && (bounds?.isFinite ?? true) && corners.values.allSatisfy(\.isFinite)
                && points.values.allSatisfy(\.isFinite)
                && landmarks.values.allSatisfy { $0.allSatisfy(\.isFinite) }
        }
        public var hasGeometry: Bool { bounds != nil || !corners.isEmpty || !points.isEmpty || !landmarks.isEmpty }
        public var hasClippedGeometry: Bool {
            (bounds.map { !$0.isInsideUnitImage } ?? false)
                || corners.values.contains { !$0.isInsideUnitImage }
                || points.values.contains { !$0.isInsideUnitImage }
                || landmarks.values.contains { $0.contains { !$0.isInsideUnitImage } }
        }
        /// Only the four named native rectangle corners define a polygon.
        /// Unordered body points and aggregate face landmarks do not invent edges.
        public var cornerPolygon: [Point]? {
            let keys = ["topLeft", "topRight", "bottomRight", "bottomLeft"]
            let ordered = keys.compactMap { corners[$0] }
            return ordered.count == keys.count ? ordered : nil
        }
    }

    public var coordinateSpace: CoordinateSpace
    public var source: Source
    public var sourceFile: NativeUIFileReference?
    public var operation: String
    public var requestRevision: Int?
    public var requestedRegion: Rect?
    public var cropAndScale: String?
    public var cropToInstances: Bool?
    public var observations: [Observation]

    public init(source: Source, sourceFile: NativeUIFileReference? = nil, operation: String,
                requestRevision: Int? = nil, requestedRegion: Rect? = nil,
                cropAndScale: String? = nil, cropToInstances: Bool? = nil,
                observations: [Observation] = []) {
        coordinateSpace = .orientedImageTopLeftNormalized
        self.source = source; self.sourceFile = sourceFile; self.operation = operation
        self.requestRevision = requestRevision; self.requestedRegion = requestedRegion
        self.cropAndScale = cropAndScale; self.cropToInstances = cropToInstances
        self.observations = observations
    }

    public var isValid: Bool {
        source.isValid && (requestedRegion.map { $0.isInsideUnitImage && $0.width > 0 && $0.height > 0 } ?? true)
            && observations.allSatisfy(\.isValid)
            && Set(observations.map(\.id)).count == observations.count
    }
}

/// Pure display math, shared with tests. A fit rectangle includes letterboxing;
/// neither layout direction nor requested analysis ROI changes the image axes.
public enum NativeUIImageGeometry {
    public static func fit(imageWidth: Double, imageHeight: Double,
                           viewportWidth: Double, viewportHeight: Double) -> NativeUIImageAnalysis.Rect? {
        guard [imageWidth, imageHeight, viewportWidth, viewportHeight].allSatisfy({ $0.isFinite && $0 > 0 }) else { return nil }
        let scale = min(viewportWidth / imageWidth, viewportHeight / imageHeight)
        let width = imageWidth * scale, height = imageHeight * scale
        let result = NativeUIImageAnalysis.Rect(x: (viewportWidth - width) / 2,
            y: (viewportHeight - height) / 2, width: width, height: height)
        return result.isFinite && width > 0 && height > 0 ? result : nil
    }

    public static func displayPoint(_ point: NativeUIImageAnalysis.Point,
                                    in fit: NativeUIImageAnalysis.Rect) -> NativeUIImageAnalysis.Point? {
        guard point.isFinite && fit.isFinite else { return nil }
        let result = NativeUIImageAnalysis.Point(x: fit.x + point.x * fit.width,
            y: fit.y + point.y * fit.height, confidence: point.confidence)
        return result.isFinite ? result : nil
    }

    public static func displayRect(_ rect: NativeUIImageAnalysis.Rect,
                                   in fit: NativeUIImageAnalysis.Rect) -> NativeUIImageAnalysis.Rect? {
        guard rect.isFinite && fit.isFinite else { return nil }
        let result = NativeUIImageAnalysis.Rect(x: fit.x + rect.x * fit.width, y: fit.y + rect.y * fit.height,
            width: rect.width * fit.width, height: rect.height * fit.height)
        return result.isFinite ? result : nil
    }

    public static func normalizedPoint(_ point: NativeUIImageAnalysis.Point,
                                       in fit: NativeUIImageAnalysis.Rect) -> NativeUIImageAnalysis.Point? {
        guard fit.width > 0 && fit.height > 0 && fit.contains(point) else { return nil }
        return .init(x: (point.x - fit.x) / fit.width, y: (point.y - fit.y) / fit.height)
    }
}
