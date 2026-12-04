import Foundation
import HanlinLocalization
import HanlinPlatformContracts
import HanlinScriptDeviceServices

extension AppleNativeTool {
    static func validateVisionTrackingInputs(operationID: String,
        parameters: HanlinObject<HanlinJSONValue>, attachments: HanlinJSONValue?,
        singleImage: HanlinJSONValue?, comparisonImage: HanlinJSONValue?) throws -> [String] {
        guard singleImage == nil, comparisonImage == nil else {
            throw HanlinHostServiceError.invalidRequest("Object tracking requires ordered frame inputs, without a single-image or comparison handle.")
        }
        var handles: [String] = []
        if let attachments {
            guard case let .array(values) = attachments, !values.isEmpty else {
                throw HanlinHostServiceError.invalidRequest("Object tracking inputAttachments must be a nonempty ordered array.")
            }
            handles = try values.map { value in
                guard case let .string(handle) = value, !handle.isEmpty else {
                    throw HanlinHostServiceError.invalidRequest("Every frame requires a nonempty authorized attachment handle.")
                }
                return handle
            }
        }
        let json = String(decoding: try HanlinJSONValue.object(parameters)
            .canonicalJSONData(limits: .unbounded), as: UTF8.self)
        _ = try HanlinAppleVisionTrackingHostRequest.decode(operationID: operationID,
            parametersJSON: json, inputCount: handles.count)
        return handles
    }

    static func applyVisionTrackingComposer(configuration: HanlinObject<HanlinJSONValue>,
        parameters: inout HanlinObject<HanlinJSONValue>) throws {
        if let confidence = configuration["minimumConfidence"] {
            parameters["minimumConfidence"] = confidence
        }
        let components = [("trackingInitialX", "x"), ("trackingInitialY", "y"),
                          ("trackingInitialWidth", "width"), ("trackingInitialHeight", "height")]
        guard components.contains(where: { configuration[$0.0] != nil }) else { return }
        var bounds: HanlinObject<HanlinJSONValue> = [:]
        if let original = parameters["initialBounds"] {
            guard case let .object(value) = original else {
                throw HanlinHostServiceError.invalidRequest("Initial object bounds must be a normalized rectangle.")
            }
            bounds = value
        }
        for (key, component) in components {
            if let value = configuration[key] { bounds[component] = value }
        }
        parameters["initialBounds"] = .object(bounds)
    }

    static func visionTrackingResultBlocks(json: String) throws -> [NativeUIBlock] {
        let result = try JSONDecoder().decode(HanlinAppleVisionTrackingResult.self, from: Data(json.utf8))
        guard result.totalFrames > 0, result.completedFrames == result.totalFrames,
              result.frames.count == result.completedFrames,
              result.frames.enumerated().allSatisfy({ $0.offset == $0.element.index }) else {
            throw HanlinHostServiceError.invalidRequest("The native object-tracking result does not contain the complete ordered sequence.")
        }
        let children = result.frames.map { frame in
            var fields: [NativeUIKeyValue] = [
                .init(key: RuntimeL10n.appleNative("Tracking status"),
                      value: RuntimeL10n.appleNative("visionTracking.status." + frame.status.rawValue)),
                .init(key: RuntimeL10n.appleNative("Frame dimensions"),
                      value: "\(frame.image.pixelWidth) × \(frame.image.pixelHeight)")
            ]
            if let observation = frame.observation {
                fields.append(.init(key: RuntimeL10n.appleNative("Native confidence"),
                                    value: observation.confidence.formatted()))
                if let bounds = observation.bounds {
                    fields += [
                        .init(key: RuntimeL10n.appleNative("Object x"), value: bounds.x.formatted()),
                        .init(key: RuntimeL10n.appleNative("Object y"), value: bounds.y.formatted()),
                        .init(key: RuntimeL10n.appleNative("Object width"), value: bounds.width.formatted()),
                        .init(key: RuntimeL10n.appleNative("Object height"), value: bounds.height.formatted())
                    ]
                }
            }
            return NativeUIBlock(id: "vision-tracking-frame-\(frame.index)", type: .card,
                title: String(format: RuntimeL10n.appleNative("Frame %lld"), Int64(frame.index + 1)),
                body: frame.status == .missing ? RuntimeL10n.appleNative("Apple returned no object observation for this frame.") : nil,
                systemImage: "viewfinder", keyValues: fields, compactItemLimit: 3, allowsExpansion: true)
        }
        return [.init(id: "vision-tracking-result", type: .card,
            title: RuntimeL10n.appleNative("Object tracking"),
            body: RuntimeL10n.appleNative("Bounds use the oriented image with a normalized top-left origin. Low-confidence observations remain unchanged."),
            systemImage: "viewfinder", keyValues: [
                .init(key: RuntimeL10n.appleNative("Processed frames"), value: String(result.completedFrames))
            ], children: children, compactItemLimit: 4, allowsExpansion: true)]
    }

    static func deliverVisionTrackingProgress(_ json: String,
        sink: @MainActor @Sendable (String) -> Void) {
        guard let event = try? JSONDecoder().decode([String: Int].self, from: Data(json.utf8)),
              Set(event.keys) == ["completedFrames", "totalFrames"],
              let completed = event["completedFrames"], let total = event["totalFrames"],
              total > 0, completed >= 0, completed <= total else { return }
        sink(String(format: RuntimeL10n.appleNative("Processed %lld of %lld frames"),
                    Int64(completed), Int64(total)))
    }
}
