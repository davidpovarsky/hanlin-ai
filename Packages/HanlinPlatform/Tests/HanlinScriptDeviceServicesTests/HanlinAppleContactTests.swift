import Foundation
import Testing
@testable import HanlinScriptDeviceServices
#if canImport(Contacts)
import Contacts
#endif

@Suite("Native Contacts contracts")
struct HanlinAppleContactTests {
    @Test(arguments: [
        #"{"operation":"search","query":null}"#,
        #"{"operation":"update","identifier":"contact","item":{"givenName":"New","clearFields":["givenName"]}}"#,
        #"{"operation":"update","identifier":"contact","item":{"phones":[{"label":null,"value":"123"}]}}"#,
        #"{"operation":"update","identifier":"contact","item":{"postalAddresses":[{"streett":"Typo"}]}}"#,
        #"{"operation":"update","identifier":"contact","item":{"birthday":{"month":2,"day":3,"year":null}}}"#,
        #"{"operation":"delete","identifier":"contact","query":"ignored filter must fail"}"#,
        #"{"operation":"export_vcard","identifiers":[""]}"#,

        #"{"operation":"update","item":{"givenName":"New"}}"#,
        #"{"operation":"delete","identifier":" "}"#,
        #"{"operation":"add_to_group","identifier":"contact"}"#,
        #"{"operation":"import_vcard","vCardBase64":"%%%"}"#,
        #"{"operation":"export_vcard","identifiers":[]}"#,
        #"{"operation":"create","item":{"birthday":{"year":2026,"month":2,"day":30}}}"#,
        #"{"operation":"create","item":{"unknown":"value"}}"#,
        #"{"operation":"update","identifier":"contact","item":{"givenName":null}}"#,
        #"{"operation":"search","offset":-1}"#,
        #"{"operation":"search","limit":0}"#,
        #"{"operation":"create","item":{"contactType":"company"}}"#,
        #"{"operation":"update","identifier":"contact","item":{"clearFields":["contactType"]}}"#,
        #"{"operation":"create","item":{"nonGregorianBirthday":{"calendarIdentifier":"gregorian","month":1,"day":2}}}"#,
        #"{"operation":"create","item":{"nonGregorianBirthday":{"calendarIdentifier":"hebrew","month":0,"day":2}}}"#,
        #"{"operation":"create","item":{"nonGregorianBirthday":{"calendarIdentifier":"hebrew","month":3,"day":2,"timezone":"UTC"}}}"#,
        #"{"operation":"create","item":{"dates":[{"value":{"month":2,"day":30}}]}}"#,
        #"{"operation":"create","item":{"dates":[{"value":{"month":2,"day":2,"year":null}}]}}"#,
        #"{"operation":"create","item":{"dates":[{"value":{"month":2,"day":2,"timeZone":"UTC"}}]}}"#,
        #"{"operation":"create","item":{"relations":[{"value":" "}]}}"#,
        #"{"operation":"create","item":{"socialProfiles":[{"username":"name","unknown":"ignored"}]}}"#,
        #"{"operation":"create","item":{"instantMessageAddresses":[{"username":"name","service":""}]}}"#,
        #"{"operation":"update","identifier":"contact","item":{"relations":[{"value":"Name"}],"clearFields":["relations"]}}"#
    ])
    func invalidMutationsAndFiltersFailBeforeAuthorization(json: String) {
        #expect(throws: (any Error).self) { try HanlinContactOperationRequest.decode(json) }
    }

    @Test
    func searchPreservesFiltersAndCallerPageSize() throws {
        let request = try HanlinContactOperationRequest.decode(
            #"{"operation":"search","query":"משפחה","groupIdentifier":"group","containerIdentifier":"account","company":"School","birthdayMonth":12,"limit":5000,"offset":200}"#
        )
        #expect(request.query == "משפחה")
        #expect(request.groupIdentifier == "group" && request.containerIdentifier == "account")
        #expect(request.limit == 5000 && request.offset == 200)
    }

    @Test
    func catalogTracksExactlyImplementedContactOperations() {
        let entries = HanlinAppleCapabilityCatalog.search(.init(family: "contacts"))
        #expect(Set(entries.map(\.operationID)) == Set(HanlinContactOperation.allCases.map { "contacts." + $0.rawValue }))
        #expect(entries.allSatisfy { $0.runtimeAvailability == "unknown" && $0.verification["device"] == "NOT_RUN" })
    }

    #if canImport(Contacts)
    @Test
    func patchPreservesUnspecifiedContactDataAndIdentity() throws {
        let contact = CNMutableContact()
        contact.givenName = "Original"
        contact.familyName = "Family"
        contact.phoneNumbers = [.init(label: CNLabelPhoneNumberMobile, value: CNPhoneNumber(stringValue: "+441234567890"))]
        let originalID = contact.identifier
        let request = try HanlinContactOperationRequest.decode(
            #"{"operation":"update","identifier":"synthetic","item":{"jobTitle":"Designer","emails":[{"label":"work","value":"example@example.test"}]}}"#
        )
        try HanlinAppleContactsService.apply(try #require(request.item), to: contact)
        #expect(contact.identifier == originalID)
        #expect(contact.givenName == "Original" && contact.familyName == "Family")
        #expect(contact.phoneNumbers.first?.value.stringValue == "+441234567890")
        #expect(contact.jobTitle == "Designer")
        #expect(contact.emailAddresses.first.map { $0.value as String } == "example@example.test")
    }

    @Test
    func conflictingNativePatchDoesNotPartiallyModifyContact() {
        let contact = CNMutableContact()
        contact.givenName = "Original"
        var fields = HanlinContactFields()
        fields.givenName = "New"
        fields.clearFields = ["givenName"]
        #expect(throws: (any Error).self) { try HanlinAppleContactsService.apply(fields, to: contact) }
        #expect(contact.givenName == "Original")
    }

    @Test
    func clearOnlyExplicitFields() throws {
        let contact = CNMutableContact()
        contact.givenName = "Original"
        contact.organizationName = "School"
        contact.urlAddresses = [.init(label: CNLabelWork, value: "https://example.test" as NSString)]
        let request = try HanlinContactOperationRequest.decode(
            #"{"operation":"update","identifier":"synthetic","item":{"clearFields":["urls"]}}"#
        )
        try HanlinAppleContactsService.apply(try #require(request.item), to: contact)
        #expect(contact.urlAddresses.isEmpty)
        #expect(contact.organizationName == "School" && contact.givenName == "Original")
    }

    @Test
    func extendedFieldsRoundTripThroughNativeContactWithoutStoreAccess() throws {
        let contact = CNMutableContact()
        contact.givenName = "Original"
        contact.phoneNumbers = [.init(label: CNLabelPhoneNumberMobile, value: CNPhoneNumber(stringValue: "+441234567890"))]
        let originalID = contact.identifier
        let request = try HanlinContactOperationRequest.decode(#"""
            {
              "operation": "update", "identifier": "synthetic",
              "item": {
                "contactType": "organization",
                "previousFamilyName": "משפחה קודמת",
                "phoneticOrganizationName": "School",
                "nonGregorianBirthday": {"calendarIdentifier":"hebrew","year":5787,"month":3,"day":15,"isLeapMonth":false},
                "dates": [{"label":"anniversary","value":{"month":2,"day":29}}],
                "relations": [{"label":"father","value":"אבא"}],
                "socialProfiles": [{"label":"work","urlString":"https://example.test/profile","username":"designer","userIdentifier":"42","service":"Example"}],
                "instantMessageAddresses": [{"label":"work","username":"designer@example.test","service":"Example"}]
              }
            }
            """#)
        try HanlinAppleContactsService.apply(try #require(request.item), to: contact)
        let actual = HanlinAppleContactsService.value(contact, includeImage: false)
        #expect(actual.identifier == originalID)
        #expect(actual.contactType == "organization" && actual.fields.contactType == .organization)
        #expect(actual.fields.givenName == "Original")
        #expect(actual.fields.phones?.first?.value == "+441234567890")
        #expect(actual.fields.previousFamilyName == "משפחה קודמת")
        #expect(actual.fields.phoneticOrganizationName == "School")
        #expect(actual.fields.nonGregorianBirthday == request.item?.nonGregorianBirthday)
        #expect(actual.fields.dates == request.item?.dates)
        #expect(actual.fields.relations == request.item?.relations)
        #expect(actual.fields.socialProfiles == request.item?.socialProfiles)
        #expect(actual.fields.instantMessageAddresses == request.item?.instantMessageAddresses)
        #expect(contact.nonGregorianBirthday?.calendar?.identifier == .hebrew)
        #expect(contact.dates.first?.value.year == NSDateComponentUndefined)
    }

    @Test
    func extendedClearFieldsPreserveUnspecifiedNativeData() throws {
        let contact = CNMutableContact()
        contact.givenName = "Retained"
        contact.contactType = .organization
        var fields = HanlinContactFields()
        fields.previousFamilyName = "Old"
        fields.phoneticOrganizationName = "Old phonetic"
        fields.nonGregorianBirthday = .init(calendarIdentifier: "hebrew", month: 3, day: 15)
        fields.dates = [.init(value: .init(month: 2, day: 29))]
        fields.relations = [.init(value: "Relative")]
        fields.socialProfiles = [.init(username: "profile", service: "Example")]
        fields.instantMessageAddresses = [.init(username: "user", service: "Example")]
        try HanlinAppleContactsService.apply(fields, to: contact)

        var clear = HanlinContactFields()
        clear.clearFields = ["previousFamilyName", "phoneticOrganizationName", "nonGregorianBirthday",
                             "dates", "relations", "socialProfiles", "instantMessageAddresses"]
        try HanlinAppleContactsService.apply(clear, to: contact)
        #expect(contact.givenName == "Retained" && contact.contactType == .organization)
        #expect(contact.previousFamilyName.isEmpty && contact.phoneticOrganizationName.isEmpty)
        #expect(contact.nonGregorianBirthday == nil && contact.dates.isEmpty)
        #expect(contact.contactRelations.isEmpty && contact.socialProfiles.isEmpty)
        #expect(contact.instantMessageAddresses.isEmpty)
    }

    @Test
    func alreadyCancelledInvocationDoesNotRequestPermission() async throws {
        let request = try HanlinContactOperationRequest.decode(#"{"operation":"authorization_status"}"#)
        let service = HanlinAppleContactsService()
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await service.execute(request)
        }
        await #expect(throws: CancellationError.self) { _ = try await task.value }
    }
    #endif
}
