import Foundation
import HanlinHostContracts
import HanlinPlatformContracts
import TorahInspectorCore

/// Original native aliases are retained. The source schema is descriptor revision 2.
/// The library operations expose what the host's registered providers support.
public enum HanlinTorahOperation: String, CaseIterable, Codable, Sendable {
    case read = "torah_get_section"
    case search = "torah_search_text"
    case cite = "torah_cite"
    case insertQuote = "torah_insert_quote"
    /// Whole commentary texts. Same alias as the application's original links tool.
    case links = "torah_get_links"
    case findWorks = "torah_find_works"
    case contents = "torah_get_contents"
    case workDetails = "torah_get_work_details"
    case resolveReference = "torah_resolve_reference"

    /// Every operation that only reads. A host opts in to what it wants to offer;
    /// the default access keeps the original three.
    public static let reading: Set<Self> = Set(allCases).subtracting([.insertQuote])
}

/// A transient projection returned by the original host, never a saved grant.
/// Every use is rechecked through HanlinTorahHostAuthority.
public struct HanlinTorahAccess: Equatable, Sendable {
    public let context: HanlinHostContext
    public let providerIDs: Set<String>
    public let operations: Set<HanlinTorahOperation>
    public let allowNetwork: Bool

    public init(context: HanlinHostContext, providerIDs: Set<String>,
                operations: Set<HanlinTorahOperation> = [.read, .search, .cite],
                allowNetwork: Bool = false) {
        self.context = context
        self.providerIDs = providerIDs
        self.operations = operations
        self.allowNetwork = allowNetwork
    }

    func validate(context expected: HanlinHostContext) throws {
        guard context == expected else { throw HanlinHostError.staleContext }
        guard providerIDs.count <= 16, providerIDs.allSatisfy(Self.validProviderID) else {
            throw HanlinHostError.invalidArguments
        }
    }

    static func validProviderID(_ value: String) -> Bool {
        !value.isEmpty && value.utf8.count <= 80 && value.unicodeScalars.allSatisfy {
            (48...57).contains($0.value) || (65...90).contains($0.value)
                || (97...122).contains($0.value) || [45, 46, 95].contains($0.value)
        }
    }

    var hasNativeInsertionAnchor: Bool {
        guard let object = context.objectReference, !object.isEmpty,
              let revision = context.sourceRevision, !revision.isEmpty,
              !context.selectionReferences.isEmpty else { return false }
        return object.utf8.count <= 4_096 && revision.utf8.count <= 4_096
            && context.selectionReferences.count <= 128
            && context.selectionReferences.allSatisfy { !$0.isEmpty && $0.utf8.count <= 4_096 }
    }
}

public typealias HanlinTorahCatalogAccess =
    @Sendable (HanlinHostContext) async throws -> HanlinTorahAccess
public typealias HanlinTorahInvocationAccess =
    @Sendable (HanlinHostInvocation, HanlinTorahOperation) async throws -> HanlinTorahAccess

/// Both callbacks are required; there is no permissive default.
/// The original host must check its live app/account/Space/scene, selection,
/// document revision, catalog revision, invocation reservation, cancellation and
/// effective tool consent. Invocation validation is repeated after suspensions:
/// it rechecks the existing policy and must not present another consent dialog.
/// Inspector hosts also validate their original TorahInspectorAIContext here.
public struct HanlinTorahHostAuthority: Sendable {
    public let catalogAccess: HanlinTorahCatalogAccess
    public let invocationAccess: HanlinTorahInvocationAccess

    public init(catalogAccess: @escaping HanlinTorahCatalogAccess,
                invocationAccess: @escaping HanlinTorahInvocationAccess) {
        self.catalogAccess = catalogAccess
        self.invocationAccess = invocationAccess
    }
}

public typealias HanlinTorahNativeQuoteHandler =
    @Sendable (HanlinHostInvocation, TorahCitation) async throws -> HanlinHostExecutionResult

/// An actual original editor mutation, not a UI action or an unsaved draft.
/// The host owns final consent, atomic expected-revision/selection checking,
/// durable idempotency/journal and an honest correlated receipt. No target or
/// quote body is accepted from model arguments. The citation is freshly read.
/// After entering this callback, a thrown error cannot establish no effect.
public struct HanlinTorahNativeQuoteInsertion: Sendable {
    public let insert: HanlinTorahNativeQuoteHandler
    public init(insert: @escaping HanlinTorahNativeQuoteHandler) { self.insert = insert }
}
