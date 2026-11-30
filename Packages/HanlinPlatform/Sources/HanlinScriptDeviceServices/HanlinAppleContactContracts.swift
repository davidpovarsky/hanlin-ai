import Foundation

public enum HanlinContactOperation: String, Codable, CaseIterable, Sendable {
    case authorizationStatus = "authorization_status"
    case requestAccess = "request_access"
    case search, get, create, update, delete
    case listGroups = "list_groups"
    case createGroup = "create_group"
    case updateGroup = "update_group"
    case deleteGroup = "delete_group"
    case addToGroup = "add_to_group"
    case removeFromGroup = "remove_from_group"
    case listContainers = "list_containers"
    case exportVCard = "export_vcard"
    case importVCard = "import_vcard"

    public var changesData: Bool {
        switch self {
        case .create, .update, .delete, .createGroup, .updateGroup, .deleteGroup,
             .addToGroup, .removeFromGroup, .importVCard: true
        default: false
        }
    }
}

public struct HanlinContactLabeledText: Codable, Hashable, Sendable {
    public var label: String?
    public var value: String
}

public struct HanlinContactPostalAddress: Codable, Hashable, Sendable {
    public var label: String?
    public var street: String?
    public var city: String?
    public var state: String?
    public var postalCode: String?
    public var country: String?
    public var isoCountryCode: String?
    public var subAdministrativeArea: String?
    public var subLocality: String?
}

public struct HanlinContactBirthday: Codable, Hashable, Sendable {
    public var year: Int?
    public var month: Int
    public var day: Int
}

public struct HanlinContactFields: Codable, Sendable {
    public var namePrefix: String?
    public var givenName: String?
    public var middleName: String?
    public var familyName: String?
    public var nameSuffix: String?
    public var nickname: String?
    public var phoneticGivenName: String?
    public var phoneticMiddleName: String?
    public var phoneticFamilyName: String?
    public var organizationName: String?
    public var departmentName: String?
    public var jobTitle: String?
    public var phones: [HanlinContactLabeledText]?
    public var emails: [HanlinContactLabeledText]?
    public var urls: [HanlinContactLabeledText]?
    public var postalAddresses: [HanlinContactPostalAddress]?
    public var birthday: HanlinContactBirthday?
    public var imageBase64: String?
    public var clearFields: [String]?

    public init() {}

    public static let writableNames: Set<String> = [
        "namePrefix", "givenName", "middleName", "familyName", "nameSuffix", "nickname",
        "phoneticGivenName", "phoneticMiddleName", "phoneticFamilyName",
        "organizationName", "departmentName", "jobTitle", "phones", "emails", "urls",
        "postalAddresses", "birthday", "imageBase64", "clearFields"
    ]

    public func validate() throws {
        if let birthday {
            var components = DateComponents()
            components.year = birthday.year ?? 2000
            components.month = birthday.month
            components.day = birthday.day
            guard components.isValidDate(in: Calendar(identifier: .gregorian)) else {
                throw HanlinAppleDeviceServiceError.invalidRequest("contact_birthday")
            }
        }
        if let imageBase64, Data(base64Encoded: imageBase64) == nil {
            throw HanlinAppleDeviceServiceError.invalidRequest("contact_image_base64")
        }
        if let clearFields, !Set(clearFields).isSubset(of: Self.writableNames.subtracting(["clearFields"])) {
            throw HanlinAppleDeviceServiceError.invalidRequest("contact_clear_fields")
        }
        for value in (phones ?? []) + (emails ?? []) + (urls ?? []) {
            guard !value.value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw HanlinAppleDeviceServiceError.invalidRequest("empty_contact_labeled_value")
            }
        }
    }
}

public struct HanlinContactOperationRequest: Decodable, Sendable {
    public var operation: HanlinContactOperation
    public var identifier: String?
    public var identifiers: [String]?
    public var groupIdentifier: String?
    public var containerIdentifier: String?
    public var query: String?
    public var company: String?
    public var phone: String?
    public var email: String?
    public var birthdayMonth: Int?
    public var birthdayDay: Int?
    public var name: String?
    public var includeImage: Bool?
    public var limit: Int?
    public var offset: Int?
    public var item: HanlinContactFields?
    public var vCardBase64: String?

    public static func decode(_ json: String) throws -> Self {
        let data = Data(json.utf8)
        guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              Set(object.keys).isSubset(of: [
                "operation", "identifier", "identifiers", "groupIdentifier", "containerIdentifier",
                "query", "company", "phone", "email", "birthdayMonth", "birthdayDay", "name",
                "includeImage", "limit", "offset", "item", "vCardBase64"
              ]) else { throw HanlinAppleDeviceServiceError.invalidRequest("contact_request_fields") }
        if let fields = object["item"] as? [String: Any] {
            guard Set(fields.keys).isSubset(of: HanlinContactFields.writableNames),
                  !fields.values.contains(where: { $0 is NSNull }) else {
                throw HanlinAppleDeviceServiceError.invalidRequest("contact_item_fields")
            }
        }
        let request = try JSONDecoder().decode(Self.self, from: data)
        try request.validate()
        return request
    }

    public func validate() throws {
        func nonempty(_ value: String?) -> Bool {
            !(value?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
        }
        if [.get, .update, .delete, .addToGroup, .removeFromGroup].contains(operation), !nonempty(identifier) {
            throw HanlinAppleDeviceServiceError.invalidRequest("contact_identifier_required")
        }
        if [.updateGroup, .deleteGroup, .addToGroup, .removeFromGroup].contains(operation), !nonempty(groupIdentifier) {
            throw HanlinAppleDeviceServiceError.invalidRequest("contact_group_identifier_required")
        }
        if [.createGroup, .updateGroup].contains(operation), !nonempty(name) {
            throw HanlinAppleDeviceServiceError.invalidRequest("contact_group_name_required")
        }
        if [.create, .update].contains(operation), item == nil {
            throw HanlinAppleDeviceServiceError.invalidRequest("contact_item_required")
        }
        if item != nil && ![.create, .update].contains(operation) {
            throw HanlinAppleDeviceServiceError.invalidRequest("contact_item_not_applicable")
        }
        if operation == .exportVCard, identifiers?.isEmpty ?? true {
            throw HanlinAppleDeviceServiceError.invalidRequest("contact_identifiers_required")
        }
        if operation == .importVCard,
           !nonempty(vCardBase64) || Data(base64Encoded: vCardBase64 ?? "") == nil {
            throw HanlinAppleDeviceServiceError.invalidRequest("contact_vcard_required")
        }
        guard limit.map({ $0 > 0 }) ?? true, offset.map({ $0 >= 0 }) ?? true,
              birthdayMonth.map({ (1...12).contains($0) }) ?? true,
              birthdayDay.map({ (1...31).contains($0) }) ?? true else {
            throw HanlinAppleDeviceServiceError.invalidRequest("contact_filter_or_pagination")
        }
        try item?.validate()
    }
}

public struct HanlinAppleContactValue: Codable, Sendable {
    public var identifier: String
    public var displayName: String
    public var contactType: String
    public var imageAvailable: Bool
    public var fields: HanlinContactFields
}

public struct HanlinAppleContactGroup: Codable, Hashable, Sendable {
    public var identifier: String
    public var name: String
}

public struct HanlinAppleContactContainer: Codable, Hashable, Sendable {
    public var identifier: String
    public var name: String
    public var type: Int
    public var isDefault: Bool
}

public struct HanlinContactOperationResult: Codable, Sendable {
    public var operation: HanlinContactOperation
    public var committed: Bool
    public var authorizationStatus: String
    public var contacts: [HanlinAppleContactValue]
    public var groups: [HanlinAppleContactGroup]
    public var containers: [HanlinAppleContactContainer]
    public var totalCount: Int?
    public var truncated: Bool?
    public var vCardBase64: String?
    public var affectedIdentifiers: [String]
    public var verificationWarning: String?

    public init(operation: HanlinContactOperation, committed: Bool = false, authorizationStatus: String,
                contacts: [HanlinAppleContactValue] = [], groups: [HanlinAppleContactGroup] = [],
                containers: [HanlinAppleContactContainer] = [], totalCount: Int? = nil, truncated: Bool? = nil,
                vCardBase64: String? = nil, affectedIdentifiers: [String] = [], verificationWarning: String? = nil) {
        self.operation = operation; self.committed = committed; self.authorizationStatus = authorizationStatus
        self.contacts = contacts; self.groups = groups; self.containers = containers
        self.totalCount = totalCount; self.truncated = truncated; self.vCardBase64 = vCardBase64
        self.affectedIdentifiers = affectedIdentifiers; self.verificationWarning = verificationWarning
    }
}
