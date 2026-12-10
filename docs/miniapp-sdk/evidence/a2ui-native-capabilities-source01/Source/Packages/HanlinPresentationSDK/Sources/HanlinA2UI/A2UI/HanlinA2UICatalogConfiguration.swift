#if canImport(SwiftUI)
import A2UICore
import A2UISwiftUI
import BasicCatalog
import BasicCatalogSwiftUI
import Foundation
import HanlinPresentationKit

public enum HanlinA2UICatalogConfigurationError: Error, Equatable, Sendable {
    case invalidReference, invalidCatalogID, reservedCatalogID
    case duplicateCatalogID, duplicateReference, emptyCatalog
    case invalidComponentName, duplicateComponentName
    case configurationAlreadyBound
}

/// Host-installed original implementations. The same values supply schemas and native builders;
/// model content cannot supply code, functions, a listener, or a separate schema.
public struct HanlinA2UICatalogExtension: Sendable {
    public let reference: PresentationReference
    public let catalogID: String
    fileprivate let components: [ComponentImplementation]

    public var componentNames: [String] { components.map(\.name).sorted() }

    public init(reference: PresentationReference, catalogID: String,
                components: [ComponentImplementation]) throws {
        guard Self.isExactIdentifier(reference.id), reference.version > 0 else {
            throw HanlinA2UICatalogConfigurationError.invalidReference
        }
        guard Self.isExactIdentifier(catalogID) else {
            throw HanlinA2UICatalogConfigurationError.invalidCatalogID
        }
        guard catalogID != HanlinA2UIIngress.catalogID,
              catalogID != HanlinA2UIIngress.mediaCatalogID else {
            throw HanlinA2UICatalogConfigurationError.reservedCatalogID
        }
        guard !components.isEmpty else { throw HanlinA2UICatalogConfigurationError.emptyCatalog }
        var names: Set<String> = []
        for component in components {
            // The original Surface never renders its reserved Placeholder node type.
            guard Self.isExactIdentifier(component.name), component.name != "Placeholder" else {
                throw HanlinA2UICatalogConfigurationError.invalidComponentName
            }
            guard names.insert(component.name).inserted else {
                throw HanlinA2UICatalogConfigurationError.duplicateComponentName
            }
        }
        self.reference = reference
        self.catalogID = catalogID
        self.components = components
    }

    fileprivate var nativeCatalog: Catalog<ComponentImplementation> {
        // Original v1 Catalog supplies only its renderer-local @index function automatically.
        // There is deliberately no function, theme, factory, or arbitrary AnyCatalog input.
        Catalog(id: catalogID, protocolVersion: .v10, components: components)
    }

    private static func isExactIdentifier(_ value: String) -> Bool {
        !value.isEmpty && value == value.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

/// Immutable admission and rendering inputs for the original processor, not a registry or
/// action permission. Binding a configuration never advertises it to a model.
public struct HanlinA2UICatalogConfiguration: Sendable {
    public static let standard = Self(validatedExtensions: [])
    private let extensions: [HanlinA2UICatalogExtension]

    public var catalogIDs: [String] {
        [HanlinA2UIIngress.catalogID, HanlinA2UIIngress.mediaCatalogID] + extensions.map(\.catalogID)
    }
    public var extensionReferences: [PresentationReference] { extensions.map(\.reference) }

    public init(extensions: [HanlinA2UICatalogExtension]) throws {
        var ids: Set<String> = []
        var references: Set<PresentationReference> = []
        // Preserve the deliberate Basic/Media overlap; custom names may shadow neither.
        var names = Set(BasicCatalog.makeCatalog(version: .v10).components.keys)
        names.formUnion(HanlinMediaCatalog.makeCatalog().components.keys)
        for item in extensions {
            guard ids.insert(item.catalogID).inserted else {
                throw HanlinA2UICatalogConfigurationError.duplicateCatalogID
            }
            guard references.insert(item.reference).inserted else {
                throw HanlinA2UICatalogConfigurationError.duplicateReference
            }
            for name in item.componentNames {
                guard names.insert(name).inserted else {
                    throw HanlinA2UICatalogConfigurationError.duplicateComponentName
                }
            }
        }
        self.init(validatedExtensions: extensions.sorted { $0.catalogID < $1.catalogID })
    }

    private init(validatedExtensions: [HanlinA2UICatalogExtension]) {
        extensions = validatedExtensions
    }

    /// Advertise the actual platform builders through the original capability serializer.
    /// This disposable processor never receives content or installs an action handler/listener.
    /// Legacy wire admission and history keep their original schema catalogs.
    @MainActor
    public func rendererCapabilitiesJSON(includeInlineCatalogs: Bool = false) throws -> Data {
        let scratch = MessageProcessor(catalogs: nativeCatalogs(locale: .current))
        defer { scratch.dispose() }
        let capabilities = try scratch.getRendererCapabilities(options: .init(
            protocolVersion: .v10, includeInlineCatalogs: includeInlineCatalogs
        ))
        return try JSONEncoder().encode(capabilities)
    }

    var schemaCatalogs: [AnyCatalog] {
        [BasicCatalog.makeCatalog(version: .v10), HanlinMediaCatalog.makeCatalog()]
            + extensions.map { $0.nativeCatalog.eraseToAnyCatalog() }
    }

    @MainActor
    func nativeCatalogs(locale: Locale) -> [Catalog<ComponentImplementation>] {
        #if os(iOS)
        let standard = [
            HanlinMediaCatalogImplementation.basicCatalog(locale: locale),
            HanlinMediaCatalogImplementation.makeCatalog(locale: locale)
        ]
        #else
        // Retain the original platform boundary: Media has no new non-iOS renderer here.
        let standard = [BasicCatalogImplementation.makeCatalog(version: .v10, locale: locale)]
        #endif
        return standard + extensions.map(\.nativeCatalog)
    }
}
#endif
