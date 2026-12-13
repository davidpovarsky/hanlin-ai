import Foundation

extension HanlinAppleCapabilityCatalog {
    static var contactOperations: [HanlinAppleCapabilityDescriptor] {
        let labeled = object(["label": string, "value": string], required: ["value"])
        let postal = object([
            "label": string, "street": string, "city": string, "state": string,
            "postalCode": string, "country": string, "isoCountryCode": string,
            "subAdministrativeArea": string, "subLocality": string
        ])
        var itemProperties: [String: Any] = [:]
        for key in ["namePrefix", "givenName", "middleName", "familyName", "previousFamilyName", "nameSuffix", "nickname",
                    "phoneticGivenName", "phoneticMiddleName", "phoneticFamilyName",
                    "organizationName", "phoneticOrganizationName", "departmentName", "jobTitle", "imageBase64"] {
            itemProperties[key] = string
        }
        itemProperties["contactType"] = ["type": "string", "enum": HanlinContactType.allCases.map(\.rawValue)]
        for key in ["phones", "emails", "urls", "relations"] {
            itemProperties[key] = ["type": "array", "items": labeled]
        }
        itemProperties["postalAddresses"] = ["type": "array", "items": postal]
        let birthday = object([
            "year": integer, "month": ["type": "integer", "minimum": 1, "maximum": 12],
            "day": ["type": "integer", "minimum": 1, "maximum": 31]
        ], required: ["month", "day"])
        itemProperties["birthday"] = birthday
        itemProperties["nonGregorianBirthday"] = object([
            "calendarIdentifier": ["type": "string", "enum": HanlinContactNonGregorianBirthday.supportedCalendarIdentifiers],
            "year": integer, "month": integer, "day": integer, "isLeapMonth": boolean
        ], required: ["calendarIdentifier", "month", "day"])
        itemProperties["dates"] = ["type": "array", "items": object([
            "label": string, "value": birthday
        ], required: ["value"])]
        itemProperties["socialProfiles"] = ["type": "array", "items": object([
            "label": string, "urlString": string, "username": string, "userIdentifier": string, "service": string
        ])]
        itemProperties["instantMessageAddresses"] = ["type": "array", "items": object([
            "label": string, "username": ["type": "string", "minLength": 1],
            "service": ["type": "string", "minLength": 1]
        ], required: ["username", "service"])]
        itemProperties["clearFields"] = ["type": "array", "items": [
            "type": "string", "enum": HanlinContactFields.writableNames.subtracting(["clearFields", "contactType"]).sorted()
        ]]
        let item = object(itemProperties)
        let contact = object([
            "identifier": string, "displayName": string, "contactType": ["enum": ["person", "organization"]],
            "imageAvailable": boolean, "fields": item
        ], required: ["identifier", "displayName", "contactType", "imageAvailable", "fields"])
        let group = object(["identifier": string, "name": string], required: ["identifier", "name"])
        let container = object(["identifier": string, "name": string, "type": integer, "isDefault": boolean],
                               required: ["identifier", "name", "type", "isDefault"])
        return HanlinContactOperation.allCases.map { operation in
            var properties: [String: Any] = [
                "operation": ["type": "string", "const": operation.rawValue],
                "identifier": string, "identifiers": ["type": "array", "minItems": 1, "items": string],
                "groupIdentifier": string, "containerIdentifier": string,
                "query": string, "company": string, "phone": string, "email": string,
                "birthdayMonth": ["type": "integer", "minimum": 1, "maximum": 12],
                "birthdayDay": ["type": "integer", "minimum": 1, "maximum": 31],
                "name": string, "includeImage": ["type": "boolean", "default": false],
                "limit": ["type": "integer", "minimum": 1, "default": 200],
                "offset": ["type": "integer", "minimum": 0, "default": 0],
                "item": item, "vCardBase64": string
            ]
            var required = ["operation"]
            if [.get, .update, .delete, .addToGroup, .removeFromGroup].contains(operation) { required.append("identifier") }
            if [.updateGroup, .deleteGroup, .addToGroup, .removeFromGroup].contains(operation) { required.append("groupIdentifier") }
            if [.createGroup, .updateGroup].contains(operation) { required.append("name") }
            if [.create, .update].contains(operation) { required.append("item") }
            if operation == .exportVCard { required.append("identifiers") }
            if operation == .importVCard { required.append("vCardBase64") }
            properties = properties.filter { operation.requestKeys.contains($0.key) }
            let response = object([
                "operation": ["type": "string", "const": operation.rawValue],
                "committed": boolean, "authorizationStatus": string,
                "contacts": ["type": "array", "items": contact],
                "groups": ["type": "array", "items": group],
                "containers": ["type": "array", "items": container],
                "totalCount": integer, "truncated": boolean, "vCardBase64": string,
                "affectedIdentifiers": ["type": "array", "items": string],
                "verificationWarning": string
            ], required: ["operation", "committed", "authorizationStatus", "contacts", "groups", "containers", "affectedIdentifiers"])
            var entry = descriptor(
                operationID: "contacts." + operation.rawValue, family: "contacts", framework: "Contacts",
                english: "Contacts: " + operation.rawValue.replacingOccurrences(of: "_", with: " "),
                hebrew: "אנשי קשר: " + contactHebrewName(operation),
                request: object(properties, required: required), response: response,
                swiftSymbol: "HanlinAppleContactsService.execute(_: HanlinContactOperationRequest)",
                sourceFile: "HanlinAppleContactsService.swift",
                sideEffect: operation.changesData ? (operation == .delete || operation == .deleteGroup ? "delete" : "write") :
                    (operation == .requestAccess ? "requestPermission" : "read"),
                usageDescriptions: operation == .authorizationStatus ? [] : ["NSContactsUsageDescription"],
                requiresPermission: operation != .authorizationStatus,
                limitations: [
                    "Limited authorization returns only contacts the user shared with the host.",
                    "The Contacts notes entitlement is not assumed; this contract does not fetch the restricted notes key.",
                    "Names, contact type, addresses, Gregorian dates, non-Gregorian birthday, relations, social profiles and IM addresses use the same typed Swift fields.",
                    "contactType is person or organization and cannot be cleared; an omitted value preserves it. Non-Gregorian birthdays retain the native calendar and optional leap-month flag.",
                    "Mutations use exact contact/group identifiers; a missing update target is never replaced with a new contact.",
                    "Absent patch fields preserve existing values; clearFields explicitly clears them. Null, unknown nested fields, and conflicting set/clear requests are rejected.",
                    "vCard import adds the requested records; it does not merge potential duplicates automatically.",
                    "A post-commit readback failure is returned as verificationWarning with committed=true, not an invitation to retry the write."
                ]
            )
            entry.documentationURLs = [
                "https://developer.apple.com/documentation/contacts/cncontactstore",
                "https://developer.apple.com/documentation/contacts/cncontact",
                "https://developer.apple.com/documentation/contacts/cncontact/nongregorianbirthday",
                "https://developer.apple.com/documentation/contacts/cnsaverequest",
                "https://developer.apple.com/documentation/contacts/cncontactvcardserialization"
            ]
            entry.presentation = ["activity": "contacts", "result": "contact/group/container cards",
                                       "composer": "query/contact/group/container parameters",
                                       "open": "CNContactViewController for the exact verified contact"]
            return entry
        }
    }

    private static func contactHebrewName(_ operation: HanlinContactOperation) -> String {
        switch operation {
        case .authorizationStatus: "בדיקת הרשאה"
        case .requestAccess: "בקשת גישה"
        case .search: "חיפוש"
        case .get: "קריאה לפי מזהה"
        case .create: "יצירה"
        case .update: "עדכון"
        case .delete: "מחיקה"
        case .listGroups: "רשימת קבוצות"
        case .createGroup: "יצירת קבוצה"
        case .updateGroup: "עדכון קבוצה"
        case .deleteGroup: "מחיקת קבוצה"
        case .addToGroup: "הוספה לקבוצה"
        case .removeFromGroup: "הסרה מקבוצה"
        case .listContainers: "רשימת חשבונות"
        case .exportVCard: "ייצוא vCard"
        case .importVCard: "ייבוא vCard"
        }
    }
}
