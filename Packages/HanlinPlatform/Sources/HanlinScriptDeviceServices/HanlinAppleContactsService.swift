#if canImport(Contacts)
import Contacts
import Foundation

/// One Contacts implementation shared by native tools, code and SDK consumers.
/// Store I/O is isolated from the main actor; only Apple's permission request may
/// present a system prompt.
public actor HanlinAppleContactsService {
    private let store: CNContactStore

    public init(store: CNContactStore = CNContactStore()) { self.store = store }

    public nonisolated static var authorizationStatus: String {
        switch CNContactStore.authorizationStatus(for: .contacts) {
        case .notDetermined: "notDetermined"
        case .restricted: "restricted"
        case .denied: "denied"
        case .authorized: "authorized"
        case .limited: "limited"
        @unknown default: "unknown"
        }
    }

    /// Fetches one exact native contact for the original visible Contacts UI.
    /// Required keys are native Apple descriptors, never decoded wire values.
    /// Unlike execute(_:), this path can never request system authorization.
    public func contactForNativePresentation(
        _ request: HanlinAppleContactPresentationRequest,
        keysToFetch: sending [CNKeyDescriptor]
    ) throws -> sending CNContact {
        try Task.checkCancellation()
        try Self.requireNativePresentationAuthorization(CNContactStore.authorizationStatus(for: .contacts))
        guard !keysToFetch.isEmpty else {
            throw HanlinAppleContactPresentationError.missingRequiredKeys
        }
        let contact = try store.unifiedContact(withIdentifier: request.identifier, keysToFetch: keysToFetch)
        try Task.checkCancellation()
        try Self.requireNativePresentationAuthorization(CNContactStore.authorizationStatus(for: .contacts))
        // A unified lookup may resolve a linked or replaced record. Do not show
        // another identifier merely because it has the same name or linkage.
        try request.validateNativeContact(contact, requiredKeys: keysToFetch)
        let snapshot = try HanlinAppleContactPresentationTransfer.archive(contact)
        try Task.checkCancellation()
        try Self.requireNativePresentationAuthorization(CNContactStore.authorizationStatus(for: .contacts))
        return try HanlinAppleContactPresentationTransfer.restore(snapshot)
    }

    nonisolated static func requireNativePresentationAuthorization(_ status: CNAuthorizationStatus) throws {
        switch status {
        case .authorized, .limited: return
        case .notDetermined, .restricted, .denied:
            throw HanlinAppleDeviceServiceError.denied(.contacts)
        @unknown default:
            throw HanlinAppleDeviceServiceError.denied(.contacts)
        }
    }

    public func execute(_ request: HanlinContactOperationRequest) async throws -> HanlinContactOperationResult {
        try await execute(request, inputBudget: .standard)
    }

    public func execute(_ request: HanlinContactOperationRequest,
                        inputBudget: HanlinAppleContactsInputBudget) async throws -> HanlinContactOperationResult {
        try Task.checkCancellation()
        try request.validate(inputBudget: inputBudget)
        if request.operation == .authorizationStatus {
            return result(request)
        }
        try await authorize()
        try Task.checkCancellation()
        if request.operation == .requestAccess { return result(request) }

        switch request.operation {
        case .authorizationStatus, .requestAccess: return result(request)
        case .search:
            let fetch = CNContactFetchRequest(keysToFetch: Self.keys(includeImage: request.includeImage == true))
            fetch.sortOrder = .userDefault
            if let group = request.groupIdentifier {
                fetch.predicate = CNContact.predicateForContactsInGroup(withIdentifier: group)
            } else if let container = request.containerIdentifier {
                fetch.predicate = CNContact.predicateForContactsInContainer(withIdentifier: container)
            }
            var containerIDs: Set<String>?
            if request.groupIdentifier != nil, let container = request.containerIdentifier {
                let contacts = try store.unifiedContacts(
                    matching: CNContact.predicateForContactsInContainer(withIdentifier: container),
                    keysToFetch: [CNContactIdentifierKey as CNKeyDescriptor]
                )
                containerIDs = Set(contacts.map(\.identifier))
            }
            var contacts: [HanlinAppleContactValue] = []
            var matched = 0
            let offset = request.offset ?? 0
            let limit = request.limit ?? 200
            try store.enumerateContacts(with: fetch) { contact, stop in
                if Task.isCancelled { stop.pointee = true; return }
                if let containerIDs, !containerIDs.contains(contact.identifier) { return }
                let value = Self.value(contact, includeImage: request.includeImage == true)
                guard Self.matches(value, request: request) else { return }
                if matched >= offset, contacts.count < limit { contacts.append(value) }
                matched += 1
            }
            try Task.checkCancellation()
            var receipt = result(request, contacts: contacts)
            receipt.totalCount = matched
            receipt.truncated = matched > offset + contacts.count
            return receipt
        case .get:
            let contact = try contact(request.identifier ?? "", includeImage: request.includeImage == true)
            return result(request, contacts: [Self.value(contact, includeImage: request.includeImage == true)])
        case .create, .update:
            let contact: CNMutableContact
            if request.operation == .create {
                contact = CNMutableContact()
            } else {
                guard let mutable = try self.contact(request.identifier ?? "", includeImage: true).mutableCopy() as? CNMutableContact else {
                    throw HanlinAppleDeviceServiceError.invalidRequest("contact_cannot_update")
                }
                contact = mutable
            }
            if let fields = request.item { try Self.apply(fields, to: contact, inputBudget: inputBudget) }
            try Task.checkCancellation()
            let save = CNSaveRequest()
            save.shouldRefetchContacts = true
            if request.operation == .create { save.add(contact, toContainerWithIdentifier: request.containerIdentifier) }
            else { save.update(contact) }
            try store.execute(save)
            return verifiedMutation(request, identifiers: [contact.identifier])
        case .delete:
            guard let contact = try self.contact(request.identifier ?? "", includeImage: false).mutableCopy() as? CNMutableContact else {
                throw HanlinAppleDeviceServiceError.invalidRequest("contact_cannot_delete")
            }
            let save = CNSaveRequest()
            save.delete(contact)
            try Task.checkCancellation()
            try store.execute(save)
            var receipt = result(request)
            receipt.committed = true
            receipt.affectedIdentifiers = [contact.identifier]
            return receipt
        case .listGroups:
            let predicate = request.containerIdentifier.map { CNGroup.predicateForGroupsInContainer(withIdentifier: $0) }
            let groups = try store.groups(matching: predicate).map { HanlinAppleContactGroup(identifier: $0.identifier, name: $0.name) }
            return result(request, groups: groups)
        case .createGroup, .updateGroup:
            let group: CNMutableGroup
            if request.operation == .createGroup { group = CNMutableGroup() }
            else {
                guard let mutable = try self.group(request.groupIdentifier ?? "").mutableCopy() as? CNMutableGroup else {
                    throw HanlinAppleDeviceServiceError.invalidRequest("contact_group_cannot_update")
                }
                group = mutable
            }
            group.name = request.name ?? ""
            let save = CNSaveRequest()
            if request.operation == .createGroup { save.add(group, toContainerWithIdentifier: request.containerIdentifier) }
            else { save.update(group) }
            try Task.checkCancellation()
            try store.execute(save)
            var receipt = result(request, groups: [.init(identifier: group.identifier, name: group.name)])
            receipt.committed = true
            receipt.affectedIdentifiers = [group.identifier]
            return receipt
        case .deleteGroup:
            guard let group = try self.group(request.groupIdentifier ?? "").mutableCopy() as? CNMutableGroup else {
                throw HanlinAppleDeviceServiceError.invalidRequest("contact_group_cannot_delete")
            }
            let save = CNSaveRequest()
            save.delete(group)
            try Task.checkCancellation()
            try store.execute(save)
            var receipt = result(request)
            receipt.committed = true
            receipt.affectedIdentifiers = [group.identifier]
            return receipt
        case .addToGroup, .removeFromGroup:
            let contact = try contact(request.identifier ?? "", includeImage: false)
            let group = try group(request.groupIdentifier ?? "")
            let save = CNSaveRequest()
            if request.operation == .addToGroup { save.addMember(contact, to: group) }
            else { save.removeMember(contact, from: group) }
            try Task.checkCancellation()
            try store.execute(save)
            var receipt = result(request, groups: [.init(identifier: group.identifier, name: group.name)])
            receipt.committed = true
            receipt.affectedIdentifiers = [contact.identifier, group.identifier]
            return receipt
        case .listContainers:
            let predicate = request.containerIdentifier.map { CNContainer.predicateForContainers(withIdentifiers: [$0]) }
            let defaultID = store.defaultContainerIdentifier()
            var receipt = result(request)
            receipt.containers = try store.containers(matching: predicate).map {
                .init(identifier: $0.identifier, name: $0.name, type: $0.type.rawValue, isDefault: $0.identifier == defaultID)
            }
            return receipt
        case .exportVCard:
            let ids = request.identifiers ?? []
            let contacts = try store.unifiedContacts(
                matching: CNContact.predicateForContacts(withIdentifiers: ids),
                keysToFetch: [CNContactVCardSerialization.descriptorForRequiredKeys()]
            )
            // Limited authorization must not silently export only part of an explicitly requested set.
            guard Set(contacts.map(\.identifier)) == Set(ids) else {
                throw HanlinAppleDeviceServiceError.invalidRequest("contact_export_identifier_unavailable")
            }
            var receipt = result(request)
            receipt.vCardBase64 = try CNContactVCardSerialization.data(with: contacts).base64EncodedString()
            receipt.affectedIdentifiers = contacts.map(\.identifier)
            return receipt
        case .importVCard:
            let contacts = try Self.preparedVCardContacts(request.vCardBase64 ?? "", inputBudget: inputBudget)
            let save = CNSaveRequest()
            save.shouldRefetchContacts = true
            for contact in contacts { save.add(contact, toContainerWithIdentifier: request.containerIdentifier) }
            try Task.checkCancellation()
            try store.execute(save)
            return verifiedMutation(request, identifiers: contacts.map(\.identifier))
        }
    }

    /// The original parser and mutable-copy preparation, before the one original
    /// save transaction. Byte admission precedes parsing; the native parser can
    /// allocate before its result count is known. No alternative vCard parser.
    nonisolated static func preparedVCardContacts(
        _ base64: String,
        inputBudget: HanlinAppleContactsInputBudget
    ) throws -> [CNMutableContact] {
        try Task.checkCancellation()
        let data = try inputBudget.vCardData(base64, invalidReason: "contact_vcard")
        let imported = try CNContactVCardSerialization.contacts(with: data)
        try Task.checkCancellation()
        guard !imported.isEmpty else { throw HanlinAppleDeviceServiceError.invalidRequest("empty_vcard") }
        try inputBudget.validateImportedContactCount(imported.count)
        var contacts: [CNMutableContact] = []
        contacts.reserveCapacity(imported.count)
        for value in imported {
            try Task.checkCancellation()
            guard let mutable = value.mutableCopy() as? CNMutableContact else {
                throw HanlinAppleDeviceServiceError.invalidRequest("contact_vcard_mutability")
            }
            contacts.append(mutable)
        }
        return contacts
    }

    private func authorize() async throws {
        switch CNContactStore.authorizationStatus(for: .contacts) {
        case .authorized, .limited: return
        case .notDetermined:
            guard try await store.requestAccess(for: .contacts) else {
                throw HanlinAppleDeviceServiceError.denied(.contacts)
            }
        default: throw HanlinAppleDeviceServiceError.denied(.contacts)
        }
    }

    private func contact(_ identifier: String, includeImage: Bool) throws -> CNContact {
        try store.unifiedContact(withIdentifier: identifier, keysToFetch: Self.keys(includeImage: includeImage))
    }

    private func group(_ identifier: String) throws -> CNGroup {
        guard let group = try store.groups(matching: CNGroup.predicateForGroups(withIdentifiers: [identifier])).first else {
            throw HanlinAppleDeviceServiceError.invalidRequest("contact_group_not_found")
        }
        return group
    }

    private func verifiedMutation(_ request: HanlinContactOperationRequest, identifiers: [String]) -> HanlinContactOperationResult {
        var receipt = result(request)
        receipt.committed = true
        receipt.affectedIdentifiers = identifiers
        do {
            receipt.contacts = try identifiers.map { identifier in
                Self.value(try contact(identifier, includeImage: request.includeImage == true),
                           includeImage: request.includeImage == true)
            }
        } catch {
            // The write already committed. Preserve that fact even if readback fails,
            // so a caller will not retry and create duplicate contacts.
            receipt.verificationWarning = String(describing: error)
        }
        return receipt
    }

    private func result(_ request: HanlinContactOperationRequest, contacts: [HanlinAppleContactValue] = [],
                        groups: [HanlinAppleContactGroup] = []) -> HanlinContactOperationResult {
        .init(operation: request.operation, authorizationStatus: Self.authorizationStatus, contacts: contacts, groups: groups)
    }

    private nonisolated static func keys(includeImage: Bool) -> [CNKeyDescriptor] {
        var keys = [CNContactIdentifierKey, CNContactTypeKey, CNContactNamePrefixKey, CNContactGivenNameKey,
                    CNContactMiddleNameKey, CNContactFamilyNameKey, CNContactPreviousFamilyNameKey,
                    CNContactNameSuffixKey, CNContactNicknameKey,
                    CNContactPhoneticGivenNameKey, CNContactPhoneticMiddleNameKey, CNContactPhoneticFamilyNameKey,
                    CNContactOrganizationNameKey, CNContactPhoneticOrganizationNameKey,
                    CNContactDepartmentNameKey, CNContactJobTitleKey,
                    CNContactPhoneNumbersKey, CNContactEmailAddressesKey, CNContactUrlAddressesKey,
                    CNContactPostalAddressesKey, CNContactBirthdayKey, CNContactNonGregorianBirthdayKey,
                    CNContactDatesKey, CNContactRelationsKey, CNContactSocialProfilesKey,
                    CNContactInstantMessageAddressesKey, CNContactImageDataAvailableKey] as [CNKeyDescriptor]
        keys.append(CNContactFormatter.descriptorForRequiredKeys(for: .fullName))
        if includeImage { keys.append(CNContactImageDataKey as CNKeyDescriptor) }
        return keys
    }

    nonisolated static func value(_ contact: CNContact, includeImage: Bool) -> HanlinAppleContactValue {
        var fields = HanlinContactFields()
        fields.contactType = contact.contactType == .organization ? .organization : .person
        fields.namePrefix = contact.namePrefix; fields.givenName = contact.givenName
        fields.middleName = contact.middleName; fields.familyName = contact.familyName
        fields.previousFamilyName = contact.previousFamilyName
        fields.nameSuffix = contact.nameSuffix; fields.nickname = contact.nickname
        fields.phoneticGivenName = contact.phoneticGivenName; fields.phoneticMiddleName = contact.phoneticMiddleName
        fields.phoneticFamilyName = contact.phoneticFamilyName
        fields.organizationName = contact.organizationName; fields.phoneticOrganizationName = contact.phoneticOrganizationName
        fields.departmentName = contact.departmentName
        fields.jobTitle = contact.jobTitle
        fields.phones = contact.phoneNumbers.map { .init(label: $0.label, value: $0.value.stringValue) }
        fields.emails = contact.emailAddresses.map { .init(label: $0.label, value: $0.value as String) }
        fields.urls = contact.urlAddresses.map { .init(label: $0.label, value: $0.value as String) }
        fields.postalAddresses = contact.postalAddresses.map {
            .init(label: $0.label, street: $0.value.street, city: $0.value.city, state: $0.value.state,
                  postalCode: $0.value.postalCode, country: $0.value.country, isoCountryCode: $0.value.isoCountryCode,
                  subAdministrativeArea: $0.value.subAdministrativeArea, subLocality: $0.value.subLocality)
        }
        if let birthday = contact.birthday, let month = birthday.month, let day = birthday.day {
            fields.birthday = .init(year: birthday.year, month: month, day: day)
        }
        fields.nonGregorianBirthday = contact.nonGregorianBirthday.flatMap(HanlinContactNonGregorianBirthday.init)
        fields.dates = contact.dates.compactMap { date in
            let components = date.value as DateComponents
            guard let month = components.month, let day = components.day else { return nil }
            return .init(label: date.label, value: .init(year: components.year, month: month, day: day))
        }
        fields.relations = contact.contactRelations.map { .init(label: $0.label, value: $0.value.name) }
        fields.socialProfiles = contact.socialProfiles.map {
            .init(label: $0.label, urlString: $0.value.urlString, username: $0.value.username,
                  userIdentifier: $0.value.userIdentifier, service: $0.value.service)
        }
        fields.instantMessageAddresses = contact.instantMessageAddresses.map {
            .init(label: $0.label, username: $0.value.username, service: $0.value.service)
        }
        if includeImage { fields.imageBase64 = contact.imageData?.base64EncodedString() }
        return .init(identifier: contact.identifier,
                     displayName: CNContactFormatter.string(from: contact, style: .fullName) ?? contact.organizationName,
                     contactType: contact.contactType == .organization ? "organization" : "person",
                     imageAvailable: contact.imageDataAvailable, fields: fields)
    }

    private nonisolated static func matches(_ contact: HanlinAppleContactValue, request: HanlinContactOperationRequest) -> Bool {
        func includes(_ value: String, _ filter: String?) -> Bool {
            guard let filter, !filter.isEmpty else { return true }
            return value.range(of: filter, options: [.caseInsensitive, .diacriticInsensitive]) != nil
        }
        let fields = contact.fields
        let phones = (fields.phones ?? []).map(\.value).joined(separator: " ")
        let emails = (fields.emails ?? []).map(\.value).joined(separator: " ")
        let addresses = (fields.postalAddresses ?? []).flatMap {
            [$0.street, $0.city, $0.state, $0.postalCode, $0.country, $0.isoCountryCode,
             $0.subAdministrativeArea, $0.subLocality].compactMap { $0 }
        }
        let profileText = (fields.socialProfiles ?? []).flatMap {
            [$0.urlString, $0.username, $0.userIdentifier, $0.service].compactMap { $0 }
        }
        let names = [contact.displayName, fields.namePrefix, fields.givenName, fields.middleName,
                     fields.familyName, fields.previousFamilyName, fields.nameSuffix, fields.nickname,
                     fields.phoneticGivenName, fields.phoneticMiddleName, fields.phoneticFamilyName,
                     fields.organizationName, fields.phoneticOrganizationName, fields.departmentName,
                     fields.jobTitle].compactMap { $0 }
        let related = (fields.relations ?? []).map(\.value)
        let messages = (fields.instantMessageAddresses ?? []).flatMap { [$0.username, $0.service] }
        let links = (fields.urls ?? []).map(\.value)
        let text = (names + [phones, emails] + addresses + profileText + related + messages + links).joined(separator: " ")
        return includes(text, request.query) && includes(fields.organizationName ?? "", request.company) &&
            includes(phones, request.phone) && includes(emails, request.email) &&
            (request.birthdayMonth == nil || fields.birthday?.month == request.birthdayMonth) &&
            (request.birthdayDay == nil || fields.birthday?.day == request.birthdayDay)
    }

    nonisolated static func apply(_ fields: HanlinContactFields, to contact: CNMutableContact) throws {
        try apply(fields, to: contact, inputBudget: .standard)
    }

    nonisolated static func apply(_ fields: HanlinContactFields, to contact: CNMutableContact,
                                  inputBudget: HanlinAppleContactsInputBudget) throws {
        try fields.validate(inputBudget: inputBudget)
        let clear = Set(fields.clearFields ?? [])
        if let value = fields.contactType { contact.contactType = value == .organization ? .organization : .person }
        if let value = fields.namePrefix { contact.namePrefix = value }
        if let value = fields.givenName { contact.givenName = value }
        if let value = fields.middleName { contact.middleName = value }
        if let value = fields.familyName { contact.familyName = value }
        if let value = fields.previousFamilyName { contact.previousFamilyName = value }
        if let value = fields.nameSuffix { contact.nameSuffix = value }
        if let value = fields.nickname { contact.nickname = value }
        if let value = fields.phoneticGivenName { contact.phoneticGivenName = value }
        if let value = fields.phoneticMiddleName { contact.phoneticMiddleName = value }
        if let value = fields.phoneticFamilyName { contact.phoneticFamilyName = value }
        if let value = fields.organizationName { contact.organizationName = value }
        if let value = fields.phoneticOrganizationName { contact.phoneticOrganizationName = value }
        if let value = fields.departmentName { contact.departmentName = value }
        if let value = fields.jobTitle { contact.jobTitle = value }
        if let values = fields.phones {
            contact.phoneNumbers = values.map { .init(label: $0.label, value: CNPhoneNumber(stringValue: $0.value)) }
        }
        if let values = fields.emails { contact.emailAddresses = values.map { .init(label: $0.label, value: $0.value as NSString) } }
        if let values = fields.urls { contact.urlAddresses = values.map { .init(label: $0.label, value: $0.value as NSString) } }
        if let values = fields.postalAddresses {
            contact.postalAddresses = values.map {
                let value = CNMutablePostalAddress()
                value.street = $0.street ?? ""; value.city = $0.city ?? ""; value.state = $0.state ?? ""
                value.postalCode = $0.postalCode ?? ""; value.country = $0.country ?? ""; value.isoCountryCode = $0.isoCountryCode ?? ""
                value.subAdministrativeArea = $0.subAdministrativeArea ?? ""; value.subLocality = $0.subLocality ?? ""
                return .init(label: $0.label, value: value)
            }
        }
        if let value = fields.birthday { contact.birthday = value.nativeValue }
        if let value = fields.nonGregorianBirthday { contact.nonGregorianBirthday = value.nativeValue }
        if let values = fields.dates {
            contact.dates = values.map { .init(label: $0.label, value: $0.value.nativeValue as NSDateComponents) }
        }
        if let values = fields.relations {
            contact.contactRelations = values.map { .init(label: $0.label, value: CNContactRelation(name: $0.value)) }
        }
        if let values = fields.socialProfiles {
            contact.socialProfiles = values.map {
                .init(label: $0.label, value: CNSocialProfile(urlString: $0.urlString, username: $0.username,
                      userIdentifier: $0.userIdentifier, service: $0.service))
            }
        }
        if let values = fields.instantMessageAddresses {
            contact.instantMessageAddresses = values.map {
                .init(label: $0.label, value: CNInstantMessageAddress(username: $0.username, service: $0.service))
            }
        }
        if let image = fields.imageBase64 { contact.imageData = try inputBudget.imageData(image) }
        if clear.contains("namePrefix") { contact.namePrefix = "" }
        if clear.contains("givenName") { contact.givenName = "" }
        if clear.contains("middleName") { contact.middleName = "" }
        if clear.contains("familyName") { contact.familyName = "" }
        if clear.contains("previousFamilyName") { contact.previousFamilyName = "" }
        if clear.contains("nameSuffix") { contact.nameSuffix = "" }
        if clear.contains("nickname") { contact.nickname = "" }
        if clear.contains("phoneticGivenName") { contact.phoneticGivenName = "" }
        if clear.contains("phoneticMiddleName") { contact.phoneticMiddleName = "" }
        if clear.contains("phoneticFamilyName") { contact.phoneticFamilyName = "" }
        if clear.contains("organizationName") { contact.organizationName = "" }
        if clear.contains("phoneticOrganizationName") { contact.phoneticOrganizationName = "" }
        if clear.contains("departmentName") { contact.departmentName = "" }
        if clear.contains("jobTitle") { contact.jobTitle = "" }
        if clear.contains("phones") { contact.phoneNumbers = [] }
        if clear.contains("emails") { contact.emailAddresses = [] }
        if clear.contains("urls") { contact.urlAddresses = [] }
        if clear.contains("postalAddresses") { contact.postalAddresses = [] }
        if clear.contains("birthday") { contact.birthday = nil }
        if clear.contains("nonGregorianBirthday") { contact.nonGregorianBirthday = nil }
        if clear.contains("dates") { contact.dates = [] }
        if clear.contains("relations") { contact.contactRelations = [] }
        if clear.contains("socialProfiles") { contact.socialProfiles = [] }
        if clear.contains("instantMessageAddresses") { contact.instantMessageAddresses = [] }
        if clear.contains("imageBase64") { contact.imageData = nil }
    }
}
#endif
