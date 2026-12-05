import Foundation

/// Trusted input admission for the original Contacts API. This value is never
/// decoded from model JSON. Native vCard parsing can allocate within the admitted
/// byte count before its separate, post-parse contact-count check.
public struct HanlinAppleContactsInputBudget: Sendable {
    public var maximumStringUTF8Bytes: Int
    public var maximumTotalStringUTF8Bytes: Int
    public var maximumCollectionElements: Int
    public var maximumImageDataBytes: Int
    public var maximumVCardDataBytes: Int
    public var maximumImportedContacts: Int
    public var maximumRequestJSONBytes: Int

    public static let standard = Self()

    public init(
        maximumStringUTF8Bytes: Int = 1_048_576,
        maximumTotalStringUTF8Bytes: Int = 8_388_608,
        maximumCollectionElements: Int = 65_536,
        maximumImageDataBytes: Int = 16_777_216,
        maximumVCardDataBytes: Int = 16_777_216,
        maximumImportedContacts: Int = 4_096,
        maximumRequestJSONBytes: Int = 134_217_728
    ) {
        self.maximumStringUTF8Bytes = maximumStringUTF8Bytes
        self.maximumTotalStringUTF8Bytes = maximumTotalStringUTF8Bytes
        self.maximumCollectionElements = maximumCollectionElements
        self.maximumImageDataBytes = maximumImageDataBytes
        self.maximumVCardDataBytes = maximumVCardDataBytes
        self.maximumImportedContacts = maximumImportedContacts
        self.maximumRequestJSONBytes = maximumRequestJSONBytes
    }

    public func validate() throws {
        guard maximumStringUTF8Bytes > 0, maximumTotalStringUTF8Bytes > 0,
              maximumCollectionElements > 0, maximumImageDataBytes > 0,
              maximumVCardDataBytes > 0, maximumImportedContacts > 0,
              maximumRequestJSONBytes > 0 else {
            throw HanlinAppleDeviceServiceError.invalidRequest("contact_invalid_input_budget")
        }
        _ = try encodedByteCeiling(maximumImageDataBytes)
        _ = try encodedByteCeiling(maximumVCardDataBytes)
    }

    /// The original Host can admit a known Contacts envelope before allocating
    /// Data or parsing JSON. This does not grant permissions or select an operation.
    public func validateWireByteCount(_ count: Int) throws {
        try validate()
        guard count >= 0, count <= maximumRequestJSONBytes else {
            throw HanlinAppleDeviceServiceError.invalidRequest("contact_request_byte_limit_exceeded")
        }
    }

    func validateInput(_ request: HanlinContactOperationRequest) throws {
        try validate()
        var ledger = Ledger(budget: self)
        for value in [request.identifier, request.groupIdentifier, request.containerIdentifier,
                      request.query, request.company, request.phone, request.email, request.name] {
            try ledger.string(value)
        }
        try ledger.strings(request.identifiers)
        if let fields = request.item { try ledger.fields(fields) }
        if let vCard = request.vCardBase64 {
            try validateEncodedByteCount(vCard.utf8.count, decodedLimit: maximumVCardDataBytes,
                                         reason: "contact_vcard_byte_limit_exceeded")
        }
    }

    func validateFields(_ fields: HanlinContactFields) throws {
        try validate()
        var ledger = Ledger(budget: self)
        try ledger.fields(fields)
    }

    func imageData(_ value: String) throws -> Data {
        try decodedData(value, maximum: maximumImageDataBytes,
                        invalidReason: "contact_image_base64",
                        limitReason: "contact_image_byte_limit_exceeded")
    }

    func vCardData(_ value: String, invalidReason: String = "contact_vcard_required") throws -> Data {
        try decodedData(value, maximum: maximumVCardDataBytes,
                        invalidReason: invalidReason,
                        limitReason: "contact_vcard_byte_limit_exceeded")
    }

    func validateImportedContactCount(_ count: Int) throws {
        try validate()
        guard count >= 0, count <= maximumImportedContacts else {
            throw HanlinAppleDeviceServiceError.invalidRequest("contact_import_count_limit_exceeded")
        }
    }

    private func decodedData(_ value: String, maximum: Int,
                             invalidReason: String, limitReason: String) throws -> Data {
        try validate()
        try validateEncodedByteCount(value.utf8.count, decodedLimit: maximum, reason: limitReason)
        // Keep Foundation's original strict Base64 rules, including empty image
        // data. Request validation separately requires a nonempty vCard string.
        guard let data = Data(base64Encoded: value) else {
            throw HanlinAppleDeviceServiceError.invalidRequest(invalidReason)
        }
        guard data.count <= maximum else {
            throw HanlinAppleDeviceServiceError.invalidRequest(limitReason)
        }
        return data
    }

    private func validateEncodedByteCount(_ count: Int, decodedLimit: Int, reason: String) throws {
        guard count <= (try encodedByteCeiling(decodedLimit)) else {
            throw HanlinAppleDeviceServiceError.invalidRequest(reason)
        }
    }

    private func encodedByteCeiling(_ decodedBytes: Int) throws -> Int {
        // ceil(n / 3) * 4, without evaluating n + 2 or an unchecked product.
        let (groups, addOverflow) = (decodedBytes / 3).addingReportingOverflow(decodedBytes % 3 == 0 ? 0 : 1)
        let (encodedBytes, multiplyOverflow) = groups.multipliedReportingOverflow(by: 4)
        guard decodedBytes > 0, !addOverflow, !multiplyOverflow else {
            throw HanlinAppleDeviceServiceError.invalidRequest("contact_invalid_input_budget")
        }
        return encodedBytes
    }

    private struct Ledger {
        let budget: HanlinAppleContactsInputBudget
        var stringBytes = 0
        var collectionElements = 0

        mutating func string(_ value: String?) throws {
            guard let value else { return }
            let count = value.utf8.count
            guard count <= budget.maximumStringUTF8Bytes else {
                throw HanlinAppleDeviceServiceError.invalidRequest("contact_string_byte_limit_exceeded")
            }
            guard count <= budget.maximumTotalStringUTF8Bytes - stringBytes else {
                throw HanlinAppleDeviceServiceError.invalidRequest("contact_total_string_byte_limit_exceeded")
            }
            stringBytes += count
        }

        mutating func elements(_ count: Int) throws {
            guard count <= budget.maximumCollectionElements - collectionElements else {
                throw HanlinAppleDeviceServiceError.invalidRequest("contact_collection_limit_exceeded")
            }
            collectionElements += count
        }

        mutating func strings(_ values: [String]?) throws {
            guard let values else { return }
            try elements(values.count)
            for value in values { try string(value) }
        }

        mutating func labeledTexts(_ values: [HanlinContactLabeledText]?) throws {
            guard let values else { return }
            try elements(values.count)
            for value in values {
                try string(value.label)
                try string(value.value)
            }
        }

        mutating func fields(_ fields: HanlinContactFields) throws {
            for value in [fields.namePrefix, fields.givenName, fields.middleName, fields.familyName,
                          fields.previousFamilyName, fields.nameSuffix, fields.nickname,
                          fields.phoneticGivenName, fields.phoneticMiddleName, fields.phoneticFamilyName,
                          fields.organizationName, fields.phoneticOrganizationName,
                          fields.departmentName, fields.jobTitle] {
                try string(value)
            }
            try labeledTexts(fields.phones)
            try labeledTexts(fields.emails)
            try labeledTexts(fields.urls)
            try labeledTexts(fields.relations)
            if let addresses = fields.postalAddresses {
                try elements(addresses.count)
                for address in addresses {
                    for value in [address.label, address.street, address.city, address.state,
                                  address.postalCode, address.country, address.isoCountryCode,
                                  address.subAdministrativeArea, address.subLocality] {
                        try string(value)
                    }
                }
            }
            try string(fields.nonGregorianBirthday?.calendarIdentifier)
            if let dates = fields.dates {
                try elements(dates.count)
                for date in dates { try string(date.label) }
            }
            if let profiles = fields.socialProfiles {
                try elements(profiles.count)
                for profile in profiles {
                    for value in [profile.label, profile.urlString, profile.username,
                                  profile.userIdentifier, profile.service] {
                        try string(value)
                    }
                }
            }
            if let addresses = fields.instantMessageAddresses {
                try elements(addresses.count)
                for address in addresses {
                    try string(address.label)
                    try string(address.username)
                    try string(address.service)
                }
            }
            try strings(fields.clearFields)
            if let image = fields.imageBase64 {
                try budget.validateEncodedByteCount(image.utf8.count,
                    decodedLimit: budget.maximumImageDataBytes,
                    reason: "contact_image_byte_limit_exceeded")
            }
        }
    }
}
