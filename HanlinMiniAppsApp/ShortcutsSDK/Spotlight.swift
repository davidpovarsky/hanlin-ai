// GENERATED from iTorahShortcutsKit/HostIntegration/Spotlight.swift.template
import AppIntents
import Foundation
import iTorahShortcutsActions

struct iTorahIndexSearchItemsIntent:AppIntent {
    static let title:LocalizedStringResource="Index Searchable Items"
    static let supportedModes:IntentModes = .background
    @Parameter(title:"Items JSON") var json:String
    static var parameterSummary:some ParameterSummary { Summary("Index searchable items from \(\.$json)") }
    func perform() async throws -> some IntentResult & ReturnsValue<Int> {
        .result(value:try await NativeSearchIndex.index(json:json))
    }
}
struct iTorahRemoveSearchIndexIntent:AppIntent {
    static let title:LocalizedStringResource="Remove App Search Index"
    static let description=IntentDescription("Remove only the SDK's own Spotlight index; source documents are unchanged.")
    static let supportedModes:IntentModes = .background
    func perform() async throws -> some IntentResult {
        try await requestConfirmation(actionName:.continue,dialog:"Remove this application's iTorah search index?")
        try await NativeSearchIndex.removeOwnIndex()
        return .result()
    }
}
