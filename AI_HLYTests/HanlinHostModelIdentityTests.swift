import Foundation
import HanlinAgentCore
import HanlinChatCore
import HanlinHostContracts
import Security
import SwiftData
import Testing
@testable import AI_Hanlin

/// Uses the original admission, catalog, protected credentials and engine factories.
/// No process-global application context is installed and no HTTP request is sent.
/// The CoreAI metadata-only folder is deliberately not a valid inference export.
@Suite("Original host model provider identity", .serialized)
@MainActor
struct HanlinHostModelIdentityTests {
    @Test("Two original providers sharing one wire dialect keep distinct host references")
    func sameWireDialectKeepsExactCatalogProviderIdentity() async throws {
        let fixture = try RemoteFixture()
        defer { fixture.removeOwnedCredentials() }
        var references: [HanlinModelReference] = []
        for row in fixture.models {
            let admission = try HanlinApplicationHostModelAdmission(
                context: fixture.context, id: row.id, requireCurrentHost: {})
            let configuration = try admission.configuration()
            #expect(HanlinAISDKProviderFactory.descriptor(for: configuration).kind == .openAICompatible)
            let prepared = try await admission.prepare()
            #expect(prepared.model.id == row.id)
            #expect(prepared.model.provider == row.company)
            #expect(prepared.reference.provider == row.company)
            #expect(prepared.reference.provider != HanlinAISDKProviderFactory.descriptor(for: configuration).kind.rawValue)
            #expect(prepared.reference.modelID == "shared-wire-model")
            #expect(await prepared.engine.providerDescriptor.kind == .openAICompatible)
            let encoded = String(decoding: try JSONEncoder().encode(prepared.reference), as: UTF8.self)
            #expect(!encoded.contains(fixture.secret))
            references.append(prepared.reference)
        }
        #expect(references.count == 2)
        #expect(references[0].provider != references[1].provider)
        #expect(references[0].modelID == references[1].modelID)
        #expect(try fixture.context.fetchCount(FetchDescriptor<AllModels>()) == 2)
    }

    @Test("Preparing through the original admission retains durable provider revocation")
    func changedProviderInAnotherContextCannotPrepare() async throws {
        let fixture = try RemoteFixture()
        defer { fixture.removeOwnedCredentials() }
        let row = fixture.models[0]
        let admission = try HanlinApplicationHostModelAdmission(
            context: fixture.context, id: row.id, requireCurrentHost: {})
        let writer = ModelContext(fixture.container)
        writer.autosaveEnabled = false
        let identifier = try #require(row.company)
        let provider = try HanlinApplicationModelAccess(context: writer).provider(identifier)
        provider.requestURL = "https://changed-host-identity.invalid/v1"
        try writer.save()
        do {
            _ = try await admission.prepare()
            Issue.record("A changed durable provider must not prepare the captured engine.")
        } catch HanlinHostError.staleContext { }
        withExtendedLifetime(writer) {}
    }

    @Test("A revoked host cannot prepare an otherwise unchanged original model")
    func revokedHostCannotPrepare() async throws {
        let fixture = try RemoteFixture()
        defer { fixture.removeOwnedCredentials() }
        let lease = HostLease()
        let admission = try HanlinApplicationHostModelAdmission(
            context: fixture.context, id: fixture.models[0].id,
            requireCurrentHost: { try lease.requireCurrent() })
        lease.current = false
        do {
            _ = try await admission.prepare()
            Issue.record("A revoked original host must not receive a prepared engine.")
        } catch HanlinHostError.staleContext { }
    }

    @Test("CoreAI configuration preserves the actual catalog provider and exact native API",
        arguments: ["COREAI", "coreai"])
    func coreAIConfigurationPreservesCatalogIdentity(company: String) throws {
        let fixture = try CoreAIMetadataFixture(company: company)
        defer { fixture.removeOwnedResources() }
        let configuration = try HanlinCoreAIModelCatalogAdapter.configuration(for: fixture.model)
        #expect(configuration.company == company)
        #expect(configuration.apiType == HanlinCoreAIProvider.apiType)
        #expect(configuration.baseModelID == fixture.model.name)
        #expect(configuration.apiKey.isEmpty)
        #expect(configuration.endpoint.isFileURL)
        #expect(HanlinAISDKProviderFactory.descriptor(for: configuration).kind == .appleOnDevice)
        #expect(try fixture.context.fetchCount(FetchDescriptor<APIKeys>()) == 0)
        do {
            _ = try HanlinAISDKAgentEngine(configuration: configuration)
            Issue.record("CoreAI configuration cannot construct a network provider.")
        } catch HanlinAISDKError.nativeProviderInjectionRequired { }
    }

    @Test("CoreAI host preparation uses original native validation without any provider credential",
        .enabled(if: HanlinCoreAIModelCatalogAdapter.runtimeAvailable))
    func coreAIHostUsesOriginalNativeFactoryWithoutProviderRows() async throws {
        let fixture = try CoreAIMetadataFixture()
        defer { fixture.removeOwnedResources() }
        let admission = try HanlinApplicationHostModelAdmission(
            context: fixture.context, id: fixture.model.id, requireCurrentHost: {})
        #expect(admission.isCoreAI && !admission.isNative && !admission.isLocal)
        let configuration = try admission.configuration()
        #expect(configuration.company == fixture.model.company)
        #expect(configuration.apiKey.isEmpty)
        #expect(try fixture.context.fetchCount(FetchDescriptor<APIKeys>()) == 0)
        do {
            _ = try await admission.prepare()
            Issue.record("The original native loader must reject this metadata-only fixture.")
        } catch HanlinAISDKError.nativeProviderInjectionRequired {
            Issue.record("CoreAI host preparation must enter its original native factory, not generic network resolution.")
        } catch HanlinCoreAIProviderError.frameworkUnavailable {
            Issue.record("This case requires the actual available optional CoreAI runtime.")
        } catch is HanlinApplicationModelConfigurationError {
            Issue.record("An admitted CoreAI row must not seek a remote provider.")
        } catch is HanlinHostError {
            Issue.record("The original native factory, not remote admission, must reject the invalid export.")
        } catch is CancellationError {
            Issue.record("This uncancelled fixture must reach original native export validation.")
        } catch {
            // The actual original Apple export validator rejects the deliberately
            // incomplete metadata. This is routing evidence, never model readiness.
        }
        #expect(try fixture.context.fetchCount(FetchDescriptor<APIKeys>()) == 0)
    }

    @Test("CoreAI host admission observes model removal and revocation from another context",
        .enabled(if: HanlinCoreAIModelCatalogAdapter.runtimeAvailable), arguments: [false, true])
    func coreAIAdmissionRetainsCurrentModelAndResources(removeResources: Bool) throws {
        let fixture = try CoreAIMetadataFixture()
        defer { fixture.removeOwnedResources() }
        let admission = try HanlinApplicationHostModelAdmission(
            context: fixture.context, id: fixture.model.id, requireCurrentHost: {})
        try admission.requireCurrent()
        let writer = ModelContext(fixture.container)
        writer.autosaveEnabled = false
        if removeResources {
            try FileManager.default.removeItem(at: fixture.resources)
        } else {
            let row = try HanlinApplicationModelAccess(context: writer).model(fixture.model.id)
            row.isHidden = true
            try writer.save()
        }
        #expect(throws: HanlinApplicationModelConfigurationError.modelUnavailable(fixture.model.id)) {
            try admission.requireCurrent()
        }
        #expect(try fixture.context.fetchCount(FetchDescriptor<APIKeys>()) == 0)
        withExtendedLifetime(writer) {}
    }

    @Test("An unavailable CoreAI export cannot be replaced by a provider-shaped catalog row")
    func missingCoreAIExportRemainsUnavailable() throws {
        let fixture = try CoreAIMetadataFixture()
        defer { fixture.removeOwnedResources() }
        try FileManager.default.removeItem(at: fixture.resources)
        let provider = APIKeys(company: "COREAI", isHidden: false, from: .custom)
        fixture.context.insert(provider)
        try fixture.context.save()
        #expect(throws: HanlinApplicationModelConfigurationError.modelUnavailable(fixture.model.id)) {
            _ = try HanlinApplicationHostModelAdmission(
                context: fixture.context, id: fixture.model.id, requireCurrentHost: {})
        }
    }

    @MainActor private final class HostLease {
        var current = true
        func requireCurrent() throws {
            guard current else { throw HanlinHostError.staleContext }
        }
    }

    @MainActor private final class RemoteFixture {
        let container: ModelContainer
        let credentials: HanlinApplicationCredentials
        let models: [AllModels]
        let secret = "synthetic-host-identity-" + UUID().uuidString
        var context: ModelContext { container.mainContext }

        init() throws {
            let container = try ModelContainer(for: AllModels.self, APIKeys.self,
                configurations: ModelConfiguration(isStoredInMemoryOnly: true,
                    groupContainer: .none, cloudKitDatabase: .none))
            let policy = HanlinApplicationCredentials(service: "hanlin.host-identity." + UUID().uuidString)
            HanlinApplicationCredentialRegistry.shared.register(container, credentials: policy)
            self.container = container
            credentials = policy
            models = ["HOST_IDENTITY_A", "HOST_IDENTITY_B"].enumerated().map { index, company in
                AllModels(name: "shared-wire-model", displayName: company, position: index,
                    company: company, supportsToolUse: false, systemProvision: false)
            }
            for row in models { container.mainContext.insert(row) }
            do {
                for row in models {
                    let provider = APIKeys(name: row.displayName, company: row.company,
                        requestURL: "https://host-identity.invalid/v1", isHidden: false,
                        autoProbeCapabilities: false)
                    try HanlinAppProviderCredentials.shared.insert(provider, value: secret,
                        in: container.mainContext)
                }
            } catch {
                removeOwnedCredentials()
                throw error
            }
        }

        func removeOwnedCredentials() {
            SecItemDelete([kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: credentials.service] as CFDictionary)
        }
    }

    @MainActor private final class CoreAIMetadataFixture {
        let container: ModelContainer
        let model: AllModels
        let resources: URL
        var context: ModelContext { container.mainContext }

        init(company: String = "COREAI") throws {
            container = try ModelContainer(for: AllModels.self, APIKeys.self,
                configurations: ModelConfiguration(isStoredInMemoryOnly: true,
                    groupContainer: .none, cloudKitDatabase: .none))
            let identifier = UUID()
            resources = HanlinCoreAIModelCatalogAdapter.resourceURL(identifier)
            model = AllModels(id: identifier, name: "coreai-" + identifier.uuidString.lowercased(),
                displayName: "Metadata-only identity fixture", position: 0, company: company,
                supportsToolUse: false, systemProvision: false)
            try #require(!FileManager.default.fileExists(atPath: resources.path))
            try FileManager.default.createDirectory(at: resources, withIntermediateDirectories: true)
            do {
                try Data("{}".utf8).write(to: resources.appending(path: "metadata.json"))
                container.mainContext.insert(model)
                try container.mainContext.save()
            } catch {
                try? FileManager.default.removeItem(at: resources)
                throw error
            }
        }

        func removeOwnedResources() {
            try? FileManager.default.removeItem(at: resources)
        }
    }
}
