import Foundation

#if canImport(Darwin)

/// One native Foundation implementation, with no parser, navigation or data store.
/// The per-call actor owns constructor and synchronous native enumeration away
/// from the UI actor. No native object crosses its isolation boundary.
public struct HanlinAppleDataDetectionService: Sendable {
    public init() {}

    public func execute(_ request: HanlinDataDetectionRequest) async throws -> HanlinDataDetectionResult {
        try Task.checkCancellation()
        try request.validate()
        if request.operation == .capabilities {
            var result = HanlinDataDetectionResult(operation: .capabilities)
            result.capabilities = .init(checkingTypes: HanlinDataDetectionType.allCases,
                rangeEncoding: "utf16", maximumTextUTF16Count: HanlinDataDetectionRequest.maximumTextUTF16Count,
                maximumTextUTF8Count: HanlinDataDetectionRequest.maximumTextUTF8Count,
                maximumRequestBytes: HanlinDataDetectionRequest.maximumRequestBytes,
                maximumMatchLimit: HanlinDataDetectionRequest.maximumMatchLimit,
                minimumOutputBytes: HanlinDataDetectionRequest.minimumOutputBytes,
                maximumOutputBytes: HanlinDataDetectionRequest.maximumOutputBytes,
                supportsLocaleOverride: false, supportsReferenceDateOverride: false, opensDetectedValues: false)
            try Task.checkCancellation()
            return result
        }
        return try await HanlinDataDetectionNativeOwner().detect(request)
    }
}

private actor HanlinDataDetectionNativeOwner {
    func detect(_ request: HanlinDataDetectionRequest) throws -> HanlinDataDetectionResult {
        try Task.checkCancellation()
        let text = request.text! // The same public request was validated before actor entry.
        let selectedRange = request.rangeUTF16 ?? .init(location: 0, length: text.utf16.count)
        _ = try selectedRange.range(in: text)
        let range = NSRange(location: selectedRange.location, length: selectedRange.length)
        let kinds = request.effectiveTypes
        let nativeTypes = kinds.reduce(UInt64(0)) { $0 | Self.nativeType($1).rawValue }
        let detector = try NSDataDetector(types: nativeTypes)
        // A synchronous Apple constructor cannot be interrupted. Cancellation
        // during construction is observed before the first native search.
        try Task.checkCancellation()

        var result = HanlinDataDetectionResult(operation: .detect)
        result.inputUTF16Length = text.utf16.count
        result.searchedRangeUTF16 = selectedRange
        result.checkingTypes = kinds
        result.offset = request.effectiveOffset
        result.limit = request.effectiveLimit
        result.maximumResultBytes = request.effectiveMaximumResultBytes
        result.hasMore = false

        // Bound returned JSON without repeatedly encoding the growing array.
        // Reserve the larger stop metadata and a maximum-width next offset.
        // This can stop conservatively by a few bytes; it never claims optimal
        // packing or a total native match count after stopping.
        var reserved = result
        reserved.hasMore = true
        reserved.nextOffset = Int.max
        reserved.stopReason = .outputBytes
        let fixedBytes = try HanlinAppleJSONValueTransport.encodedDTOData(reserved).count
        guard fixedBytes <= request.effectiveMaximumResultBytes else {
            throw HanlinDataDetectionRequest.invalid("output_bound_cannot_hold_metadata")
        }
        var matchBytes = 0
        var skipped = 0
        var failure: (any Error)?
        detector.enumerateMatches(in: text, options: [.reportProgress], range: range) { native, flags, stop in
            if Task.isCancelled {
                failure = CancellationError(); stop.pointee = true; return
            }
            if flags.contains(.internalError) {
                failure = HanlinDataDetectionRequest.invalid("native_detection_internal_error")
                stop.pointee = true; return
            }
            guard let native else { return }
            if skipped < request.effectiveOffset {
                skipped += 1; return
            }
            if result.matches.count == request.effectiveLimit {
                result.hasMore = true; result.stopReason = .matchLimit
                stop.pointee = true; return
            }
            do {
                let value = try Self.project(native, in: text, requestedRange: range, types: kinds)
                let bytes = try HanlinAppleJSONValueTransport.encodedDTOData(value).count
                let separator = result.matches.isEmpty ? 0 : 1
                guard bytes <= request.effectiveMaximumResultBytes - fixedBytes - matchBytes - separator else {
                    result.hasMore = true; result.stopReason = .outputBytes
                    stop.pointee = true; return
                }
                matchBytes += bytes + separator
                result.matches.append(value)
            } catch {
                failure = error; stop.pointee = true
            }
        }
        try Task.checkCancellation()
        if let failure { throw failure }
        if result.hasMore == true {
            let (next, overflow) = request.effectiveOffset.addingReportingOverflow(result.matches.count)
            guard !overflow else { throw HanlinDataDetectionRequest.invalid("next_offset_overflow") }
            result.nextOffset = next
        }
        guard try HanlinAppleJSONValueTransport.encodedDTOData(result).count <= request.effectiveMaximumResultBytes else {
            throw HanlinDataDetectionRequest.invalid("native_result_byte_limit")
        }
        return result
    }

    private static func nativeType(_ type: HanlinDataDetectionType) -> NSTextCheckingResult.CheckingType {
        switch type {
        case .date: .date
        case .address: .address
        case .link: .link
        case .phoneNumber: .phoneNumber
        case .transitInformation: .transitInformation
        }
    }

    private static func project(_ native: NSTextCheckingResult, in text: String,
                                requestedRange: NSRange, types: [HanlinDataDetectionType]) throws -> HanlinDataDetectionMatch {
        guard let type = types.first(where: { nativeType($0) == native.resultType }) else {
            throw HanlinDataDetectionRequest.invalid("unexpected_native_checking_type")
        }
        let range = HanlinNaturalLanguageRange(location: native.range.location, length: native.range.length)
        let swiftRange = try range.range(in: text)
        guard native.range.location >= requestedRange.location,
              native.range.length <= NSMaxRange(requestedRange) - native.range.location else {
            throw HanlinDataDetectionRequest.invalid("native_range_outside_request")
        }
        let components = native.components.map { Dictionary(uniqueKeysWithValues: $0.map { ($0.key.rawValue, $0.value) }) }
        let duration = type == .date ? native.duration : nil
        guard duration?.isFinite ?? true else { throw HanlinDataDetectionRequest.invalid("nonfinite_native_duration") }
        return .init(type: type, rangeUTF16: range, text: String(text[swiftRange]),
            url: native.url, date: native.date, timeZoneIdentifier: native.timeZone?.identifier,
            durationSeconds: duration, phoneNumber: native.phoneNumber, components: components)
    }
}
#else
public struct HanlinAppleDataDetectionService: Sendable {
    public init() {}
    public func execute(_ request: HanlinDataDetectionRequest) async throws -> HanlinDataDetectionResult {
        try Task.checkCancellation()
        try request.validate()
        throw HanlinDataDetectionRequest.invalid("native_foundation_data_detection_unavailable")
    }
}
#endif
