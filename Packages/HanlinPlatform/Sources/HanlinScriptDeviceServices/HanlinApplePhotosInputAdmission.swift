import Foundation

/// PhotoKit input preparation uses the existing trusted media policy and ledger.
/// This is neither a grant nor a file store. Request JSON never supplies policy.
enum HanlinApplePhotosInputAdmission {
    /// Bounds already-owned typed values before the original Codable validation
    /// allocates JSON. Exact serialized overhead is checked by the same policy.
    static func validateSourceValues(_ request: HanlinPhotosOperationRequest,
                                     externalInputCount: Int,
                                     inputBudget: HanlinAppleMediaInputBudget) throws -> Int {
        try inputBudget.validate()
        guard externalInputCount >= 0 else {
            throw HanlinPhotosValidation.invalid("negative_external_input_count")
        }
        if externalInputCount > 0 { try inputBudget.validateInputCount(externalInputCount) }
        if let resources = request.resources, !resources.isEmpty {
            try inputBudget.validateInputCount(resources.count)
        }

        var overhead = 0
        func add(_ count: Int) throws {
            guard count >= 0, count <= inputBudget.maximumRequestOverheadByteCount - overhead else {
                throw HanlinPhotosValidation.invalid("request_overhead_byte_limit_exceeded")
            }
            overhead += count
        }
        func text(_ value: String?) throws { if let value { try add(value.utf8.count) } }
        func texts(_ values: [String]?) throws {
            if let values {
                try add(values.count)
                for value in values { try text(value) }
            }
        }

        try text(request.operation.rawValue); try text(request.accessLevel?.rawValue)
        try text(request.assetID); try texts(request.assetIDs)
        try text(request.albumID); try texts(request.albumIDs)
        try text(request.title); try text(request.titleContains)
        try text(request.originalResourceChoice); try texts(request.objectTypes)
        // Native change tokens remain opaque, securely unarchived by PhotoKit.
        // Their already-encoded bytes are metadata, bounded before Base64/Data.
        try text(request.changeTokenBase64)
        if let types = request.albumTypes {
            try add(types.count)
            for type in types { try text(type.rawValue) }
        }
        if let query = request.query {
            try texts(query.assetIDs); try texts(query.albumIDs)
            try text(query.burstIdentifier)
            try text(query.creationStart); try text(query.creationEnd)
            try text(query.modificationStart); try text(query.modificationEnd)
            if let types = query.mediaTypes {
                try add(types.count)
                for type in types { try text(type.rawValue) }
            }
            if let types = query.sourceTypes {
                try add(types.count)
                for type in types { try text(type.rawValue) }
            }
            if let sorts = query.sort {
                try add(sorts.count)
                for sort in sorts { try text(sort.key.rawValue) }
            }
        }
        if let fields = request.fields {
            try text(fields.creationDate); try text(fields.location?.timestamp)
            try text(fields.caption); try texts(fields.keywordsToAdd)
            try texts(fields.keywordsToRemove); try texts(fields.clearFields)
            try text(fields.originalResourceChoice)
        }
        if let options = request.imageOptions {
            try text(options.contentMode?.rawValue); try text(options.version?.rawValue)
            try text(options.format?.rawValue)
        }
        if let resource = request.resource {
            try text(resource.assetID); try text(resource.contentType); try text(resource.filename)
        }
        if let resources = request.resources {
            try add(resources.count)
            for resource in resources { try text(resource.filename); try text(resource.contentType) }
        }

        var inlineEncodedBytes = 0
        if let values = request.inputsBase64, !values.isEmpty {
            try inputBudget.validateInputCount(values.count)
            let maximumTotal = try inputBudget.maximumRequestByteCount() - inputBudget.maximumRequestOverheadByteCount
            let maximumOne = try HanlinAppleMediaInputBudget.encodedByteCount(for:
                min(inputBudget.maximumInlineInputByteCount,
                    min(inputBudget.maximumTotalInlineInputByteCount, inputBudget.maximumTotalSnapshotByteCount)))
            for value in values {
                let count = value.utf8.count
                guard count <= maximumOne else {
                    throw HanlinPhotosValidation.invalid("inline_input_byte_limit_exceeded")
                }
                guard count <= maximumTotal - inlineEncodedBytes else {
                    throw HanlinPhotosValidation.invalid("total_inline_input_byte_limit_exceeded")
                }
                inlineEncodedBytes += count
            }
        }
        return inlineEncodedBytes
    }

    /// The original service calls this only after its request, authorization,
    /// native resource-combination and content-type checks. Every input is
    /// prepared sequentially using the original coordinator; repeated inputs
    /// are charged again. The owning transaction cleans successful snapshots.
    static func prepareSnapshots(_ request: HanlinPhotosOperationRequest,
                                 inputs: [HanlinAppleResourceInput],
                                 inputBudget: HanlinAppleMediaInputBudget,
                                 checkCancellation: () throws -> Void = { try Task.checkCancellation() }) throws -> [HanlinAppleResourceSnapshot] {
        try checkCancellation()
        let inline = request.inputsBase64 ?? []
        let count = inputs.isEmpty ? inline.count : inputs.count
        guard request.operation == .createAsset, request.resources?.isEmpty == false,
              request.resources?.count == count, !(inputs.isEmpty == false && request.inputsBase64 != nil) else {
            throw HanlinPhotosValidation.invalid("choose_exactly_one_input_source_per_resource")
        }
        var admission = try HanlinAppleMediaInputAdmission(budget: inputBudget)
        try inputBudget.validateInputCount(count)
        var snapshots: [HanlinAppleResourceSnapshot] = []
        do {
            for index in 0..<count {
                try checkCancellation()
                let kind: HanlinAppleMediaInputAdmission.SourceKind
                if inputs.isEmpty { kind = .inline }
                else {
                    switch inputs[index] {
                    case .data: kind = .inline
                    case .fileURL: kind = .file
                    }
                }
                let maximum = try admission.maximumNextReadByteCount(for: kind)
                guard maximum > 0 else {
                    throw HanlinPhotosValidation.invalid("input_byte_budget_exhausted")
                }
                let input: HanlinAppleResourceInput
                if inputs.isEmpty { input = .data(try admission.inlineData(inline[index])) }
                else { input = inputs[index] }
                let snapshot = try HanlinAppleResourceAccess.snapshot(input, preservingFileExtension: true,
                    maximumByteCount: maximum, checkCancellation: checkCancellation)
                do {
                    let bytes: Int
                    switch snapshot.input {
                    case .data(let data): bytes = data.count
                    case .fileURL(let url):
                        guard let count = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize, count >= 0 else {
                            throw HanlinPhotosValidation.invalid("snapshot_byte_count_unavailable")
                        }
                        bytes = count
                    }
                    try admission.recordByteCount(bytes, kind: kind)
                    try checkCancellation()
                    snapshots.append(snapshot)
                } catch {
                    snapshot.cleanup()
                    throw error
                }
            }
            return snapshots
        } catch {
            for snapshot in snapshots { snapshot.cleanup() }
            throw error
        }
    }
}
