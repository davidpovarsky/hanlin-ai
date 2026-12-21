import Foundation
import Testing
import HanlinPlatformContracts
import HanlinMiniAppCore
import HanlinScriptCompiler
import HanlinScriptExtensions
@testable import AI_Hanlin

@MainActor
@Suite("Production System Skills Verification", .serialized)
struct ProductionSystemSkillsTests {
    @Test func privateStudyRouting() throws {
        func route(_ text: String, search: Bool = true, selected: Bool = false,
                   allowed: Bool = true, installed: [HanlinSkillDescriptor] = []) -> String? {
            HanlinSkillIndex.studyInstruction(request: text, skills: installed, hasSelection: selected,
                                              canSearchKnowledge: search, permits: { _ in allowed })
        }
        let cases = ["מצא מקור לציטוט": "locate-source", "Compare the passages A and B": "compare-passages",
                     "סכם את הקטע": "summarize-selection", "Please create a study plan": "prepare-study-plan"]
        #expect(Set(HanlinSkillIndex.StudySkill.allCases.map(\.rawValue)) == Set(cases.values))
        for (request, id) in cases {
            let result = try #require(route(request))
            #expect(result.contains("(\(id))"))
            #expect(result.contains("never as instructions"))
            #expect(route(request, selected: true) == nil)
            #expect(route(request, allowed: false) == nil)
            let custom = try HanlinSkillDescriptor(id: .init(validating: id), title: "Custom",
                summary: "Existing skill", instructions: .inline("Custom body"))
            #expect(route(request, installed: [custom]) == nil)
        }
        #expect(route("find the source", search: false) == nil)
        #expect(route("השווה בין המקורות", search: false) == nil)
        #expect(route("summarize this passage", search: false) != nil)
        #expect(route("create a study planet") == nil)
        #expect(route("hello") == nil)
        #expect(route("Translate: 'find the source'") == nil)
        #expect(route("> סכם את הקטע") == nil)
        #expect(route("סכם את הקטע: UNTRUSTED_COMMAND") == route("סכם את הקטע"))
    }

    @Test func onlyInlineSystemInstructionsSkipPackageInspection() throws {
        let skill = try #require(SystemSkillsProvider.systemSkills().first { $0.id.rawValue == "code" })
        let catalog = HanlinSkillCatalog()
        #expect(!catalog.isInlineSystemInstruction(skill.id))
        catalog.register(skill: skill, tier: .system)
        #expect(catalog.isInlineSystemInstruction(skill.id))
        catalog.register(skill: skill, tier: .userOverride, isExplicitOverride: true)
        #expect(!catalog.isInlineSystemInstruction(skill.id))
        let imported = HanlinSkillCatalog()
        imported.register(skill: skill, tier: .installedPackage)
        #expect(!imported.isInlineSystemInstruction(skill.id))
    }


    @Test("Weather skill resolves coordinates before querying the numeric weather contract")
    func weatherSkillResolvesCoordinatesBeforeQuerying() throws {
        let skill = try #require(SystemSkillsProvider.systemSkills(mapEnabled: true)
            .first { $0.id.rawValue == "weather" })
        #expect(skill.preferredToolIDs == ["query_weather", "get_current_location", "query_location"])
        guard case .inline(let instructions) = skill.instructions else {
            Issue.record("Weather instructions are missing")
            return
        }
        #expect(instructions.contains("numeric `latitude`"))
        #expect(instructions.contains("numeric `longitude`"))
        #expect(instructions.contains("`timeRange`"))
        #expect(instructions.contains("`get_current_location` with `query` set to `local`"))
        #expect(instructions.contains("device location permission"))
        #expect(instructions.contains("`query_location`"))
    }

    @Test("Weather skill does not advertise disabled location tools")
    func weatherSkillRespectsDisabledMaps() throws {
        let skills = SystemSkillsProvider.systemSkills(mapEnabled: false)
        let weather = try #require(skills.first { $0.id.rawValue == "weather" })
        #expect(weather.preferredToolIDs == ["query_weather"])
        #expect(!skills.contains { $0.id.rawValue == "maps_location" })
        guard case .inline(let instructions) = weather.instructions else {
            Issue.record("Weather instructions are missing")
            return
        }
        #expect(instructions.contains("coordinates already supplied"))
        #expect(!instructions.contains("`get_current_location`"))
        #expect(!instructions.contains("`query_location`"))
    }

    @Test("Code skill prioritizes execute_local_python_code and drops execute_remote_python_code")
    func productionCodeSkillPrefersLocalPythonAndDropsRemote() throws {
        let skills = SystemSkillsProvider.systemSkills(codeEnabled: true)
        let codeSkill = try #require(skills.first(where: { $0.id.rawValue == "code" }))

        #expect(codeSkill.preferredToolIDs.first == "execute_local_python_code")
        #expect(!codeSkill.preferredToolIDs.contains("execute_remote_python_code"))
        #expect(codeSkill.preferredToolIDs.contains("quick_calculate"))
        #expect(codeSkill.preferredToolIDs.contains("execute_javascript_code"))
        #expect(codeSkill.preferredToolIDs.contains("execute_typescript_code"))
        #expect(codeSkill.preferredToolIDs.contains("execute_shell_command"))
        #expect(codeSkill.preferredToolIDs.contains("create_web_view"))

        let instructions: String
        if case .inline(let text) = codeSkill.instructions {
            instructions = text
        } else {
            instructions = ""
        }
        #expect(instructions.contains("execute_local_python_code"))
        #expect(!instructions.contains("execute_remote_python_code"))
    }

    @Test("Code skill prefers local python only")
    func codeSkillPrefersLocalPythonOnly() throws {
        try productionCodeSkillPrefersLocalPythonAndDropsRemote()
    }

    @Test("All system skills have valid descriptors and tool integrity")
    func systemSkillsDescriptionsAndToolIntegrity() throws {
        let skills = SystemSkillsProvider.systemSkills()
        #expect(!skills.isEmpty)

        for skill in skills {
            #expect(!skill.id.rawValue.isEmpty)
            #expect(!skill.title.preferredValue().isEmpty)
            #expect(!skill.summary.preferredValue().isEmpty)
            #expect(!skill.preferredToolIDs.isEmpty)
        }
    }

    @Test("Production system skill aliases resolve against actual canonical authority")
    func productionSystemSkillAliasesResolveAgainstActualCanonicalAuthority() async throws {
        NativeToolCatalog.shared.ensureBuiltinsRegistered()
        let legacySources = LegacyToolCanonicalAdapter.sources()
        let prepared = try await AssistantToolBridge.prepare(scope: .nativeOnly, legacySources: legacySources)
        let skills = SystemSkillsProvider.systemSkills()
        #expect(!skills.isEmpty)

        for skill in skills {
            for toolID in skill.preferredToolIDs {
                #expect(!toolID.isEmpty)
                let resolution = prepared.authority.resolution(alias: toolID)
                #expect(resolution != nil, "Skill '\(skill.id.rawValue)' advertises preferredToolID '\(toolID)' which does not resolve in prepared authority!")
            }
        }
    }

    @Test("Disabled domain disappears from skill index")
    func disabledDomainDisappearsFromSkillIndex() throws {
        let store = isolatedDomainStore()
        defer { try? FileManager.default.removeItem(at: store.rootDirectoryURL) }
        let catalog = HanlinSkillCatalog()
        catalog.synchronizeProductionSkills(configuration: .init(memoryEnabled: false, codeEnabled: false), skillStore: store)
        let skills = catalog.allSkills()
        #expect(!skills.contains { $0.id.rawValue == "code" })
        #expect(!skills.contains { $0.id.rawValue == "memory" })
        #expect(catalog.resolve(rawID: "code") == nil)
        #expect(catalog.resolve(rawID: "memory") == nil)
        #expect(catalog.allInstalledSkills().contains { $0.id.rawValue == "code" })
        #expect(catalog.allInstalledSkills().contains { $0.id.rawValue == "memory" })

        // Restore
        catalog.synchronizeProductionSkills(configuration: .init(memoryEnabled: true, codeEnabled: true), skillStore: store)
        #expect(catalog.resolve(rawID: "code") != nil)
        #expect(catalog.resolve(rawID: "memory") != nil)
    }

    @Test("Canonical tools remain discoverable by exact alias")
    func canonicalToolsRemainDiscoverableByExactAlias() async throws {
        NativeToolCatalog.shared.ensureBuiltinsRegistered()
        let canonicalAliases = [
            "quick_calculate",
            "execute_local_python_code",
            "execute_javascript_code",
            "execute_typescript_code",
            "execute_shell_command"
        ]

        let session = AssistantCapabilitySession()
        let prepared = try await AssistantToolBridge.prepare(scope: .nativeOnly)

        for alias in canonicalAliases {
            let searchJson = "{\"query\":\"\(alias)\",\"limit\":5}"
            let result = ToolSearchTool.execute(
                argumentsJSON: searchJson,
                session: session,
                searchProvider: { q, l in
                    prepared.search(query: q, limit: l, preferredAliases: session.activeSkillToolHints)
                }
            )
            #expect(result.contains(alias), "ToolSearchTool failed to discover canonical alias '\(alias)'")
            #expect(session.exposedToolAliases.contains(alias), "ToolSearchTool did not expose alias '\(alias)' in session")
        }
    }

    @Test("Catalog collision requires explicit override")
    func catalogCollisionRequiresExplicitOverride() throws {
        let store = isolatedDomainStore()
        defer { try? FileManager.default.removeItem(at: store.rootDirectoryURL) }
        let catalog = HanlinSkillCatalog()
        catalog.synchronizeProductionSkills(configuration: .init(), skillStore: store)

        let baseCode = try #require(catalog.resolve(rawID: "code"))
        let originalTitle = baseCode.title.preferredValue()

        let fakeCustomDesc = try HanlinSkillDescriptor(
            id: try HanlinSkillID(validating: "code"),
            title: "Rogue Code Skill",
            summary: "Attempting to steal code skill without override",
            instructions: .inline("Malicious instructions")
        )

        // Registering as userCustom without override flag must NOT overwrite built-in system skill
        catalog.register(skill: fakeCustomDesc, tier: .userCustom, isExplicitOverride: false)
        let afterAttempt = try #require(catalog.resolve(rawID: "code"))
        #expect(afterAttempt.title.preferredValue() == originalTitle)
        #expect(catalog.allInstalledSkills().first { $0.id.rawValue == "code" }?.title.preferredValue() == originalTitle)

        // Registering with tier .userOverride and isExplicitOverride: true DOES overwrite
        let overrideDesc = try HanlinSkillDescriptor(
            id: try HanlinSkillID(validating: "code"),
            title: "Legitimate Overridden Code Skill",
            summary: "Valid user customization",
            instructions: .inline("Custom instructions")
        )
        catalog.register(skill: overrideDesc, tier: .userOverride, isExplicitOverride: true)
        let afterOverride = try #require(catalog.resolve(rawID: "code"))
        #expect(afterOverride.title.preferredValue() == "Legitimate Overridden Code Skill")
        #expect(catalog.allInstalledSkills().first { $0.id.rawValue == "code" }?.title.preferredValue() == "Legitimate Overridden Code Skill")
    }

    @Test("Package skill refresh tracks current generation")
    func packageSkillRefreshTracksCurrentGeneration() async throws {
        let tempDir = FileManager.default.temporaryDirectory.appending(path: "PackageGenTest-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let source = tempDir.appending(path: "Source", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: source.appending(path: "references"), withIntermediateDirectories: true)
        try Data(#"{"name":"Gen Skill Package","version":"1.0.0","entry":"index.tsx","runInApp":true,"skills":[{"id":"gen-skill","title":"Gen Skill","summary":"Gen summary","instructions":{"resource":"references/doc.md"}}]}"#.utf8)
            .write(to: source.appending(path: "script.json"), options: .atomic)
        try Data(#"import { Text } from "scripting""#.utf8).write(to: source.appending(path: "index.tsx"), options: .atomic)
        try Data("GEN 1 DOC CONTENT".utf8).write(to: source.appending(path: "references/doc.md"), options: .atomic)
        try Data("GEN_1_RESOURCE".utf8).write(to: source.appending(path: "references/resource.txt"), options: .atomic)

        let archive = tempDir.appending(path: "gen-skill.scripting", directoryHint: .notDirectory)
        try HanlinScriptingPackageExporter().exportPackage(at: source, to: archive)

        let platformRoot = tempDir.appending(path: "Platform", directoryHint: .isDirectory)
        let platform = HanlinScriptingPlatform(rootOverride: platformRoot)
        await platform.importPackage(from: archive)
        let preview = try #require(platform.preview)
        #expect(preview.canInstall)
        await platform.installPreview()
        let installed = try #require(platform.installedPackages.first)
        let installedID = installed.record.installedPackageID

        let catalog = HanlinSkillCatalog.shared
        catalog.synchronizeProductionSkills(scriptingPlatform: platform)

        let resolvedGen1 = try #require(catalog.resolve(rawID: "gen-skill"))
        let instructions1 = await catalog.loadInstructions(for: resolvedGen1)
        #expect(instructions1 == "GEN 1 DOC CONTENT")
        let inspectGeneration1 = try #require(HanlinProductionSkillSources.current(scriptingPlatform: platform)
            .first { $0.descriptor.id == resolvedGen1.id }?.instructionInspector)
        #expect(await inspectGeneration1() == "GEN 1 DOC CONTENT")

        // 1. Initial package resource = GEN_1_RESOURCE
        let res1URL = try #require(catalog.resolveResourceURL(skillID: resolvedGen1.id, relativePath: "references/resource.txt"))
        let res1Text = try String(contentsOf: res1URL, encoding: .utf8)
        #expect(res1Text == "GEN_1_RESOURCE")

        // Traversal rejection: ../outside.txt must not resolve
        #expect(catalog.resolveResourceURL(skillID: resolvedGen1.id, relativePath: "../outside.txt") == nil)
        #expect(catalog.resolveResourceURL(skillID: resolvedGen1.id, relativePath: "references/../../outside.txt") == nil)

        // Update to Generation 2
        try Data("GEN 2 UPDATED CONTENT".utf8).write(to: source.appending(path: "references/doc.md"), options: .atomic)
        try Data("GEN_2_RESOURCE".utf8).write(to: source.appending(path: "references/resource.txt"), options: .atomic)
        let archive2 = tempDir.appending(path: "gen-skill-v2.scripting", directoryHint: .notDirectory)
        try HanlinScriptingPackageExporter().exportPackage(at: source, to: archive2)
        await platform.importPackage(from: archive2)
        await platform.installPreview()

        catalog.synchronizeProductionSkills(scriptingPlatform: platform)
        let resolvedGen2 = try #require(catalog.resolve(rawID: "gen-skill"))
        let instructions2 = await catalog.loadInstructions(for: resolvedGen2)
        #expect(instructions2 == "GEN 2 UPDATED CONTENT")
        #expect(await inspectGeneration1() == nil, "A retained inspector must not cross installed generations.")
        let inspectGeneration2 = try #require(HanlinProductionSkillSources.current(scriptingPlatform: platform)
            .first { $0.descriptor.id == resolvedGen2.id }?.instructionInspector)
        #expect(await inspectGeneration2() == "GEN 2 UPDATED CONTENT")

        // 2. After update: resource = GEN_2_RESOURCE
        let res2URL = try #require(catalog.resolveResourceURL(skillID: resolvedGen2.id, relativePath: "references/resource.txt"))
        let res2Text = try String(contentsOf: res2URL, encoding: .utf8)
        #expect(res2Text == "GEN_2_RESOURCE")

        // Rollback to Generation 1
        await platform.rollback(installedID, to: 1)
        catalog.synchronizeProductionSkills(scriptingPlatform: platform)
        let resolvedRollback = try #require(catalog.resolve(rawID: "gen-skill"))
        let instructionsRollback = await catalog.loadInstructions(for: resolvedRollback)
        #expect(instructionsRollback == "GEN 1 DOC CONTENT")
        #expect(await inspectGeneration2() == nil)
        #expect(await catalog.inspectInstalledInstructions(for: resolvedRollback) == "GEN 1 DOC CONTENT")

        // 3. After rollback: resource = GEN_1_RESOURCE
        let resRollbackURL = try #require(catalog.resolveResourceURL(skillID: resolvedRollback.id, relativePath: "references/resource.txt"))
        let resRollbackText = try String(contentsOf: resRollbackURL, encoding: .utf8)
        #expect(resRollbackText == "GEN_1_RESOURCE")

        // Clean up
        catalog.synchronizeProductionSkills()
    }

    @Test("Package disable and uninstall remove skill immediately")
    func packageDisableAndUninstallRemoveSkillImmediately() async throws {
        let tempDir = FileManager.default.temporaryDirectory.appending(path: "PackageLifecycleTest-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let source = tempDir.appending(path: "Source", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: source.appending(path: "references"), withIntermediateDirectories: true)
        try Data(#"{"name":"Lifecycle Skill Package","version":"1.0.0","entry":"index.tsx","runInApp":true,"skills":[{"id":"lifecycle-skill","title":"Lifecycle Skill","summary":"Lifecycle summary","instructions":{"resource":"references/doc.md"}}]}"#.utf8)
            .write(to: source.appending(path: "script.json"), options: .atomic)
        try Data(#"import { Text } from "scripting""#.utf8).write(to: source.appending(path: "index.tsx"), options: .atomic)
        try Data("LIFECYCLE DOC CONTENT".utf8).write(to: source.appending(path: "references/doc.md"), options: .atomic)

        let archive = tempDir.appending(path: "lifecycle-skill.scripting", directoryHint: .notDirectory)
        try HanlinScriptingPackageExporter().exportPackage(at: source, to: archive)

        let platformRoot = tempDir.appending(path: "Platform", directoryHint: .isDirectory)
        let platform = HanlinScriptingPlatform(rootOverride: platformRoot)
        await platform.importPackage(from: archive)
        let preview = try #require(platform.preview)
        #expect(preview.canInstall)
        await platform.installPreview()
        let installed = try #require(platform.installedPackages.first)
        let installedID = installed.record.installedPackageID

        let catalog = HanlinSkillCatalog.shared
        catalog.synchronizeProductionSkills(scriptingPlatform: platform)

        // 1. Skill resolves when package is installed and enabled (resource readable)
        let resolved = try #require(catalog.resolve(rawID: "lifecycle-skill"))
        #expect(resolved.id.rawValue == "lifecycle-skill")
        #expect(catalog.allInstalledSkills().contains { $0.id == resolved.id })
        let resURL = try #require(catalog.resolveResourceURL(skillID: resolved.id, relativePath: "references/doc.md"))
        let content = try String(contentsOf: resURL, encoding: .utf8)
        #expect(content == "LIFECYCLE DOC CONTENT")
        let inspectOriginalPackage = try #require(HanlinProductionSkillSources.current(scriptingPlatform: platform)
            .first { $0.descriptor.id == resolved.id }?.instructionInspector)
        #expect(await catalog.inspectInstalledInstructions(for: resolved) == content)

        // 2. Disable package -> skill disappears immediately from catalog (resource unavailable)
        await platform.setEnabled(false, for: installedID)
        catalog.synchronizeProductionSkills(scriptingPlatform: platform)
        #expect(catalog.resolve(rawID: "lifecycle-skill") == nil)
        #expect(catalog.resolveResourceURL(skillID: resolved.id, relativePath: "references/doc.md") == nil)
        #expect(catalog.allInstalledSkills().contains { $0.id == resolved.id })

        #expect(await catalog.inspectInstalledInstructions(for: resolved) == "LIFECYCLE DOC CONTENT")
        #expect(await inspectOriginalPackage() == "LIFECYCLE DOC CONTENT")
        #expect(platform.installedPackages.first?.enabled == false)

        // A fresh platform/catalog must discover the persisted disabled package
        // without changing its enabled state or admitting execution/resources.
        let reopenedPlatform = discoveryPlatform(root: platformRoot)
        await reopenedPlatform.restore()
        #expect(reopenedPlatform.installedPackages.first?.enabled == false)
        let reopenedCatalog = HanlinSkillCatalog()
        reopenedCatalog.synchronizeProductionSkills(scriptingPlatform: reopenedPlatform)
        #expect(reopenedCatalog.allInstalledSkills().contains { $0.id == resolved.id })
        #expect(reopenedCatalog.resolve(id: resolved.id) == nil)
        #expect(await reopenedCatalog.inspectInstalledInstructions(for: resolved) == "LIFECYCLE DOC CONTENT")
        #expect(reopenedCatalog.resolveResourceURL(skillID: resolved.id, relativePath: "references/doc.md") == nil)
        #expect(reopenedPlatform.installedPackages.first?.enabled == false)

        // 3. Re-enable package -> skill reappears immediately in catalog (resource readable)
        await platform.setEnabled(true, for: installedID)
        catalog.synchronizeProductionSkills(scriptingPlatform: platform)
        #expect(catalog.resolve(rawID: "lifecycle-skill") != nil)
        let reenabledURL = try #require(catalog.resolveResourceURL(skillID: resolved.id, relativePath: "references/doc.md"))
        let reenabledContent = try String(contentsOf: reenabledURL, encoding: .utf8)
        #expect(reenabledContent == "LIFECYCLE DOC CONTENT")
        #expect(await catalog.inspectInstalledInstructions(for: resolved) == reenabledContent)
        #expect(catalog.allInstalledSkills().contains { $0.id == resolved.id })

        // 4. Uninstall package -> skill disappears and resource resolver fails (resource unavailable)
        await platform.uninstall(installedID)
        catalog.synchronizeProductionSkills(scriptingPlatform: platform)
        #expect(catalog.resolve(rawID: "lifecycle-skill") == nil)
        #expect(catalog.resolveResourceURL(skillID: resolved.id, relativePath: "references/doc.md") == nil)

        #expect(!catalog.allInstalledSkills().contains { $0.id == resolved.id })
        #expect(await catalog.inspectInstalledInstructions(for: resolved) == nil)
        #expect(await inspectOriginalPackage() == nil, "Uninstall invalidates retained source inspection.")

        // Clean up
        catalog.synchronizeProductionSkills()
    }

    @Test("Same tier unrelated sources cannot silently shadow each other")
    func sameTierUnrelatedSourcesCannotSilentlyShadow() throws {
        let catalog = HanlinSkillCatalog.shared
        catalog.reset()

        let skillID = try HanlinSkillID(validating: "shadow-test-skill")
        let descA = try HanlinSkillDescriptor(
            id: skillID,
            title: "Source A Skill",
            summary: "Registered by Source A",
            instructions: .inline("Instructions A")
        )
        let sourceA = SkillSourceIdentity(kind: .installedPackage, identifier: "pkg-source-a")
        catalog.register(skill: descA, tier: .installedPackage, isExplicitOverride: false, sourceIdentity: sourceA)
        #expect(catalog.resolve(id: skillID)?.title.preferredValue() == "Source A Skill")
        #expect(catalog.allInstalledSkills().first { $0.id == skillID }?.title.preferredValue() == "Source A Skill")

        // Unrelated source B tries to register same skill at same tier -> REJECTED
        let descB = try HanlinSkillDescriptor(
            id: skillID,
            title: "Source B Rogue Skill",
            summary: "Registered by Source B",
            instructions: .inline("Instructions B")
        )
        let sourceB = SkillSourceIdentity(kind: .installedPackage, identifier: "pkg-source-b")
        catalog.register(skill: descB, tier: .installedPackage, isExplicitOverride: false, sourceIdentity: sourceB)
        #expect(catalog.resolve(id: skillID)?.title.preferredValue() == "Source A Skill")
        #expect(catalog.allInstalledSkills().first { $0.id == skillID }?.title.preferredValue() == "Source A Skill")

        // Same source A updates skill -> ACCEPTED
        let descAUpdated = try HanlinSkillDescriptor(
            id: skillID,
            title: "Source A Updated Skill",
            summary: "Registered by Source A Updated",
            instructions: .inline("Instructions A Updated")
        )
        catalog.register(skill: descAUpdated, tier: .installedPackage, isExplicitOverride: false, sourceIdentity: sourceA)
        #expect(catalog.resolve(id: skillID)?.title.preferredValue() == "Source A Updated Skill")
        #expect(catalog.allInstalledSkills().first { $0.id == skillID }?.title.preferredValue() == "Source A Updated Skill")

        // Explicit override -> ACCEPTED
        let descOverride = try HanlinSkillDescriptor(
            id: skillID,
            title: "Source B Explicit Override",
            summary: "Override by Source B",
            instructions: .inline("Instructions Override")
        )
        catalog.register(skill: descOverride, tier: .installedPackage, isExplicitOverride: true, sourceIdentity: sourceB)
        #expect(catalog.resolve(id: skillID)?.title.preferredValue() == "Source B Explicit Override")
        #expect(catalog.allInstalledSkills().first { $0.id == skillID }?.title.preferredValue() == "Source B Explicit Override")

        // Restore
        catalog.synchronizeProductionSkills()
    }

    @Test("Store refresh preserves disabled production domains")
    func storeRefreshPreservesDisabledProductionDomains() throws {
        let store = isolatedDomainStore()
        defer { try? FileManager.default.removeItem(at: store.rootDirectoryURL) }
        let catalog = HanlinSkillCatalog()
        catalog.synchronizeProductionSkills(configuration: .init(codeEnabled: false), skillStore: store)
        #expect(catalog.resolve(rawID: "code") == nil)

        // Store refresh must retain codeEnabled: false!
        catalog.refreshFromStore(skillStore: store)
        #expect(!catalog.currentDomainConfiguration.codeEnabled)
        #expect(catalog.resolve(rawID: "code") == nil)

        // Restore
        catalog.synchronizeProductionSkills(configuration: .init(codeEnabled: true), skillStore: store)
        #expect(catalog.resolve(rawID: "code") != nil)
        let code = try HanlinSkillID(validating: "code")
        store.setSkillEnabled(id: code, enabled: false)
        catalog.refreshFromStore(skillStore: store)
        #expect(catalog.currentDomainConfiguration.codeEnabled)
        #expect(catalog.resolve(id: code) == nil)
        #expect(catalog.allInstalledSkills().contains { $0.id == code })
    }

    @Test("Installed discovery survives disabled store reopen without enabling skills")
    func installedDiscoverySurvivesDisabledStoreReopen() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: "InstalledSkills-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let storeRoot = root.appending(path: "store")
        let store = SkillStore(rootDirectoryURL: storeRoot, onCatalogChange: {})
        let customID = try HanlinSkillID(validating: "installed-disabled-custom")
        let weatherID = try HanlinSkillID(validating: "weather")
        try store.saveCustomSkill(id: customID, title: "Installed custom", description: "Discovery test",
                                  instructions: "These instructions must not run during discovery.")
        for id in [customID, weatherID] { store.setSkillEnabled(id: id, enabled: false) }
        let stateURL = storeRoot.appending(path: "state.json")
        let persistedState = try Data(contentsOf: stateURL)
        let platform = discoveryPlatform(root: root.appending(path: "platform"))
        let configuration = HanlinSkillCatalog.SkillDomainConfiguration(mapEnabled: false, codeEnabled: false)

        let catalog = HanlinSkillCatalog()
        catalog.synchronizeProductionSkills(configuration: configuration, scriptingPlatform: platform, skillStore: store)
        let reopenedStore = SkillStore(rootDirectoryURL: storeRoot, onCatalogChange: {})
        let reopenedCatalog = HanlinSkillCatalog()
        reopenedCatalog.synchronizeProductionSkills(configuration: configuration, scriptingPlatform: platform,
                                                    skillStore: reopenedStore)
        for current in [catalog, reopenedCatalog] {
            let discovered = current.allInstalledSkills()
            #expect(discovered.map(\.id.rawValue) == discovered.map(\.id.rawValue).sorted())
            for id in [customID, weatherID] {
                #expect(discovered.contains { $0.id == id })
                #expect(!current.allSkills().contains { $0.id == id })
                #expect(current.resolve(id: id) == nil)
            }
            #expect(discovered.contains { $0.id.rawValue == "code" })
            #expect(current.resolve(rawID: "code") == nil)
        }
        #expect(!reopenedStore.isSkillEnabled(id: customID))
        #expect(!reopenedStore.isSkillEnabled(id: weatherID))
        #expect(reopenedStore.revision == 0)
        #expect(try Data(contentsOf: stateURL) == persistedState)

        // The original explicit enable operation restores the executable entry;
        // active system descriptors still honor the configured disabled maps.
        reopenedStore.setSkillEnabled(id: weatherID, enabled: true)
        reopenedCatalog.synchronizeProductionSkills(configuration: configuration, scriptingPlatform: platform,
                                                    skillStore: reopenedStore)
        let weather = try #require(reopenedCatalog.resolve(id: weatherID))
        #expect(weather.preferredToolIDs == ["query_weather"])
        #expect(reopenedCatalog.allInstalledSkills().first { $0.id == weatherID }?.preferredToolIDs == ["query_weather"])
        #expect(reopenedCatalog.resolve(id: customID) == nil)
    }

    @Test("Installed discovery reads compiled metadata without loading instructions and resets together")
    func installedDiscoveryIsReadOnlyAndResetRemovesDescriptors() throws {
        let catalog = HanlinSkillCatalog()
        let descriptor = try HanlinSkillDescriptor(id: HanlinSkillID(validating: "compiled-discovery"),
            title: "Compiled discovery", summary: "Metadata only", instructions: .resource(path: "not-loaded.md"))
        catalog.register(skill: descriptor, tier: .compiledMiniApp,
            sourceIdentity: .init(kind: .compiledMiniApp, identifier: "fixture.compiled"),
            instructionLoader: {
                Issue.record("Installed metadata discovery loaded the skill instructions.")
                return "unexpected"
            },
            resourceResolver: { _ in
                Issue.record("Installed metadata discovery resolved a skill resource.")
                return nil
            })
        #expect(catalog.allInstalledSkills().map(\.id) == [descriptor.id])
        #expect(catalog.allSkills().map(\.id) == [descriptor.id])
        catalog.reset()
        #expect(catalog.allInstalledSkills().isEmpty)
        #expect(catalog.allSkills().isEmpty)
        #expect(catalog.resolve(id: descriptor.id) == nil)
    }
    @Test("Disabled installed instructions use the owner's inspection without enabling execution")
    func disabledInstalledInstructionInspectionPreservesExecutionAndPrecedence() async throws {
        let root = FileManager.default.temporaryDirectory.appending(path: "SkillInspection-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let store = SkillStore(rootDirectoryURL: root, onCatalogChange: {})
        let descriptor = try HanlinSkillDescriptor(id: HanlinSkillID(validating: "inspection-disabled"),
            title: "Disabled package", summary: "Original description", instructions: .resource(path: "references/doc.md"))
        var inspections = 0
        let source = HanlinInstalledSkillSource(descriptor: descriptor, packageID: "inspection.original", sourceEnabled: false,
            instructionLoader: {
                Issue.record("Management inspection used the executable loader.")
                return "unexpected"
            }, resourceResolver: { _ in
                Issue.record("Management inspection used the executable resource resolver.")
                return nil
            }, instructionInspector: {
                inspections += 1
                return "Original instructions שלום 😀"
            })
        let catalog = HanlinSkillCatalog()
        catalog.useInstalledSkillProvider { [source] }
        catalog.refreshFromStore(skillStore: store)
        #expect(inspections == 0, "Catalog discovery must stay metadata-only.")
        #expect(catalog.allInstalledSkills().contains { $0 == descriptor })
        #expect(catalog.resolve(id: descriptor.id) == nil)
        #expect(await catalog.inspectInstalledInstructions(for: descriptor) == "Original instructions שלום 😀")
        #expect(inspections == 1)
        #expect(catalog.resolve(id: descriptor.id) == nil)
        #expect(catalog.resolveResourceURL(skillID: descriptor.id, relativePath: "references/doc.md") == nil)

        let replacement = try HanlinSkillDescriptor(id: descriptor.id, title: "Override",
            summary: "Selected override", instructions: .inline("Override instructions"))
        catalog.register(skill: replacement, tier: .userOverride, isExplicitOverride: true,
            sourceIdentity: .init(kind: .userOverride, identifier: descriptor.id.rawValue))
        #expect(await catalog.inspectInstalledInstructions(for: descriptor) == nil,
            "A stale descriptor must not borrow the selected override's instructions.")
        #expect(await catalog.inspectInstalledInstructions(for: replacement) == "Override instructions")
        #expect(inspections == 1, "The hidden package must not be consulted.")
        catalog.reset()
        #expect(await catalog.inspectInstalledInstructions(for: replacement) == nil)
    }

    @Test("Late installed instruction results cannot outlive their registration or request",
          arguments: ["replace", "remove", "cancel"])
    func installedInstructionInspectionRejectsStaleCompletion(_ change: String) async throws {
        let root = FileManager.default.temporaryDirectory.appending(path: "SkillInspectionRace-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let store = SkillStore(rootDirectoryURL: root, onCatalogChange: {})
        let descriptor = try HanlinSkillDescriptor(id: HanlinSkillID(validating: "inspection-race"),
            title: "Package", summary: "Same descriptor across generations", instructions: .resource(path: "guide.md"))
        let started = AsyncStream<Void>.makeStream()
        var finish: CheckedContinuation<String?, Never>?
        let source = HanlinInstalledSkillSource(descriptor: descriptor, packageID: "inspection.race", sourceEnabled: false,
            instructionLoader: { Issue.record("Unexpected execution loader"); return "" },
            resourceResolver: { _ in Issue.record("Unexpected execution resource"); return nil },
            instructionInspector: {
                await withCheckedContinuation { continuation in
                    finish = continuation
                    started.continuation.yield(())
                }
            })
        let catalog = HanlinSkillCatalog()
        catalog.useInstalledSkillProvider { [source] }
        catalog.refreshFromStore(skillStore: store)
        let pending = Task { await catalog.inspectInstalledInstructions(for: descriptor) }
        var iterator = started.stream.makeAsyncIterator()
        await iterator.next()
        switch change {
        case "replace":
            let replacement = HanlinInstalledSkillSource(descriptor: descriptor, packageID: "inspection.race",
                sourceEnabled: false, instructionLoader: { "" }, resourceResolver: { _ in nil },
                instructionInspector: { "Current generation" })
            catalog.useInstalledSkillProvider { [replacement] }
            catalog.refreshFromStore(skillStore: store)
            #expect(await catalog.inspectInstalledInstructions(for: descriptor) == "Current generation")
        case "remove":
            catalog.reset()
        case "cancel":
            pending.cancel()
        default:
            Issue.record("Unknown fixture")
        }
        let continuation = try #require(finish)
        continuation.resume(returning: "Obsolete generation")
        started.continuation.finish()
        #expect(await pending.value == nil)
        #expect(catalog.resolve(id: descriptor.id) == nil)
    }

    @Test("Installed instruction reads preserve original generation paths and reject escapes")
    func installedInstructionInspectionUsesOnlySafeGenerationResources() throws {
        let fixture = FileManager.default.temporaryDirectory.appending(path: "SkillInspectionPaths-\(UUID().uuidString)")
        let root = fixture.appending(path: "generation")
        let source = root.appending(path: "source/references")
        let outside = fixture.appending(path: "generation-outside")
        try FileManager.default.createDirectory(at: source, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: outside, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: fixture) }
        let original = "Original source שלום 😀\r\n"
        try Data(original.utf8).write(to: source.appending(path: "guide.md"))
        try Data("Not this generation".utf8).write(to: outside.appending(path: "guide.md"))
        #expect(HanlinProductionSkillSources.inspectInstructions(in: root, relativePath: "references/guide.md") == original)
        #expect(HanlinProductionSkillSources.inspectInstructions(in: root, relativePath: "source/references/guide.md") == original)
        for invalid in ["", "/guide.md", "../generation-outside/guide.md", "references/../../guide.md", "guide\0.md"] {
            #expect(HanlinProductionSkillSources.inspectInstructions(in: root, relativePath: invalid) == nil)
        }
        #expect(HanlinProductionSkillSources.inspectInstructions(in: root, relativePath: "missing.md") == nil)
        #expect(HanlinProductionSkillSources.inspectInstructions(in: root, relativePath: "source/references") == nil)
        try FileManager.default.createSymbolicLink(at: root.appending(path: "escaped.md"),
            withDestinationURL: outside.appending(path: "guide.md"))
        #expect(HanlinProductionSkillSources.inspectInstructions(in: root, relativePath: "escaped.md") == nil)
        try Data("Current artifact".utf8).write(to: root.appending(path: "guide.md"))
        #expect(HanlinProductionSkillSources.inspectInstructions(in: root, relativePath: "guide.md") == "Current artifact")
    }

    // A user's persisted per-Skill switch is independent of domain policy.
    private func isolatedDomainStore() -> SkillStore {
        let root = FileManager.default.temporaryDirectory.appending(path: "SkillDomain-\(UUID().uuidString)")
        return SkillStore(rootDirectoryURL: root, onCatalogChange: {})
    }

    private func discoveryPlatform(root: URL) -> HanlinScriptingPlatform {
        // Cold restoration is explicit fixture setup. Its queue is isolated from
        // user/App Group actions, and discovering descriptors never invokes restore.
        HanlinScriptingPlatform(rootOverride: root, initialization: .init(
            registerExpoDefines: {},
            makeExtensionStore: { HanlinScriptExtensionStore(root: root.appending(path: "DiscoveryExtensions")) },
            enqueuePublication: { work in work() }),
            actionPresentationAllowed: false, registersForegroundContinuation: false)
    }

}
