import Foundation

enum BridgeCopy: String, CaseIterable {
    case settings, openSettingsHint, status, app, device, clients, noClients
    case scope, account, workspace, document, connection, availability
    case connect, disconnect, retry, revoke, pending, actionFailed
    case permissions, permissionExplanation, selectedText, writeAccess, allowed, notAllowed
    case allowSelection, stopSelection, allowWrites, stopWrites
    case tools, noTools, readOnly, changesContent, activity, noActivity, tool
    case disabled, disconnected, connecting, connected, busy, reconnecting, expired, failed
    case authenticationRequired, permissionRequired, connectionUnavailable, requestTimedOut
    case requestCancelled, writeNeedsReview, requestConflict, updateRequired
    case completed, denied, cancelled, timedOut, needsReview, recorded

    var key: String { "bridge." + rawValue }

    func text(in locale: Locale) -> String {
        // Explicit bundle selection also honors a host's per-window SwiftUI locale.
        let language = locale.language.languageCode?.identifier == "he" ? "he" : "en"
        let localizedBundle = Bundle.module.path(forResource: language, ofType: "lproj")
            .flatMap(Bundle.init(path:)) ?? Bundle.module
        return localizedBundle.localizedString(forKey: key, value: key, table: nil)
    }
}
