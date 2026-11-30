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
        #"{"operation":"search","limit":0}"#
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
