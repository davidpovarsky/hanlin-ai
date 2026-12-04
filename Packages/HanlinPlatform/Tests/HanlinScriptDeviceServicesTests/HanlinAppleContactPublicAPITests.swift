import Foundation
import Testing
import HanlinScriptDeviceServices

/// This target deliberately imports without @testable: SDK consumers must be
/// able to construct every public input directly, without an internal initializer.
@Suite("Contacts public Swift inputs")
struct HanlinAppleContactPublicAPITests {
    @Test
    func externalSwiftConsumerConstructsRichContactPatch() throws {
        var fields = HanlinContactFields()
        fields.contactType = .person
        fields.givenName = "משתמש"
        fields.phones = [.init(label: "work", value: "+441234567890")]
        fields.postalAddresses = [.init(street: "Example Street", city: "Example",
                                       isoCountryCode: "GB", subLocality: "Centre")]
        fields.birthday = .init(month: 2, day: 29)
        fields.nonGregorianBirthday = .init(calendarIdentifier: "hebrew", month: 3, day: 15)
        fields.dates = [.init(label: "anniversary", value: .init(year: 2024, month: 2, day: 29))]
        fields.relations = [.init(label: "parent", value: "Example")]
        fields.socialProfiles = [.init(username: "example", service: "Example")]
        fields.instantMessageAddresses = [.init(username: "example", service: "Example")]
        let request = HanlinContactOperationRequest(operation: .update, identifier: "synthetic", item: fields)
        try request.validate()
        let encoded = try JSONEncoder().encode(request)
        let decoded = try HanlinContactOperationRequest.decode(String(decoding: encoded, as: UTF8.self))
        #expect(decoded.identifier == "synthetic")
        #expect(decoded.item?.birthday?.year == nil)
        #expect(decoded.item?.nonGregorianBirthday?.calendarIdentifier == "hebrew")
        #expect(decoded.item?.dates?.first?.value.year == 2024)
        #expect(decoded.item?.socialProfiles?.first?.username == "example")
        #expect(HanlinContactNonGregorianBirthday.supportedCalendarIdentifiers.contains("hebrew"))
    }
}
