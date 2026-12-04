import Foundation
import Testing
@testable import HanlinScriptDeviceServices
#if canImport(Contacts)
import Contacts
import CoreGraphics
import ImageIO
#endif

@Suite("Original Contacts input admission")
struct HanlinAppleContactsInputAdmissionTests {
    @Test(arguments: Array(0..<9))
    func invalidTrustedPoliciesFailBeforeInput(_ variant: Int) {
        var budget = HanlinAppleContactsInputBudget.standard
        switch variant {
        case 0: budget.maximumStringUTF8Bytes = 0
        case 1: budget.maximumTotalStringUTF8Bytes = -1
        case 2: budget.maximumCollectionElements = 0
        case 3: budget.maximumImageDataBytes = 0
        case 4: budget.maximumVCardDataBytes = -1
        case 5: budget.maximumImportedContacts = 0
        case 6: budget.maximumRequestJSONBytes = 0
        case 7: budget.maximumImageDataBytes = Int.max
        default: budget.maximumVCardDataBytes = Int.max
        }
        #expect(reason { try budget.validateWireByteCount(0) } == "contact_invalid_input_budget")
    }

    @Test(arguments: [-1, 0, 31, 32, 33])
    func publicWireAdmissionUsesTheExactActualByteCount(_ count: Int) {
        var budget = HanlinAppleContactsInputBudget.standard
        budget.maximumRequestJSONBytes = 32
        let failure = reason { try budget.validateWireByteCount(count) }
        if (0...32).contains(count) { #expect(failure == nil) }
        else { #expect(failure == "contact_request_byte_limit_exceeded") }
    }

    @Test(arguments: ["{" + String(repeating: "x", count: 32), String(repeating: "א", count: 17)])
    func oversizedMalformedJSONIsRejectedBeforeItsParser(_ json: String) {
        var budget = HanlinAppleContactsInputBudget.standard
        budget.maximumRequestJSONBytes = 32
        #expect(reason { _ = try HanlinContactOperationRequest.decode(json, inputBudget: budget) }
                == "contact_request_byte_limit_exceeded")
    }

    @Test(arguments: ["שלום", "e\u{301}", "👨‍👩‍👧‍👦"])
    func semanticStringsUseUTF8AndPreserveTheOriginalValue(_ text: String) throws {
        var fields = HanlinContactFields()
        fields.givenName = text
        var budget = HanlinAppleContactsInputBudget.standard
        budget.maximumStringUTF8Bytes = text.utf8.count
        budget.maximumTotalStringUTF8Bytes = text.utf8.count
        try fields.validate(inputBudget: budget)
        #expect(fields.givenName == text)
        budget.maximumStringUTF8Bytes -= 1
        #expect(reason { try fields.validate(inputBudget: budget) } == "contact_string_byte_limit_exceeded")
    }

    @Test(arguments: [0, 1, 2])
    func repeatedInputsConsumeTheAggregateStringBudget(_ variant: Int) throws {
        var fields = HanlinContactFields()
        let request: HanlinContactOperationRequest
        switch variant {
        case 0:
            fields.givenName = "aa"; fields.familyName = "aa"
            request = .init(operation: .create, item: fields)
        case 1:
            fields.phones = [.init(value: "aa"), .init(value: "aa")]
            request = .init(operation: .create, item: fields)
        default:
            request = .init(operation: .exportVCard, identifiers: ["aa", "aa"])
        }
        var budget = HanlinAppleContactsInputBudget.standard
        budget.maximumTotalStringUTF8Bytes = 4
        try request.validate(inputBudget: budget)
        budget.maximumTotalStringUTF8Bytes = 3
        #expect(reason { try request.validate(inputBudget: budget) }
                == "contact_total_string_byte_limit_exceeded")
    }

    @Test(arguments: Array(0..<6))
    func collectionsCountRepeatedAndCrossFieldEntries(_ variant: Int) throws {
        var fields = HanlinContactFields()
        let request: HanlinContactOperationRequest
        switch variant {
        case 0: request = .init(operation: .exportVCard, identifiers: ["id", "id"])
        case 1:
            fields.phones = [.init(value: "1"), .init(value: "2")]
            request = .init(operation: .create, item: fields)
        case 2:
            fields.postalAddresses = [.init(city: "A"), .init(city: "B")]
            request = .init(operation: .create, item: fields)
        case 3:
            fields.dates = [.init(value: .init(month: 1, day: 2)), .init(value: .init(month: 2, day: 3))]
            request = .init(operation: .create, item: fields)
        case 4:
            fields.clearFields = ["phones", "phones"]
            request = .init(operation: .update, identifier: "id", item: fields)
        default:
            fields.phones = [.init(value: "1")]
            fields.emails = [.init(value: "a@example.test")]
            request = .init(operation: .create, item: fields)
        }
        var budget = HanlinAppleContactsInputBudget.standard
        budget.maximumCollectionElements = 2
        try request.validate(inputBudget: budget)
        budget.maximumCollectionElements = 1
        #expect(reason { try request.validate(inputBudget: budget) } == "contact_collection_limit_exceeded")
    }

    @Test(arguments: Array(0..<5))
    func nestedSemanticValuesAreAdmittedBeforeNativeValidation(_ variant: Int) {
        var fields = HanlinContactFields()
        switch variant {
        case 0: fields.postalAddresses = [.init(subLocality: "oversize")]
        case 1: fields.dates = [.init(label: "oversize", value: .init(month: 1, day: 2))]
        case 2: fields.socialProfiles = [.init(userIdentifier: "oversize")]
        case 3: fields.instantMessageAddresses = [.init(username: "u", service: "oversize")]
        default: fields.nonGregorianBirthday = .init(calendarIdentifier: "hebrew", month: 3, day: 15)
        }
        var budget = HanlinAppleContactsInputBudget.standard
        budget.maximumStringUTF8Bytes = 4
        #expect(reason { try fields.validate(inputBudget: budget) } == "contact_string_byte_limit_exceeded")
    }

    @Test(arguments: [1, 2, 3])
    func imagePaddingRequiresTheActualDecodedByteCheck(_ bytes: Int) {
        var fields = HanlinContactFields()
        fields.imageBase64 = Data(repeating: 255, count: bytes).base64EncodedString()
        #expect(fields.imageBase64?.utf8.count == 4)
        var budget = HanlinAppleContactsInputBudget.standard
        budget.maximumImageDataBytes = 1
        let failure = reason { try fields.validate(inputBudget: budget) }
        #expect(failure == (bytes == 1 ? nil : "contact_image_byte_limit_exceeded"))
    }

    @Test(arguments: [1, 2, 3])
    func vCardPaddingRequiresTheActualDecodedByteCheck(_ bytes: Int) {
        let base64 = Data(repeating: 255, count: bytes).base64EncodedString()
        #expect(base64.utf8.count == 4)
        let request = HanlinContactOperationRequest(operation: .importVCard, vCardBase64: base64)
        var budget = HanlinAppleContactsInputBudget.standard
        budget.maximumVCardDataBytes = 1
        let failure = reason { try request.validate(inputBudget: budget) }
        #expect(failure == (bytes == 1 ? nil : "contact_vcard_byte_limit_exceeded"))
    }

    @Test(arguments: ["", "Zg==", "Zm8=", "////", "%%%", "Z g==", "Zg==="])
    func imageAdmissionRetainsActualFoundationBase64Validity(_ value: String) {
        var fields = HanlinContactFields()
        fields.imageBase64 = value
        var budget = HanlinAppleContactsInputBudget.standard
        budget.maximumImageDataBytes = 64
        let nativeAccepts = Data(base64Encoded: value) != nil
        let failure = reason { try fields.validate(inputBudget: budget) }
        #expect(failure == (nativeAccepts ? nil : "contact_image_base64"))
    }

    @Test(arguments: [false, true])
    func binaryPayloadDoesNotConsumeTheSemanticStringBudget(_ vCard: Bool) throws {
        let bytes = Data(repeating: 255, count: 256)
        var budget = HanlinAppleContactsInputBudget.standard
        budget.maximumStringUTF8Bytes = 1
        budget.maximumTotalStringUTF8Bytes = 1
        budget.maximumImageDataBytes = bytes.count
        budget.maximumVCardDataBytes = bytes.count
        if vCard {
            let request = HanlinContactOperationRequest(operation: .importVCard, vCardBase64: bytes.base64EncodedString())
            try request.validate(inputBudget: budget)
        } else {
            var fields = HanlinContactFields()
            fields.imageBase64 = bytes.base64EncodedString()
            try fields.validate(inputBudget: budget)
        }
    }

    @Test(arguments: [
        #"{"operation":"authorization_status","inputBudget":{"maximumRequestJSONBytes":999999999}}"#,
        #"{"operation":"create","item":{"inputBudget":{"maximumImageDataBytes":999999999}}}"#
    ])
    func modelJSONCannotGrantALargerPolicy(_ json: String) {
        let failure = reason { _ = try HanlinContactOperationRequest.decode(json) }
        #expect(failure == "contact_request_fields" || failure == "contact_item_fields")
    }

    @Test
    func typedEncodedLengthAdmissionPrecedesOriginalBase64AndDateWork() {
        var fields = HanlinContactFields()
        fields.imageBase64 = String(repeating: "%", count: 5)
        fields.birthday = .init(year: 2026, month: 2, day: 30)
        var budget = HanlinAppleContactsInputBudget.standard
        budget.maximumImageDataBytes = 1
        #expect(reason { try fields.validate(inputBudget: budget) } == "contact_image_byte_limit_exceeded")
    }

    @Test
    func typedPathsRemainDirectAndDoNotInventAJSONEncoding() throws {
        var fields = HanlinContactFields()
        fields.givenName = "אב"
        let request = HanlinContactOperationRequest(operation: .create, item: fields)
        var budget = HanlinAppleContactsInputBudget.standard
        budget.maximumRequestJSONBytes = 1
        try fields.validate(inputBudget: budget)
        try request.validate(inputBudget: budget)
        #expect(reason {
            _ = try HanlinContactOperationRequest.decode(#"{"operation":"authorization_status"}"#, inputBudget: budget)
        } == "contact_request_byte_limit_exceeded")
    }

    @Test
    func exactLegacyPublicSymbolsRemainCallable() throws {
        let decode: (String) throws -> HanlinContactOperationRequest = HanlinContactOperationRequest.decode
        let request = try decode(#"{"operation":"search","limit":5000,"offset":200}"#)
        let validateRequest: () throws -> Void = request.validate
        let fields = HanlinContactFields()
        let validateFields: () throws -> Void = fields.validate
        try validateRequest()
        try validateFields()
        #expect(request.limit == 5000 && request.offset == 200)
        #if canImport(Contacts)
        let service = HanlinAppleContactsService()
        let _: (HanlinContactOperationRequest) async throws -> HanlinContactOperationResult = service.execute
        #endif
    }

    @Test
    func rawSlashEscapingCountsAsActualWireBytes() throws {
        var fields = HanlinContactFields()
        fields.imageBase64 = "////"
        let request = HanlinContactOperationRequest(operation: .create, item: fields)
        let canonical = JSONEncoder()
        canonical.outputFormatting = [.withoutEscapingSlashes]
        let raw = String(decoding: try canonical.encode(request), as: UTF8.self)
        let escaped = String(decoding: try JSONEncoder().encode(request), as: UTF8.self)
        #expect(escaped.utf8.count > raw.utf8.count)
        var budget = HanlinAppleContactsInputBudget.standard
        budget.maximumRequestJSONBytes = raw.utf8.count
        let decoded = try HanlinContactOperationRequest.decode(raw, inputBudget: budget)
        #expect(decoded.item?.imageBase64 == "////")
        #expect(reason { _ = try HanlinContactOperationRequest.decode(escaped, inputBudget: budget) }
                == "contact_request_byte_limit_exceeded")
    }

    #if canImport(Contacts)
    @Test
    func rejectedNativePatchDoesNotModifyTheOriginalContact() {
        let contact = CNMutableContact()
        contact.givenName = "Retained"
        contact.familyName = "Family"
        let identifier = contact.identifier
        var fields = HanlinContactFields()
        fields.givenName = "Changed"
        fields.phones = [.init(value: "1"), .init(value: "2")]
        var budget = HanlinAppleContactsInputBudget.standard
        budget.maximumCollectionElements = 1
        #expect(reason { try HanlinAppleContactsService.apply(fields, to: contact, inputBudget: budget) }
                == "contact_collection_limit_exceeded")
        #expect(contact.identifier == identifier && contact.givenName == "Retained")
        #expect(contact.familyName == "Family" && contact.phoneNumbers.isEmpty)
    }

    @Test
    func admittedNativeImagePatchUsesTheExactOriginalBytes() throws {
        let data = try pngFixture()
        let contact = CNMutableContact()
        contact.familyName = "Retained"
        let identifier = contact.identifier
        var fields = HanlinContactFields()
        fields.givenName = "חדש"
        fields.imageBase64 = data.base64EncodedString()
        var budget = HanlinAppleContactsInputBudget.standard
        budget.maximumStringUTF8Bytes = "חדש".utf8.count
        budget.maximumTotalStringUTF8Bytes = "חדש".utf8.count
        budget.maximumImageDataBytes = data.count
        try HanlinAppleContactsService.apply(fields, to: contact, inputBudget: budget)
        #expect(contact.imageData == data)
        #expect(contact.identifier == identifier && contact.givenName == "חדש" && contact.familyName == "Retained")
    }

    @Test
    func nativeVCardPreparationPreservesOrderAndExactByteAdmission() throws {
        let data = try vCardFixture()
        let original = data
        var budget = HanlinAppleContactsInputBudget.standard
        budget.maximumVCardDataBytes = data.count
        budget.maximumImportedContacts = 2
        // Opaque native vCard data has its own allowance, not this structured
        // request-string bound. The original parser decides its native fields.
        budget.maximumStringUTF8Bytes = 1
        let contacts = try HanlinAppleContactsService.preparedVCardContacts(data.base64EncodedString(), inputBudget: budget)
        #expect(contacts.map(\.givenName) == ["אחד", "Two 👋"])
        #expect(contacts.first?.emailAddresses.first.map { $0.value as String } == "first@example.test")
        #expect(data == original)
        budget.maximumVCardDataBytes -= 1
        #expect(reason {
            _ = try HanlinAppleContactsService.preparedVCardContacts(data.base64EncodedString(), inputBudget: budget)
        } == "contact_vcard_byte_limit_exceeded")
    }

    @Test
    func nativeVCardCountIsCheckedBeforeMutableBatchPreparation() throws {
        let data = try vCardFixture()
        var budget = HanlinAppleContactsInputBudget.standard
        budget.maximumVCardDataBytes = data.count
        budget.maximumImportedContacts = 1
        #expect(reason {
            _ = try HanlinAppleContactsService.preparedVCardContacts(data.base64EncodedString(), inputBudget: budget)
        } == "contact_import_count_limit_exceeded")
    }

    @Test(arguments: [false, true])
    func cancellationPrecedesNewPolicyAndNativeEntry(_ preparation: Bool) async {
        let service = HanlinAppleContactsService()
        var budget = HanlinAppleContactsInputBudget.standard
        budget.maximumStringUTF8Bytes = 0
        let capturedBudget = budget
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            if preparation {
                _ = try HanlinAppleContactsService.preparedVCardContacts("invalid", inputBudget: capturedBudget)
            } else {
                _ = try await service.execute(.init(operation: .authorizationStatus), inputBudget: capturedBudget)
            }
        }
        await #expect(throws: CancellationError.self) { try await task.value }
    }

    private func vCardFixture() throws -> Data {
        let first = CNMutableContact()
        first.givenName = "אחד"
        first.emailAddresses = [.init(label: CNLabelWork, value: "first@example.test" as NSString)]
        let second = CNMutableContact()
        second.givenName = "Two 👋"
        return try CNContactVCardSerialization.data(with: [first, second])
    }

    private func pngFixture() throws -> Data {
        let rgba = Data([255, 0, 0, 255])
        let provider = try #require(CGDataProvider(data: rgba as CFData))
        let image = try #require(CGImage(width: 1, height: 1, bitsPerComponent: 8,
            bitsPerPixel: 32, bytesPerRow: 4, space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
            provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent))
        let output = NSMutableData()
        let destination = try #require(CGImageDestinationCreateWithData(output, "public.png" as CFString, 1, nil))
        CGImageDestinationAddImage(destination, image, nil)
        #expect(CGImageDestinationFinalize(destination))
        return output as Data
    }
    #endif

    private func reason(_ action: () throws -> Void) -> String? {
        do { try action(); return nil }
        catch HanlinAppleDeviceServiceError.invalidRequest(let reason) { return reason }
        catch { return "unexpected_error: \(error)" }
    }
}
