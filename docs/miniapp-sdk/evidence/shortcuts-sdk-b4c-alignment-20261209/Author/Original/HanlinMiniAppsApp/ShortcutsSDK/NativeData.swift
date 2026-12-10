// GENERATED from iTorahShortcutsKit/HostIntegration/NativeData.swift.template
import AppIntents
import Foundation
import LinkPresentation
import iTorahShortcutsActions

@UnionValue
enum iTorahNativeValue {
    case text(String)
    case richText(AttributedString)
    case integer(Int)
    case decimal(Double)
    case boolean(Bool)
    case date(Date)
    case duration(Duration)
    case url(URL)
    case money(IntentCurrencyAmount)
    case payment(IntentPaymentMethod)
    case personName(PersonNameComponents)
    case dateParts(DateComponents)
    case distance(Measurement<UnitLength>)
    case link(LinkMetadata)
    static let typeDisplayRepresentation:TypeDisplayRepresentation = "iTorah Native Value"
    static let caseDisplayRepresentations:[Cases:DisplayRepresentation] = [
        .text:"Text",.richText:"Rich Text",.integer:"Integer",.decimal:"Decimal",.boolean:"Boolean",.date:"Date",.duration:"Duration",
        .url:"URL",.money:"Currency Amount",.payment:"Payment Method Label",.personName:"Name Components",
        .dateParts:"Date Components",.distance:"Distance",.link:"Link Metadata"]
}
struct iTorahCreateNativeValuesIntent:AppIntent {
    static let title:LocalizedStringResource = "Create Native Values"
    static let supportedModes:IntentModes = .background
    @Parameter(title:"Values JSON") var json:String
    static var parameterSummary:some ParameterSummary { Summary("Create native values from \(\.$json)") }
    @MainActor func perform() async throws -> some IntentResult & ReturnsValue<[iTorahNativeValue]> {
        let specs=try NativeValueSpec.parse(json)
        let values:[iTorahNativeValue]=try specs.map { s in
            switch s.type {
            case .text:return .text(s.text!)
            case .richText:return .richText(try AttributedString(markdown:s.text!,options:.init(interpretedSyntax:.inlineOnlyPreservingWhitespace)))
            case .integer:return .integer(s.integer!)
            case .decimal:return .decimal(s.number!)
            case .boolean:return .boolean(s.boolean!)
            case .date:return .date(try s.validatedDate())
            case .duration:return .duration(.seconds(s.number!))
            case .url:return .url(try s.validatedURL())
            case .money:return .money(try s.validatedMoney())
            case .paymentMethod:return .payment(try s.validatedPayment())
            case .personName:return .personName(try s.validatedName())
            case .dateComponents:return .dateParts(try s.validatedDateParts())
            case .distance:return .distance(try s.validatedDistance())
            case .link:return .link(try s.validatedLink())
            }
        }
        return .result(value:values)
    }
}
struct iTorahCreateLinkMetadataIntent:AppIntent {
    static let title:LocalizedStringResource = "Create Rich Link"
    static let supportedModes:IntentModes = .background
    @Parameter(title:"URL") var url:URL
    @Parameter(title:"Title") var linkTitle:String?
    @Parameter(title:"Cover Image") var cover:IntentFile?
    @Parameter(title:"Icon") var icon:IntentFile?
    @Parameter(title:"Legacy Link Presentation",default:false) var legacy:Bool
    static var parameterSummary:some ParameterSummary { Summary("Create rich link for \(\.$url)") { \.$linkTitle;\.$cover;\.$icon;\.$legacy } }
    @MainActor func perform() async throws -> some IntentResult & ReturnsValue<LinkMetadata> {
        .result(value:try NativeLinkFactory.make(url:url,title:linkTitle,cover:cover?.data,icon:icon?.data,legacy:legacy))
    }
}
struct iTorahAskTextIntent:AppIntent {
    static let title:LocalizedStringResource = "Ask for Text"
    static let supportedModes:IntentModes = .background
    @Parameter(title:"Prompt",default:"Enter text") var prompt:String
    @Parameter(title:"Text") var text:String?
    static var parameterSummary:some ParameterSummary { Summary("Ask \(\.$prompt)") { \.$text } }
    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        if let text {return .result(value:text)}
        return .result(value:try await $text.requestValue(IntentDialog(stringLiteral:prompt)))
    }
}
struct iTorahAskDurationIntent:AppIntent {
    static let title:LocalizedStringResource = "Choose Duration"
    static let supportedModes:IntentModes = .background
    @Parameter(title:"Duration",requestValueDialog:"Choose a duration") var duration:Duration
    static var parameterSummary:some ParameterSummary { Summary("Choose \(\.$duration)") }
    func perform() async throws -> some IntentResult & ReturnsValue<Duration> { .result(value:duration) }
}
struct iTorahChooseContactIntent:AppIntent {
    static let title:LocalizedStringResource = "Choose Contact"
    static let supportedModes:IntentModes = .background
    @Parameter(title:"Contact",mode:.contact) var contact:IntentPerson
    static var parameterSummary:some ParameterSummary { Summary("Choose \(\.$contact)") }
    func perform() async throws -> some IntentResult & ReturnsValue<IntentPerson> { .result(value:contact) }
}
