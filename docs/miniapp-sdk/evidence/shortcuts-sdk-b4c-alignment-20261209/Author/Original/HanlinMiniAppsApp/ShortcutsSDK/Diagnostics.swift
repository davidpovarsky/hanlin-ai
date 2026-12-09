// GENERATED from iTorahShortcutsKit/HostIntegration/Diagnostics.swift.template
import AppIntents
import Foundation
import iTorahShortcutsActions

struct iTorahReadDiagnosticsIntent:AppIntent {
    static let title:LocalizedStringResource="Read SDK Diagnostics"
    static let supportedModes:IntentModes = .background
    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        .result(value:try ActionDiagnostics.report())
    }
}
struct iTorahPruneSessionsIntent:AppIntent {
    static let title:LocalizedStringResource="Prune Expired SDK Sessions"
    static let supportedModes:IntentModes = .background
    func perform() async throws -> some IntentResult & ReturnsValue<Int> {
        let count=try ActionSessions.prune(feature:"picker-sessions",olderThan:3600)
            + ActionSessions.prune(feature:"device-snapshots",olderThan:600)
            + ActionSessions.prune(feature:"snippets",olderThan:3600)
            + ActionSessions.prune(feature:"snippet-choices",olderThan:3600)
            + ActionDiagnostics.prune()
        return .result(value:count)
    }
}
