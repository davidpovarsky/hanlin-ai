import AppIntents
import Foundation
import SwiftUI

// Public API availability probe only. Not original Hanlin module or old SDK build.
// The following four property blocks are byte-identical to the 1900eb228 source.
@available(macOS 26.0, *)
struct RoutingAvailabilityEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Routing Availability Entity"
    static let defaultQuery = RoutingAvailabilityQuery()
    let id: String
    var displayRepresentation: DisplayRepresentation { .init(title: "\(id)") }
}
@available(macOS 26.0, *)
struct RoutingAvailabilityQuery: EnumerableEntityQuery, EntityStringQuery {
    #if compiler(>=6.4)
    @available(iOS 27.0, macOS 27.0, macCatalyst 27.0, tvOS 27.0, watchOS 27.0, visionOS 27.0, *)
    public static var allowedExecutionTargets: IntentExecutionTargets {
        [.main, .appIntentsExtension]
    }
    #endif
    init() {}
    func entities(for identifiers: [String]) async throws -> [RoutingAvailabilityEntity] {
        identifiers.map { RoutingAvailabilityEntity(id: $0) }
    }
    func allEntities() async throws -> [RoutingAvailabilityEntity] { [] }
    func entities(matching string: String) async throws -> [RoutingAvailabilityEntity] { [] }
}
@available(macOS 26.0, *)
struct RoutingAvailabilityIntent: AppIntent {
    #if compiler(>=6.4)
    @available(iOS 27.0, macOS 27.0, macCatalyst 27.0, tvOS 27.0, watchOS 27.0, visionOS 27.0, *)
    public static var allowedExecutionTargets: IntentExecutionTargets {
        [.main, .appIntentsExtension]
    }
    #endif
    static let title: LocalizedStringResource = "Routing Availability"
    func perform() async throws -> some IntentResult { .result() }
}
@available(macOS 26.0, *)
struct RoutingAvailabilitySnippet: SnippetIntent {
    #if compiler(>=6.4)
    @available(iOS 27.0, macOS 27.0, macCatalyst 27.0, tvOS 27.0, watchOS 27.0, visionOS 27.0, *)
    public static var allowedExecutionTargets: IntentExecutionTargets {
        [.main, .appIntentsExtension]
    }
    #endif
    static let title: LocalizedStringResource = "Routing Availability Snippet"
    func perform() async throws -> some IntentResult & ShowsSnippetView {
        .result(view: Text("Availability only; never rendered"))
    }
}
@available(macOS 26.0, *)
struct RoutingAvailabilityToggle: SetValueIntent {
    #if compiler(>=6.4)
    @available(iOS 27.0, macOS 27.0, macCatalyst 27.0, tvOS 27.0, watchOS 27.0, visionOS 27.0, *)
    public static var allowedExecutionTargets: IntentExecutionTargets {
        [.main, .appIntentsExtension]
    }
    #endif
    static let title: LocalizedStringResource = "Routing Availability Toggle"
    @Parameter(title: "Value") var value: Bool
    func perform() async throws -> some IntentResult { .result() }
}
