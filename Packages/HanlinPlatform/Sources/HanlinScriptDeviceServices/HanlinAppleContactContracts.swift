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

    var requestKeys: Set<String> {
        let fields: [String]
        switch self {
        case .authorizationStatus, .requestAccess: fields = []
        case .search:
            fields = ["groupIdentifier", "containerIdentifier", "query", "company", "phone", "email",
                      "birthdayMonth", "birthdayDay", "includeImage", "limit", "offset"]
        case .get: fields = ["identifier", "includeImage"]
        case .create: fields = ["item", "containerIdentifier", "includeImage"]
        case .update: fields = ["identifier", "item", "includeImage"]
        case .delete: fields = ["identifier"]
        case .listGroups, .listContainers: fields = ["containerIdentifier"]
        case .createGroup: fields = ["name", "containerIdentifier"]
        case .updateGroup: fields = ["groupIdentifier", "name"]
        case .deleteGroup: fields = ["groupIdentifier"]
        case .addToGroup, .removeFromGroup: fields = ["identifier", "groupIdentifier"]
        case .exportVCard: fields = ["identifiers"]
        case .importVCard: fields = ["vCardBase64", "containerIdentifier", "includeImage"]
        }
        return Set(fields + ["operation"])
    }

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

    public init(label: String? = nil, value: String) {
        self.label = label; self.value = value
    }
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

    public init(label: String? = nil, street: String? = nil, city: String? = nil,
                state: String? = nil, postalCode: String? = nil, country: String? = nil,
                isoCountryCode: String? = nil, subAdministrativeArea: String? = nil,
                subLocality: String? = nil) {
        self.label = label; self.street = street; self.city = city; self.state = state
        self.postalCode = postalCode; self.country = country; self.isoCountryCode = isoCountryCode
        self.subAdministrativeArea = subAdministrativeArea; self.subLocality = subLocality
    }
}

public struct HanlinContactBirthday: Codable, Hashable, Sendable {
    public var year: Int?
    public var month: Int
    public var day: Int

    public init(year: Int? = nil, month: Int, day: Int) {
        self.year = year; self.month = month; self.day = day
    }

    func validate() throws {
        var components = DateComponents()
        // Contacts permits an omitted year, including a February 29 birthday.
        components.year = year ?? 2000
        components.month = month; components.day = day
        guard components.isValidDate(in: Calendar(identifier: .gregorian)) else {
            throw HanlinAppleDeviceServiceError.invalidRequest("contact_birthday")
        }
    }

    var nativeValue: DateComponents {
        var components = DateComponents()
        components.year = year; components.month = month; components.day = day
        return components
    }
}

public enum HanlinContactType: String, Codable, CaseIterable, Sendable {
    case person, organization
}

public struct HanlinContactLabeledDate: Codable, Hashable, Sendable {
    public var label: String?
    public var value: HanlinContactBirthday

    public init(label: String? = nil, value: HanlinContactBirthday) {
        self.label = label; self.value = value
    }
}

/// Contacts requires month/day and a non-Gregorian calendar. The year and
/// leap-month flag remain optional; no Gregorian conversion loses their meaning.
public struct HanlinContactNonGregorianBirthday: Codable, Hashable, Sendable {
    public var calendarIdentifier: String
    public var year: Int?
    public var month: Int
    public var day: Int
    public var isLeapMonth: Bool?

    public init(calendarIdentifier: String, year: Int? = nil, month: Int, day: Int,
                isLeapMonth: Bool? = nil) {
        self.calendarIdentifier = calendarIdentifier; self.year = year
        self.month = month; self.day = day; self.isLeapMonth = isLeapMonth
    }

    static let calendars: [String: Calendar.Identifier] = [
        "buddhist": .buddhist, "chinese": .chinese, "coptic": .coptic,
        "ethiopicAmeteMihret": .ethiopicAmeteMihret, "ethiopicAmeteAlem": .ethiopicAmeteAlem,
        "hebrew": .hebrew, "indian": .indian, "islamic": .islamic,
        "islamicCivil": .islamicCivil, "japanese": .japanese, "persian": .persian,
        "republicOfChina": .republicOfChina, "islamicTabular": .islamicTabular,
        "islamicUmmAlQura": .islamicUmmAlQura
    ]

    public static var supportedCalendarIdentifiers: [String] { calendars.keys.sorted() }

    func validate() throws {
        guard let identifier = Self.calendars[calendarIdentifier] else {
            throw HanlinAppleDeviceServiceError.invalidRequest("contact_non_gregorian_calendar")
        }
        let calendar = Calendar(identifier: identifier)
        guard calendar.maximumRange(of: .month)?.contains(month) == true,
              calendar.maximumRange(of: .day)?.contains(day) == true else {
            throw HanlinAppleDeviceServiceError.invalidRequest("contact_non_gregorian_birthday")
        }
        // Without a year, calendar-specific leap dates are legal. With a year,
        // reject a day that Foundation would normalize into another date.
        if year != nil, !nativeValue.isValidDate(in: calendar) {
            throw HanlinAppleDeviceServiceError.invalidRequest("contact_non_gregorian_birthday")
        }
    }

    var nativeValue: DateComponents {
        var components = DateComponents()
        components.calendar = Self.calendars[calendarIdentifier].map(Calendar.init(identifier:))
        components.year = year; components.month = month; components.day = day
        components.isLeapMonth = isLeapMonth
        return components
    }

    init?(_ components: DateComponents) {
        guard let calendar = components.calendar,
              let name = Self.calendars.first(where: { $0.value == calendar.identifier })?.key,
              let month = components.month, let day = components.day else { return nil }
        self.init(calendarIdentifier: name, year: components.year, month: month, day: day,
                  isLeapMonth: components.isLeapMonth)
    }
}

public struct HanlinContactSocialProfile: Codable, Hashable, Sendable {
    public var label: String?
    public var urlString: String?
    public var username: String?
    public var userIdentifier: String?
    public var service: String?

    public init(label: String? = nil, urlString: String? = nil, username: String? = nil,
                userIdentifier: String? = nil, service: String? = nil) {
        self.label = label; self.urlString = urlString; self.username = username
        self.userIdentifier = userIdentifier; self.service = service
    }
}

public struct HanlinContactInstantMessageAddress: Codable, Hashable, Sendable {
    public var label: String?
    public var username: String
    public var service: String

    public init(label: String? = nil, username: String, service: String) {
        self.label = label; self.username = username; self.service = service
    }
}

public struct HanlinContactFields: Codable, Sendable {
    public var contactType: HanlinContactType?
    public var namePrefix: String?
    public var givenName: String?
    public var middleName: String?
    public var familyName: String?
    public var previousFamilyName: String?
    public var nameSuffix: String?
    public var nickname: String?
    public var phoneticGivenName: String?
    public var phoneticMiddleName: String?
    public var phoneticFamilyName: String?
    public var organizationName: String?
    public var phoneticOrganizationName: String?
    public var departmentName: String?
    public var jobTitle: String?
    public var phones: [HanlinContactLabeledText]?
    public var emails: [HanlinContactLabeledText]?
    public var urls: [HanlinContactLabeledText]?
    public var postalAddresses: [HanlinContactPostalAddress]?
    public var birthday: HanlinContactBirthday?
    public var nonGregorianBirthday: HanlinContactNonGregorianBirthday?
    public var dates: [HanlinContactLabeledDate]?
    public var relations: [HanlinContactLabeledText]?
    public var socialProfiles: [HanlinContactSocialProfile]?
    public var instantMessageAddresses: [HanlinContactInstantMessageAddress]?
    public var imageBase64: String?
    public var clearFields: [String]?

    public init() {}

    public static let writableNames: Set<String> = [
        "contactType", "namePrefix", "givenName", "middleName", "familyName", "previousFamilyName", "nameSuffix", "nickname",
        "phoneticGivenName", "phoneticMiddleName", "phoneticFamilyName",
        "organizationName", "phoneticOrganizationName", "departmentName", "jobTitle", "phones", "emails", "urls",
        "postalAddresses", "birthday", "nonGregorianBirthday", "dates", "relations", "socialProfiles",
        "instantMessageAddresses", "imageBase64", "clearFields"
    ]

    public func validate() throws {
        try validate(inputBudget: .standard)
    }

    public func validate(inputBudget: HanlinAppleContactsInputBudget) throws {
        try inputBudget.validateFields(self)
        try birthday?.validate()
        try nonGregorianBirthday?.validate()
        for date in dates ?? [] { try date.value.validate() }
        if let imageBase64 { _ = try inputBudget.imageData(imageBase64) }
        if let clearFields, !Set(clearFields).isSubset(of: Self.writableNames.subtracting(["clearFields", "contactType"])) {
            throw HanlinAppleDeviceServiceError.invalidRequest("contact_clear_fields")
        }
        if let clearFields, !clearFields.isEmpty {
            let supplied: [String: Bool] = [
                "contactType": contactType != nil,
                "namePrefix": namePrefix != nil,
                "givenName": givenName != nil,
                "middleName": middleName != nil,
                "familyName": familyName != nil,
                "previousFamilyName": previousFamilyName != nil,
                "nameSuffix": nameSuffix != nil,
                "nickname": nickname != nil,
                "phoneticGivenName": phoneticGivenName != nil,
                "phoneticMiddleName": phoneticMiddleName != nil,
                "phoneticFamilyName": phoneticFamilyName != nil,
                "organizationName": organizationName != nil,
                "phoneticOrganizationName": phoneticOrganizationName != nil,
                "departmentName": departmentName != nil,
                "jobTitle": jobTitle != nil,
                "phones": phones != nil,
                "emails": emails != nil,
                "urls": urls != nil,
                "postalAddresses": postalAddresses != nil,
                "birthday": birthday != nil,
                "nonGregorianBirthday": nonGregorianBirthday != nil,
                "dates": dates != nil,
                "relations": relations != nil,
                "socialProfiles": socialProfiles != nil,
                "instantMessageAddresses": instantMessageAddresses != nil,
                "imageBase64": imageBase64 != nil
            ]
            guard clearFields.allSatisfy({ supplied[$0] != true }) else {
                throw HanlinAppleDeviceServiceError.invalidRequest("contact_patch_conflicting_clear_and_value")
            }
        }
        for value in (phones ?? []) + (emails ?? []) + (urls ?? []) + (relations ?? []) {
            guard !value.value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw HanlinAppleDeviceServiceError.invalidRequest("empty_contact_labeled_value")
            }
        }
        for value in instantMessageAddresses ?? [] {
            guard !value.username.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  !value.service.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw HanlinAppleDeviceServiceError.invalidRequest("contact_instant_message_address")
            }
        }
    }
}

public struct HanlinContactOperationRequest: Codable, Sendable {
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

    public init(operation: HanlinContactOperation, identifier: String? = nil, identifiers: [String]? = nil,
                groupIdentifier: String? = nil, containerIdentifier: String? = nil,
                query: String? = nil, company: String? = nil, phone: String? = nil, email: String? = nil,
                birthdayMonth: Int? = nil, birthdayDay: Int? = nil, name: String? = nil,
                includeImage: Bool? = nil, limit: Int? = nil, offset: Int? = nil,
                item: HanlinContactFields? = nil, vCardBase64: String? = nil) {
        self.operation = operation; self.identifier = identifier; self.identifiers = identifiers
        self.groupIdentifier = groupIdentifier; self.containerIdentifier = containerIdentifier
        self.query = query; self.company = company; self.phone = phone; self.email = email
        self.birthdayMonth = birthdayMonth; self.birthdayDay = birthdayDay; self.name = name
        self.includeImage = includeImage; self.limit = limit; self.offset = offset
        self.item = item; self.vCardBase64 = vCardBase64
    }

    public static func decode(_ json: String) throws -> Self {
        try decode(json, inputBudget: .standard)
    }

    public static func decode(_ json: String, inputBudget: HanlinAppleContactsInputBudget) throws -> Self {
        try inputBudget.validateWireByteCount(json.utf8.count)
        let data = Data(json.utf8)
        guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              !object.values.contains(where: { $0 is NSNull }),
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
            let labeledKeys: Set<String> = ["label", "value"]
            let postalKeys: Set<String> = ["label", "street", "city", "state", "postalCode", "country",
                                           "isoCountryCode", "subAdministrativeArea", "subLocality"]
            let nestedKeys: [String: Set<String>] = [
                "phones": labeledKeys, "emails": labeledKeys, "urls": labeledKeys,
                "relations": labeledKeys, "postalAddresses": postalKeys,
                "dates": ["label", "value"],
                "socialProfiles": ["label", "urlString", "username", "userIdentifier", "service"],
                "instantMessageAddresses": ["label", "username", "service"]
            ]
            for (key, keys) in nestedKeys {
                if let raw = fields[key] {
                    guard let entries = raw as? [[String: Any]],
                          entries.allSatisfy({ value in
                              Set(value.keys).isSubset(of: keys)
                                  && !value.values.contains(where: { $0 is NSNull })
                          }) else {
                        throw HanlinAppleDeviceServiceError.invalidRequest("contact_nested_fields")
                    }
                    if key == "dates" {
                        for entry in entries {
                            guard let date = entry["value"] as? [String: Any],
                                  Set(date.keys).isSubset(of: ["year", "month", "day"]),
                                  !date.values.contains(where: { $0 is NSNull }) else {
                                throw HanlinAppleDeviceServiceError.invalidRequest("contact_date_fields")
                            }
                        }
                    }
                }
            }
            if let raw = fields["birthday"] {
                guard let birthday = raw as? [String: Any],
                      Set(birthday.keys).isSubset(of: ["year", "month", "day"]),
                      !birthday.values.contains(where: { $0 is NSNull }) else {
                    throw HanlinAppleDeviceServiceError.invalidRequest("contact_birthday_fields")
                }
            }
            if let raw = fields["nonGregorianBirthday"] {
                guard let birthday = raw as? [String: Any],
                      Set(birthday.keys).isSubset(of: ["calendarIdentifier", "year", "month", "day", "isLeapMonth"]),
                      !birthday.values.contains(where: { $0 is NSNull }) else {
                    throw HanlinAppleDeviceServiceError.invalidRequest("contact_non_gregorian_birthday_fields")
                }
            }
        }
        let request = try JSONDecoder().decode(Self.self, from: data)
        guard Set(object.keys).isSubset(of: request.operation.requestKeys) else {
            throw HanlinAppleDeviceServiceError.invalidRequest("contact_fields_not_applicable_to_operation")
        }
        try request.validate(inputBudget: inputBudget)
        return request
    }

    public func validate() throws {
        try validate(inputBudget: .standard)
    }

    public func validate(inputBudget: HanlinAppleContactsInputBudget) throws {
        // Preserve the original direct typed path. No JSON is constructed merely
        // to measure a wire representation that this entry point does not use.
        try inputBudget.validateInput(self)
        let supplied: [String: Bool] = [
            "identifier": identifier != nil,
            "identifiers": identifiers != nil,
            "groupIdentifier": groupIdentifier != nil,
            "containerIdentifier": containerIdentifier != nil,
            "query": query != nil,
            "company": company != nil,
            "phone": phone != nil,
            "email": email != nil,
            "birthdayMonth": birthdayMonth != nil,
            "birthdayDay": birthdayDay != nil,
            "name": name != nil,
            "includeImage": includeImage != nil,
            "limit": limit != nil,
            "offset": offset != nil,
            "item": item != nil,
            "vCardBase64": vCardBase64 != nil
        ]
        let fields = Set(supplied.filter { $0.value }.map(\.key)).union(["operation"])
        guard fields.isSubset(of: operation.requestKeys) else {
            throw HanlinAppleDeviceServiceError.invalidRequest("contact_fields_not_applicable_to_operation")
        }
        func nonempty(_ value: String?) -> Bool {
            !(value?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
        }
        for value in [identifier, groupIdentifier, containerIdentifier].compactMap({ $0 }) + (identifiers ?? []) {
            guard nonempty(value) else { throw HanlinAppleDeviceServiceError.invalidRequest("empty_contact_identifier") }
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
        if operation == .importVCard {
            guard nonempty(vCardBase64) else {
                throw HanlinAppleDeviceServiceError.invalidRequest("contact_vcard_required")
            }
            _ = try inputBudget.vCardData(vCardBase64 ?? "")
        }
        guard limit.map({ $0 > 0 }) ?? true, offset.map({ $0 >= 0 }) ?? true,
              birthdayMonth.map({ (1...12).contains($0) }) ?? true,
              birthdayDay.map({ (1...31).contains($0) }) ?? true else {
            throw HanlinAppleDeviceServiceError.invalidRequest("contact_filter_or_pagination")
        }
        try item?.validate(inputBudget: inputBudget)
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
