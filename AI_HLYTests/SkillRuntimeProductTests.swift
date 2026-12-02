import Foundation
import HanlinPlatformContracts
import HanlinSkillFormat
import Testing
import ZIPFoundation
@testable import AI_Hanlin

@Suite("Imported Skills through the original product execution path", .serialized)
@MainActor
struct SkillRuntimeProductTests {
    @Test(arguments: ["scalar", "array", "bins-scalar", "unknown-requirement", "always-string", "valid"])
    func openClawInputBoundaryRejectsUnsupportedShapes(_ fixture: String) async throws {
        let metadata: String
        switch fixture {
        case "scalar": metadata = "metadata: opaque-legacy-value\n"
        case "array": metadata = "metadata:\n  openclaw: []\n"
        case "bins-scalar": metadata = "metadata:\n  openclaw:\n    requires:\n      bins: node\n"
        case "unknown-requirement": metadata = "metadata:\n  openclaw:\n    requires:\n      unobservedGPU: []\n"
        case "always-string": metadata = "metadata:\n  openclaw:\n    always: 'yes'\n"
        default: metadata = "metadata:\n  openclaw:\n    requires:\n      bins: [node]\n"
        }
        let document = try SkillDocumentParser.parse(Data(("---\nname: boundary-test\ndescription: Typed input boundary\n" + metadata + "---\nInstructions\n").utf8))
        let bytes = Data("console.log('boundary')".utf8)
        let syntax = SkillSyntaxReport(file: "run.js", sourceSHA256: SkillRuntimeRequirements.digest(bytes),
            completion: .complete, provenance: .init(scanner: "synthetic-boundary-fixture"),
            findings: [], visitedNodes: 1, inputBytes: bytes.count, limitations: [])
        let action = try SkillRuntimeRequirements.action(skillID: "boundary-test", document: document,
            path: "run.js", bytes: bytes, engine: .node, arguments: [], environmentID: "boundary-test",
            syntax: syntax, openClawReport: try await SkillRuntimeOpenClaw.inspect(document))
        #expect(action.requirementsComplete == (fixture == "valid" || fixture == "bins-scalar"),
            "Only the actual original policy can accept normalized CSV/list metadata; opaque, unknown and malformed shapes remain incomplete")
    }

    @Test(arguments: ["requirements.txt", "pyproject.toml"])
    func nativeManifestAnalysisProducesTheExpectedPassiveFacts(_ file: String) async throws {
        let source = file == "requirements.txt" ? "hanlin-never-installed>=1\n"
            : "[project]\ndynamic = ['dependencies']\n"
        let bytes = Data(source.utf8)
        let report = try await SkillRuntimeAnalysis.scan(path: file, bytes: bytes)
        #expect(report.sourceSHA256 == SkillRuntimeRequirements.digest(bytes))
        #expect(report.provenance.scanner == "python.tomllib+packaging/26.3")
        #expect(report.visitedNodes > 0 && report.inputBytes == bytes.count)
        if file == "requirements.txt" {
            #expect(report.completion == .complete)
            #expect(report.findings.contains { $0.kind == .dependencyDeclaration
                && $0.value == "hanlin-never-installed>=1" && $0.reason == "declaredPEP508NotInstalled" })
        } else {
            #expect(report.completion == .partial)
            #expect(report.findings.contains { $0.kind == .unknown
                && $0.reason == "dynamicProjectMetadataNotExecuted" })
        }
        print("SKILL_NATIVE_PASSIVE_MANIFEST \(file) \(report.completion.rawValue) \(report.provenance.scanner)")
    }

    @Test func originalOpenClawSixCasesExecuteInTheActualEmbeddedAppEngine() async throws {
        let root = FileManager.default.temporaryDirectory.appending(path: "openclaw-native-" + UUID().uuidString)
        let generated = root.appending(path: "generated")
        try FileManager.default.createDirectory(at: generated, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        for (resource, ext, target) in [
            ("hanlin_openclaw_native_probe", "mjs", root.appending(path: "native-probe.mjs")),
            ("hanlin_openclaw_native_contract", "mjs", generated.appending(path: "native-contract.mjs")),
            ("hanlin_openclaw_requirements", "js", generated.appending(path: "requirements.js")),
            ("hanlin_openclaw_upstream_requirements_tests", "js", generated.appending(path: "upstream-requirements-tests.js")),
            ("hanlin_openclaw_provenance", "json", generated.appending(path: "provenance.json"))] {
            let source = try #require(Bundle.main.url(forResource: resource, withExtension: ext))
            try Data(contentsOf: source).write(to: target)
        }
        let challenge = UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased()
        let output = root.appending(path: "native-report.json")
        let result = try await AppRuntimeCore.shared.node.executeCLI(entryPoint: root.appending(path: "native-probe.mjs"),
            arguments: [challenge], workspace: root, environment: ["HANLIN_OPENCLAW_PROBE_RESULT": output.path])
        #expect(result.exitCode == 0, "\(result.stderr)")
        let report = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: output)) as? [String: Any])
        #expect(report["challenge"] as? String == challenge)
        #expect(report["node"] as? String == "24.5.0")
        #expect(report["ok"] as? Bool == true)
        let cases = try #require(report["cases"] as? [[String: Any]])
        #expect(cases.count == 6 && cases.allSatisfy { $0["status"] as? String == "EXECUTED_PASS" })
        print("OPENCLAW_EMBEDDED_ORIGINAL_SIX " + String(decoding: try JSONSerialization.data(withJSONObject: report), as: UTF8.self))
    }


    /// A selected fresh-process run additionally verifies the printed cold receipt.
    /// Exclude other engine-using suites; .serialized does not isolate peer suites.
    /// A warm full-suite invocation never claims to prove cold startup.
    @Test func ordinaryInstructionsLoadReadAndContinueWithoutRuntimeWork() async throws {
        let before = await AppRuntimeCore.shared.snapshots()
        let work = InstructionRuntimeWorkWitness()
        try await RuntimeJobProgress.$reporter.withValue({ job in
            work.executionIDs.insert(job.executionID)
        }) {
            try await importedSkillPlanExecuteAndReopen("instructions")
        }
        let after = await AppRuntimeCore.shared.snapshots()
        #expect(work.executionIDs.isEmpty, "Instruction loading must not submit runtime work")
        #expect(before.count == RuntimeKind.allCases.count && after.count == before.count)
        for snapshot in after {
            let original = try #require(before.first { $0.kind == snapshot.kind })
            #expect(snapshot.state == original.state,
                "Instruction loading changed \(snapshot.kind.rawValue) from \(original.state) to \(snapshot.state)")
            #expect(snapshot.activeExecutionCount == original.activeExecutionCount)
        }
        func states(_ snapshots: [RuntimeSnapshot]) -> [[String: Any]] {
            snapshots.map { ["kind": $0.kind.rawValue, "state": $0.state.rawValue,
                             "active_executions": $0.activeExecutionCount] }
        }
        let cold = before.allSatisfy { $0.state == .stopped && $0.activeExecutionCount == 0 }
            && after.allSatisfy { $0.state == .stopped && $0.activeExecutionCount == 0 }
            && work.executionIDs.isEmpty
        let receipt: [String: Any] = ["schema": 1, "cold_start_observed": cold,
            "before": states(before), "after": states(after), "observed_job_count": work.executionIDs.count,
            "route": "real ZIP import / model catalog / load / read / SDK / disable / re-enable"]
        print("SKILL_INSTRUCTIONS_RUNTIME_WITNESS " +
            String(decoding: try JSONSerialization.data(withJSONObject: receipt, options: [.sortedKeys]), as: UTF8.self))
    }

    @Test func ordinaryInstructionsSurviveUnrelatedPolicyInspectionFailure() async throws {
        let root = FileManager.default.temporaryDirectory.appending(path: "instruction-policy-failure-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = SkillStore(rootDirectoryURL: root.appending(path: "store"), onCatalogChange: {})
        let catalog = HanlinSkillCatalog()
        let id = try HanlinSkillID(validating: "ordinary-" + UUID().uuidString.lowercased())
        let instructions = "ORDINARY_INSTRUCTIONS_" + UUID().uuidString
        let resource = "ORDINARY_RESOURCE_" + UUID().uuidString
        let guide = root.appending(path: "guide.md")
        try Data(resource.utf8).write(to: guide)
        let ordinary = try SkillDocumentParser.parse(Data(
            "---\nname: \(id.rawValue)\ndescription: Ordinary instruction isolation\n---\n\(instructions)\n".utf8))
        #expect(ordinary.findings.isEmpty)
        let descriptor = try HanlinSkillDescriptor(id: id, title: "Ordinary instructions",
            summary: "Available independently of other policies", instructions: .inline(instructions))
        catalog.register(descriptor: descriptor, markdownDocument: ordinary,
            resourceResolver: { $0 == "guide.md" ? guide : nil })

        // Each valid Yams document fits its original 1 MiB limit; the genuine
        // combined policy DTO exceeds the existing 2 MiB execution boundary.
        var dependentIDs: Set<HanlinSkillID> = []
        for index in 0..<3 {
            let dependent = try HanlinSkillID(validating: "oversized-policy-\(index)")
            let markdown = "---\nname: \(dependent.rawValue)\ndescription: Bounded policy failure\nmetadata:\n  openclaw:\n    requires:\n      bins: [node]\n    padding: "
                + String(repeating: "x", count: 720 * 1024) + "\n---\nPolicy-dependent instructions\n"
            let document = try SkillDocumentParser.parse(Data(markdown.utf8))
            #expect(document.findings.isEmpty && SkillRuntimeOpenClaw.requiresPolicy(document))
            catalog.register(descriptor: try HanlinSkillDescriptor(id: dependent, title: "Dependent \(index)",
                summary: "Must stay unavailable after inspection fails",
                instructions: .inline("Policy-dependent instructions")), markdownDocument: document)
            dependentIDs.insert(dependent)
        }
        let visible = await catalog.modelVisibleSkills(store: store)
        #expect(visible.map(\.id) == [id])
        #expect(catalog.invocationPolicyError?.contains("byte budget") == true)
        #expect(Set(visible.map(\.id)).isDisjoint(with: dependentIDs))
        try await exerciseInstructionOnlySkill(id: id, catalog: catalog, store: store,
            instructions: instructions, relativePath: "guide.md", expectedResource: resource)
        print("SKILL_INSTRUCTIONS_POLICY_FAILURE_ISOLATED real_policy_byte_budget / load / read / SDK / enablement")
    }

    private func exerciseInstructionOnlySkill(id: HanlinSkillID, catalog: HanlinSkillCatalog,
        store: SkillStore, instructions: String, relativePath: String, expectedResource: String) async throws {
        let visible = await catalog.modelVisibleSkills(store: store)
        #expect(visible.contains { $0.id == id })
        #expect(try await catalog.permitsInvocation(id, source: .user, store: store))
        let session = AssistantCapabilitySession(isTemporaryChat: true)
        let args = String(decoding: try JSONSerialization.data(withJSONObject: ["skill_id": id.rawValue]), as: UTF8.self)
        let loaded = await LoadSkillTool.execute(argumentsJSON: args, session: session, catalog: catalog, store: store)
        #expect(!loaded.hasPrefix("Error:") && loaded.contains(instructions) && session.isSkillLoaded(id))
        let readArgs = String(decoding: try JSONSerialization.data(withJSONObject:
            ["skill_id": id.rawValue, "relative_path": relativePath]), as: UTF8.self)
        let read = await ReadSkillResourceTool.execute(argumentsJSON: readArgs, session: session, catalog: catalog, store: store)
        #expect(!read.hasPrefix("Error:") && read.contains(expectedResource))
        let authority = try HanlinCanonicalToolAuthority.build(nativeSources: [], mcpTools: [])
        let executors = AssistantToolBridge.Executors(
            executeNative: { _, _, _, _ in NativeToolResult(modelText: "No execution in an instruction-only Skill", outcome: .failed) },
            executeScripting: { _, _ in NativeToolResult(modelText: "No execution in an instruction-only Skill", outcome: .failed) })
        let adapter = HanlinAISDKToolAdapter(session: session,
            preparedTools: .init(authority: authority, executors: executors), catalog: catalog, skillStore: store)
        let prepared = await adapter.prepareStep(stepNumber: 0)
        #expect(prepared.loadedSkillIDs == [id.rawValue])
        #expect(prepared.loadedSkillInstructions.contains { $0.contains(instructions) })

        store.setSkillEnabled(id: id, enabled: false)
        #expect(try await !catalog.permitsInvocation(id, source: .user, store: store))
        #expect(try await !catalog.permitsInvocation(id, source: .model, store: store))
        let deniedRead = await ReadSkillResourceTool.execute(argumentsJSON: readArgs, session: session, catalog: catalog, store: store)
        #expect(deniedRead.hasPrefix("Error:") && !deniedRead.contains(expectedResource))
        let deniedLoad = await LoadSkillTool.execute(argumentsJSON: args, session: session, catalog: catalog, store: store)
        #expect(deniedLoad.hasPrefix("Error:"))
        let disabled = await adapter.prepareStep(stepNumber: 1)
        #expect(disabled.loadedSkillIDs.isEmpty && disabled.loadedSkillInstructions.isEmpty)
        store.setSkillEnabled(id: id, enabled: true)
        #expect(try await catalog.permitsInvocation(id, source: .model, store: store))
        #expect(!session.isSkillLoaded(id), "Re-enabling must require a new explicit load")
    }

    @Test(arguments: ["import", "export", "named", "query", "missing", "declared", "runtime"])
    func typeOnlySyntaxUsesTheOriginalCompilerAndRuntimeRequirements(_ syntax: String) async throws {
        try await importedSkillPlanExecuteAndReopen(
            syntax == "runtime" ? "typescript-runtime-missing" : "typescript-type-" + syntax)
    }

    @Test func declaredNpmPackageFactsUseTheOriginalServiceWithoutInstalling() async throws {
        try await importedSkillPlanExecuteAndReopen("npm-observation")
    }

    /// The package manager is real; its entire installation root and registry
    /// belong to this fixture. This is not a replay of Swift's installer/probe.
    @Test(.timeLimit(.minutes(3)))
    func originalNpmPackageObservationsRetainPublishedAndMissingWitnesses() async throws {
        typealias C = SkillRuntimeContract
        let core = AppRuntimeCore.shared
        _ = try await core.ensureStarted(.node)
        let registryBefore = try npmRegistryIdentities()
        let root = FileManager.default.temporaryDirectory.appending(path: "npm-observation-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let runtimeRoot = root.appending(path: "runtime")
        let archive = try #require(HanlinApplicationResources.bundle.url(forResource: "RuntimeHostResources", withExtension: "zip"))
        let host = RuntimeFileLayout.default.nodeRuntime.appending(
            path: "host-" + SkillRuntimeRequirements.digest(try Data(contentsOf: archive)))
        #expect(FileManager.default.fileExists(atPath: host.appending(path: "global-package-manager.mjs").path))
        let name = "hanlin-npm-observation-" + UUID().uuidString.lowercased()
        func literal(_ value: String) throws -> String {
            String(decoding: try JSONEncoder().encode(value), as: UTF8.self)
        }
        let rootLiteral = try literal(root.path), hostLiteral = try literal(host.path), nameLiteral = try literal(name)
        let setup = """
        import {promises as fs} from 'node:fs';
        import path from 'node:path';
        import http from 'node:http';
        import {createHash} from 'node:crypto';
        import {createRequire} from 'node:module';
        import {pathToFileURL} from 'node:url';
        const owned= \(rootLiteral),host= \(hostLiteral),name= \(nameLiteral);
        const manager=await import(pathToFileURL(path.join(host,'global-package-manager.mjs')).href);
        const {c:createTar}=createRequire(path.join(host,'package.json'))('tar');
        const root=path.join(owned,'runtime'),directory=path.join(owned,'source','package');
        const manifest={name,version:'1.0.0',main:'index.cjs'};
        await fs.mkdir(directory,{recursive:true});
        await fs.writeFile(path.join(directory,'package.json'),JSON.stringify(manifest));
        await fs.writeFile(path.join(directory,'index.cjs'),
          'require("node:fs").writeFileSync('+JSON.stringify(path.join(owned,'executed.txt'))+',"unexpected");module.exports=17;');
        const archive=path.join(owned,'fixture.tgz');
        await createTar({gzip:true,cwd:path.dirname(directory),file:archive},['package']);
        const bytes=await fs.readFile(archive);
        let registry,requests=0;
        const server=http.createServer((request,response)=>{
          requests++;
          if(request.url==='/fixture.tgz'){response.end(bytes);return;}
          if(decodeURIComponent(request.url.slice(1))!==name){response.statusCode=404;response.end();return;}
          response.setHeader('content-type','application/json');
          response.end(JSON.stringify({name,'dist-tags':{latest:'1.0.0'},versions:{'1.0.0':{...manifest,
            dist:{tarball:registry+'/fixture.tgz',integrity:'sha512-'+createHash('sha512').update(bytes).digest('base64')}}}}));
        });
        await new Promise(resolve=>server.listen(0,'127.0.0.1',resolve));
        registry='http://127.0.0.1:'+server.address().port;
        let result;
        try {
          const requirements=[{name}];
          async function inspect(){
            const previous=requests;
            const observed=await manager.inspectGlobalPackageRequirements({root,requirements});
            if(previous!==requests)throw Error('Inspection contacted the registry');
            return observed;
          }
          const before=await inspect();
          const transaction=await manager.stageGlobalPackage({root,name,version:'1.0.0',registry});
          const staged=await inspect();
          await manager.commitGlobalPackage({root,transactionID:transaction.transactionID});
          const installed=await inspect();
          result={before,staged,installed};
        } finally { await new Promise(resolve=>{server.closeAllConnections();server.close(resolve);}); }
        export default result;
        """
        let execution = try await core.node.executeJavaScript(.init(source: setup, workspace: root), moduleKind: "esm")
        #expect(execution.exitCode == 0, "\(execution.stderr)")
        struct Observations: Decodable {
            let before: NodePackageRequirementObservation
            let staged: NodePackageRequirementObservation
            let installed: NodePackageRequirementObservation
        }
        let reports = try JSONDecoder().decode(Observations.self,
            from: JSONEncoder().encode(try #require(execution.value)))
        #expect(reports.before.facts.first?.status == .missing)
        #expect(reports.staged.facts.first?.status == .missing)
        #expect(!FileManager.default.fileExists(atPath: root.appending(path: "executed.txt").path))
        let source = Data("import '\(name)'; console.log('not executed');".utf8)
        let document = try SkillDocumentParser.parse(Data(
            "---\nname: npm-observation\ndescription: Native package observation\nrequires:\n  npm: [\(name)]\n---\nObserve only\n".utf8))
        let syntax = try await SkillRuntimeAnalysis.scan(path: "scripts/run.mjs", bytes: source)
        let environment = "npm-observation/" + name
        let action = try SkillRuntimeRequirements.action(skillID: name, document: document,
            path: "scripts/run.mjs", bytes: source, engine: .node, arguments: [], environmentID: environment, syntax: syntax)
        let originalFacts = await SkillRuntimeFactsProvider(engineID: .node).snapshot(environmentID: environment)
        let binding = try #require(originalFacts.binding)
        let installedFacts = reports.installed.currentFacts(binding: binding, expectedRoot: runtimeRoot,
            requirements: action.requirements)
        #expect(installedFacts.count == 1 && installedFacts[0].status == .available)
        #expect(installedFacts[0].resolvedVersion == "1.0.0")
        #expect(reports.before.currentFacts(binding: binding, expectedRoot: runtimeRoot, requirements: action.requirements).isEmpty,
            "The newly published generation invalidates the old absence witness")
        let installedPlan = SkillRuntimePlanner.evaluate(action: action,
            engineFacts: .init(engineID: .node, binding: binding, facts: originalFacts.facts + installedFacts),
            freshness: .init(notBefore: .now.addingTimeInterval(-60), now: .now))
        #expect(installedPlan.readiness == .partial && !installedPlan.isExecutable && installedPlan.lastTest == nil,
            "Installed npm metadata cannot prove the independent AST module import")

        let package = URL(fileURLWithPath: try #require(installedFacts[0].resolvedPath))
        let metadata = package.appending(path: "package.json")
        let originalMetadata = try Data(contentsOf: metadata)
        try Data("{broken".utf8).write(to: metadata)
        #expect(reports.installed.currentFacts(binding: binding, expectedRoot: runtimeRoot,
            requirements: action.requirements).isEmpty, "Mutated metadata invalidates a retained observation")
        let runtimeLiteral = try literal(runtimeRoot.path)
        func inspect(_ prefix: String = "") async throws -> NodePackageRequirementObservation {
            let script = """
            import path from 'node:path';import {pathToFileURL} from 'node:url';
            const manager=await import(pathToFileURL(path.join(\(hostLiteral),'global-package-manager.mjs')).href);
            const root= \(runtimeLiteral),name= \(nameLiteral);
            \(prefix)
            export default await manager.inspectGlobalPackageRequirements({root,requirements:[{name}]});
            """
            let result = try await core.node.executeJavaScript(.init(source: script, workspace: root), moduleKind: "esm")
            #expect(result.exitCode == 0, "\(result.stderr)")
            return try JSONDecoder().decode(NodePackageRequirementObservation.self,
                from: JSONEncoder().encode(try #require(result.value)))
        }
        let unknown = try await inspect()
        let unknownFacts = unknown.currentFacts(binding: binding, expectedRoot: runtimeRoot, requirements: action.requirements)
        #expect(unknownFacts.count == 1 && unknownFacts[0].status == .unknown
            && unknownFacts[0].installationTarget == nil)
        try originalMetadata.write(to: metadata)
        let removed = try await inspect("""
            const transaction=await manager.stageUninstallGlobalPackage({root,name});
            await manager.commitGlobalPackage({root,transactionID:transaction.transactionID});
            """)
        #expect(reports.installed.currentFacts(binding: binding, expectedRoot: runtimeRoot, requirements: action.requirements).isEmpty)
        let removedFacts = removed.currentFacts(binding: binding, expectedRoot: runtimeRoot, requirements: action.requirements)
        let removedPlan = SkillRuntimePlanner.evaluate(action: action,
            engineFacts: .init(engineID: .node, binding: binding, facts: originalFacts.facts + removedFacts),
            freshness: .init(notBefore: .now.addingTimeInterval(-180), now: .now))
        #expect(removedPlan.readiness == .needsInstall && removedPlan.remediation.count == 1)
        #expect(removedPlan.remediation.first?.manager == .nodePackages && removedPlan.remediation.first?.target == name)
        #expect(removedPlan.remediation.first?.versionConstraint == nil)
        #expect(!FileManager.default.fileExists(atPath: root.appending(path: "executed.txt").path))
        #expect(try npmRegistryIdentities() == registryBefore, "The user's global package state must remain unchanged")
        print("NPM_PACKAGE_OBSERVATION originalEmbeddedNode=true isolatedRoot=true localRegistry=true packageExecuted=false defaultRegistryUnchanged=true")
    }

    private func npmRegistryIdentities() throws -> [String: String] {
        let layout = RuntimeFileLayout.default
        return try Dictionary(uniqueKeysWithValues: [
            layout.nodeGlobalPackagePointer, layout.nodeGlobalPackages.appending(path: "package.json"),
            layout.nodeGlobalPackages.appending(path: "package-lock.json")
        ].map { url in
            do { return (url.path, SkillRuntimeRequirements.digest(try Data(contentsOf: url))) }
            catch {
                let error = error as NSError
                guard error.domain == NSCocoaErrorDomain,
                      [NSFileNoSuchFileError, NSFileReadNoSuchFileError].contains(error.code) else { throw error }
                return (url.path, "absent")
            }
        })
    }

    nonisolated static let fixtures = ["instructions", "node", "python", "typescript", "jsc", "argv", "unicode",
        "missing-module", "unknown-engine", "disabled", "denied", "wrong-engine", "failure",
        "cancel", "restart", "reinstall", "openclaw", "shell", "requirements", "toml", "package-manifest", "hidden-resource"]

    @Test(arguments: fixtures)
    func importedSkillPlanExecuteAndReopen(_ fixture: String) async throws {
        let root = FileManager.default.temporaryDirectory.appending(path: "skill-product-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = SkillStore(rootDirectoryURL: root.appending(path: "store"), onCatalogChange: {})
        let name = "phase2-" + UUID().uuidString.lowercased()
        let nonce = UUID().uuidString.lowercased()
        let typeScriptRequirementFixture = fixture.hasPrefix("typescript-")
        let isTypeScript = fixture == "typescript" || typeScriptRequirementFixture
        let typeModule = ["typescript-type-missing", "typescript-type-declared"].contains(fixture)
            ? "hanlin_type_missing_" + nonce : "node:test"
        let ext = ["python", "unicode", "requirements", "toml"].contains(fixture) ? "py" : isTypeScript ? "ts" : fixture == "shell" ? "sh" : "js"
        let path = "scripts/run." + ext
        let source: String
        switch fixture {
        case "python", "unicode", "requirements", "toml": source = "print('\(nonce) שלום مرحبا')\n"
        // Use the original linked native command catalog, which does not claim
        // Yarn/Bash builtins such as echo as native command capabilities.
        // Positional expansions intentionally remain UNKNOWN in passive Bash
        // analysis. This case proves the real native command/quoting route;
        // the separate argv case verifies argument preservation through Node.
        case "shell": source = "awk 'BEGIN { print \"\(nonce)\"; exit }'\n"
        case "typescript": source = "const value: string = '\(nonce)'; console.log(value); export default value;"
        case "typescript-type-import", "typescript-type-missing", "typescript-type-declared":
            source = "import type { TestContext } from '\(typeModule)';\nconst value: string = '\(nonce)'; console.log(value); export default value;"
        case "typescript-type-export":
            source = "export type { TestContext } from '\(typeModule)';\nconst value: string = '\(nonce)'; console.log(value); export default value;"
        case "typescript-type-named":
            source = "import { type TestContext } from '\(typeModule)';\nconst value: string = '\(nonce)'; console.log(value); export default value;"
        case "typescript-type-query":
            source = "type Context = import('\(typeModule)').TestContext;\nconst value: string = '\(nonce)'; console.log(value); export default value;"
        case "typescript-runtime-missing":
            source = "import 'hanlin_runtime_missing_\(nonce)';\nconsole.log('\(nonce)');"
        case "npm-observation": source = "import 'hanlin-npm-\(nonce)'; console.log('\(nonce)');"
        case "argv": source = "if(JSON.stringify(process.argv.slice(2))!==JSON.stringify(['\(nonce)','עברית']))throw Error('argv changed'); console.log('\(nonce)');"
        case "failure": source = "throw new Error('EXPECTED_FAILURE_\(nonce)');"
        case "cancel": source = "console.log('STARTED_\(nonce)'); await new Promise(resolve=>setTimeout(resolve,30000)); console.log('UNEXPECTED_LATE_\(nonce)');"
        default: source = "console.log('\(nonce)');"
        }
        var metadata = ""
        if fixture == "npm-observation" { metadata = "requires:\n  npm: [hanlin-npm-\(nonce)]\n" }
        if fixture == "missing-module" { metadata = "requires:\n  modules: [hanlin_missing_package_\(nonce)]\n" }
        if fixture == "typescript-type-declared" { metadata = "requires:\n  modules: [\(typeModule)]\n" }
        if fixture == "openclaw" { metadata = "metadata:\n  openclaw:\n    requires:\n      bins: [node]\n" }
        let markdown = "---\nname: \(name)\ndescription: Product acceptance \(fixture)\n\(metadata)---\n\nUse the imported resource.\n"
        let archiveURL = root.appending(path: "skill.zip")
        let archive = try Archive(url: archiveURL, accessMode: .create)
        var files = [("SKILL.md", Data(markdown.utf8))]
        if fixture != "instructions" { files.append((path, Data(source.utf8))) }
        if fixture == "requirements" { files.append(("requirements.txt", Data("hanlin-never-installed>=1\n".utf8))) }
        if fixture == "toml" { files.append(("pyproject.toml", Data("[project]\ndynamic = ['dependencies']\n".utf8))) }
        if fixture == "package-manifest" { files.append(("package.json", Data(#"{"dependencies":{"hanlin-never-installed":"^1"}}"#.utf8))) }
        if fixture == "hidden-resource" { files.append((".helper.txt", Data("first source".utf8))) }
        for (file, bytes) in files {
            try archive.addEntry(with: file, type: .file, uncompressedSize: Int64(bytes.count)) { position, size in
                let offset = Int(position)
                return bytes.subdata(in: offset..<(offset + size))
            }
        }
        let importer = SkillImporter()
        let staged = try importer.stageAndInspect(fileURL: archiveURL)
        defer { staged.cleanup() }
        let record = try store.install(stagedPackage: staged)
        let id = record.id
        let catalog = HanlinSkillCatalog()
        catalog.register(descriptor: record.descriptor, markdownDocument: record.markdownDocument,
            sourceDirectoryURL: record.directoryURL,
            resourceResolver: { store.safeResourceURL(for: id, relativePath: $0) })
        let service = SkillRuntimeService()
        if fixture == "instructions" {
            let plan = try await service.plan(skillID: id, catalog: catalog, store: store)
            #expect(plan.action.kind == .instructions && !plan.isExecutable && plan.lastTest == nil)
            try await exerciseInstructionOnlySkill(id: id, catalog: catalog, store: store,
                instructions: "Use the imported resource.", relativePath: "SKILL.md", expectedResource: name)
            print("SKILL_PRODUCT INSTRUCTIONS_LOADED \(fixture) \(id.rawValue)")
            return
        }
        if fixture == "npm-observation" {
            let registryBefore = try npmRegistryIdentities()
            let before = await AppRuntimeCore.shared.snapshots()
            let passive = InstructionRuntimeWorkWitness()
            let initial = try await RuntimeJobProgress.$reporter.withValue({ job in
                passive.executionIDs.insert(job.executionID)
            }) {
                try await service.plan(skillID: id, path: path, engine: .node, catalog: catalog, store: store)
            }
            #expect(initial.remediation.isEmpty && initial.lastTest == nil)
            #expect(passive.executionIDs.isEmpty)
            let after = await AppRuntimeCore.shared.snapshots()
            #expect(before.map { $0.state.rawValue + ":" + ($0.version ?? "") }
                == after.map { $0.state.rawValue + ":" + ($0.version ?? "") })
            let plan = try await service.recheck(skillID: id, path: path, engine: .node, catalog: catalog, store: store)
            #expect(plan.action.requirementsComplete && plan.readiness == .needsInstall && !plan.isExecutable)
            #expect(plan.missingRequirements.count == 1 && plan.missingRequirements[0].key.kind == .npmPackage)
            #expect(plan.remediation.count == 1 && plan.remediation[0].manager == .nodePackages)
            #expect(plan.remediation[0].target == "hanlin-npm-" + nonce && plan.remediation[0].versionConstraint == nil)
            #expect(plan.action.requirements.contains { $0.key.kind == .module && $0.key.name == "hanlin-npm-" + nonce })
            #expect(plan.issues.contains { $0.code == .missingFact },
                "The AST import remains independently unobserved")
            let readySnapshots = await AppRuntimeCore.shared.snapshots()
            let repeated = try await RuntimeJobProgress.$reporter.withValue({ job in
                passive.executionIDs.insert(job.executionID)
            }) {
                try await service.plan(skillID: id, path: path, engine: .node, catalog: catalog, store: store)
            }
            #expect(repeated.readiness == .needsInstall && passive.executionIDs.isEmpty)
            let finalSnapshots = await AppRuntimeCore.shared.snapshots()
            #expect(readySnapshots.map { $0.state.rawValue } == finalSnapshots.map { $0.state.rawValue })
            #expect(try npmRegistryIdentities() == registryBefore)
            #expect(try service.receipt(skillID: id, path: path, store: store) == nil)
            let resource = try #require(store.safeResourceURL(for: id, relativePath: path))
            try Data((source + "\n// changed source\n").utf8).write(to: resource)
            let stale = try await service.plan(skillID: id, path: path, engine: .node, catalog: catalog, store: store)
            #expect(stale.remediation.isEmpty && stale.missingRequirements.isEmpty)
            let reopened = SkillStore(rootDirectoryURL: store.rootDirectoryURL, onCatalogChange: {})
            let original = try #require(reopened.allStoredRecords().first { $0.id == id })
            let reopenedCatalog = HanlinSkillCatalog()
            reopenedCatalog.register(descriptor: original.descriptor, markdownDocument: original.markdownDocument,
                sourceDirectoryURL: original.directoryURL,
                resourceResolver: { reopened.safeResourceURL(for: id, relativePath: $0) })
            let cold = try await SkillRuntimeService().plan(skillID: id, path: path, engine: .node,
                catalog: reopenedCatalog, store: reopened)
            #expect(cold.remediation.isEmpty && cold.lastTest == nil)
            print("NPM_SKILL_SERVICE missingObserved=true installerTargetTyped=true passiveJobs=0 install=false importedSourceExecuted=false")
            return
        }
        let engine: RuntimeKind = ["python", "unicode", "requirements", "toml"].contains(fixture) ? .localPython
            : isTypeScript ? .typeScript : fixture == "jsc" ? .javaScriptCore : fixture == "shell" ? .shell : .node
        let initial = try await service.plan(skillID: id, path: path,
            engine: SkillRuntimeRequirements.engine(engine), catalog: catalog, store: store)
        #expect(initial.lastTest == nil, "Import must not manufacture an execution test")
        #expect(initial.action.requirements.allSatisfy { $0.evidence.sourceFingerprint == initial.action.sourceFingerprint },
            "Declared requirements must bind to the selected complete source generation")
        if fixture == "disabled" { store.setSkillEnabled(id: id, enabled: false) }
        let session = AssistantCapabilitySession(chatID: "fixture-" + nonce, isTemporaryChat: true)
        session.recordSkillLoaded(id: id, instructionText: markdown)
        let selectedEngine = fixture == "wrong-engine" ? RuntimeKind.localPython.rawValue : fixture == "unknown-engine" ? "ish" : engine.rawValue
        let arguments = try JSONSerialization.data(withJSONObject: ["skill_id": id.rawValue,
            "relative_path": path, "engine": selectedEngine, "arguments": [nonce, "עברית"]])
        let tool = ExecuteSkillResourceTool(catalog: catalog, store: store)
        let (started, signal) = AsyncStream<UUID>.makeStream()
        let task = Task { @MainActor in
            defer { signal.finish() }
            return await RuntimeJobProgress.$reporter.withValue({ job in
                if fixture == "cancel", job.stdoutBytes > 0 {
                    let file = AppRuntimeCore.shared.jobs.directory(id: job.executionID, kind: .node).appending(path: "stdout.log")
                    if let text = try? String(contentsOf: file, encoding: .utf8), text.contains("STARTED_" + nonce) {
                        signal.yield(job.executionID)
                    }
                }
            }) {
                await SkillRuntimeAuthorization.$approved.withValue(fixture != "denied") {
                await tool.execute(argumentsJSON: String(decoding: arguments, as: UTF8.self),
                    context: .init(localeIdentifier: "he", capabilitySession: session))
                }
            }
        }
        if fixture == "cancel" {
            var runningJob: UUID?
            for await id in started { runningJob = id; break }
            #expect(runningJob != nil, "Cancellation must interrupt the actual script after its stdout witness")
            task.cancel()
        }
        let result = await task.value
        if typeScriptRequirementFixture {
            // Inspect the facts produced by the actual analysis used for this tool
            // invocation, without substituting a synthetic report or rerunning it.
            let findings = SkillRuntimeService.shared.findings(skillID: id, path: path, catalog: catalog)
            let module = fixture == "typescript-runtime-missing" ? "hanlin_runtime_missing_" + nonce : typeModule
            let finding = try #require(findings.first { $0.kind == .moduleReference && $0.value == module })
            let plan = try await SkillRuntimeService.shared.plan(skillID: id, path: path,
                engine: .typeScript, arguments: [nonce, "עברית"], catalog: catalog, store: store, forExecution: true)
            #expect(plan.action.requirementsComplete)
            let runtimeRequirement = plan.action.requirements.contains { $0.key.kind == .module && $0.key.name == module }
            if fixture == "typescript-runtime-missing" {
                #expect(!finding.reason.hasPrefix("typeOnly"))
                #expect(runtimeRequirement && !plan.isExecutable)
                #expect(plan.missingRequirements.isEmpty && plan.remediation.isEmpty,
                    "An unobserved runtime package stays unknown; it does not become a guessed installation.")
            } else {
                #expect(["typeOnlyImportNotRuntimeRequirement", "typeOnlyExportNotRuntimeRequirement"].contains(finding.reason))
                #expect(runtimeRequirement == (fixture == "typescript-type-declared"),
                    "Erased syntax cannot add a runtime requirement or remove an explicit YAML declaration.")
            }
        }
        if ["missing-module", "unknown-engine", "disabled", "denied", "wrong-engine", "failure", "cancel", "requirements", "toml", "package-manifest",
            "typescript-runtime-missing", "typescript-type-missing", "typescript-type-declared"].contains(fixture) {
            #expect(!result.outcome.isSuccess, "\(fixture) incorrectly succeeded: \(result.modelText)")
            #expect(!result.modelText.contains("UNEXPECTED_LATE_" + nonce))
            if fixture == "typescript-type-missing" {
                #expect(result.modelText.contains("TypeScript compilation failed"))
                #expect(result.modelText.contains(typeModule),
                    "The original compiler must still reject missing declarations after runtime projection.")
                #expect(try service.receipt(skillID: id, path: path, store: store) == nil)
            }
            if ["typescript-runtime-missing", "typescript-type-declared"].contains(fixture) {
                #expect(result.modelText.contains("Skill requirements are not verified"))
                #expect(try service.receipt(skillID: id, path: path, store: store) == nil)
            }
            if fixture == "cancel" {
                let recorded = try service.receipt(skillID: id, path: path, store: store)
                let receipt = try #require(recorded)
                #expect(receipt.status == .cancelled && receipt.result.wasCancelled)
                #expect(receipt.result.stdout.contains("STARTED_" + nonce))
            }
            if fixture == "failure" {
                let recorded = try service.receipt(skillID: id, path: path, store: store)
                let receipt = try #require(recorded)
                #expect(receipt.status == .failed && receipt.result.stderr.contains("EXPECTED_FAILURE_" + nonce),
                    "The intentionally throwing resource must actually execute; a planning rejection is not this test")
            }
            print("SKILL_PRODUCT REJECTED_OR_FAILED \(fixture) \(result.outcome)")
            return
        }
        try #require(result.outcome.isSuccess, "\(fixture): \(result.modelText)")
        try #require(result.modelText.contains(nonce), "Original engine did not return the execution challenge")
        let reopened = SkillRuntimeService()
        let recorded = try reopened.receipt(skillID: id, path: path, store: store)
        let receipt = try #require(recorded)
        try #require(receipt.status == .executionPass && receipt.result.stdout.contains(nonce))
        #expect(receipt.test?.actionFingerprint == SkillRuntimeRequirements.digest(Data(source.utf8)))
        if fixture == "hidden-resource" || fixture == "reinstall" {
            // Reopen with the same actual invocation and completed analysis first:
            // an empty analysis cache or different argv is not source invalidation.
            try await reopened.analyze(skillID: id, path: path, catalog: catalog, store: store)
            let originalTest = try #require(receipt.test)
            let unchanged = try await reopened.plan(skillID: id, path: path,
                engine: SkillRuntimeRequirements.engine(engine), arguments: [nonce, "עברית"],
                catalog: catalog, store: store)
            try #require(unchanged.readiness == .verified && unchanged.lastTest == originalTest,
                "The unchanged invocation must reuse its genuine successful execution before mutation")
            if fixture == "hidden-resource" {
                try store.addOrUpdateTextResource(for: id, relativePath: ".helper.txt", content: "changed helper")
            } else {
                try store.addOrUpdateTextResource(for: id, relativePath: path, content: "console.log('changed-source');")
            }
            try await reopened.analyze(skillID: id, path: path, catalog: catalog, store: store)
            let changed = try await reopened.plan(skillID: id, path: path,
                engine: SkillRuntimeRequirements.engine(engine), arguments: [nonce, "עברית"],
                catalog: catalog, store: store)
            #expect(changed.action.requirementsComplete && changed.readiness == .likely)
            #expect(changed.lastTest == nil, "Changed source cannot retain an old execution pass")
            #expect(changed.binding == unchanged.binding)
            #expect(changed.action.invocationFingerprint == unchanged.action.invocationFingerprint)
            #expect(changed.action.sourceFingerprint != unchanged.action.sourceFingerprint)
            if fixture == "hidden-resource" {
                #expect(changed.action.actionFingerprint == unchanged.action.actionFingerprint,
                    "The executable is unchanged; the hidden helper invalidates the complete source identity")
            } else {
                #expect(changed.action.actionFingerprint != unchanged.action.actionFingerprint)
            }
            #expect(try reopened.receipt(skillID: id, path: path, store: store)?.test == originalTest,
                "Invalidation must reject the old receipt without deleting or rewriting its evidence")
            print("SKILL_PRODUCT CACHE_INVALIDATION \(fixture) verified_before=true same_argv=true receipt_preserved=true")
        }
        print("SKILL_PRODUCT EXECUTION_PASS \(fixture) job=\(receipt.result.executionID) source=\(receipt.test?.actionFingerprint ?? "missing")")
    }

    @Test(arguments: ["traversal", "malformed-yaml", "external-reference"])
    func hostileImportedArchivesAreRejectedBeforeInstallation(_ fixture: String) throws {
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let url = root.appending(path: "hostile.zip"), archive = try Archive(url: root.appending(path: "hostile.zip"), accessMode: .create)
        let markdown = fixture == "malformed-yaml" ? "---\nname: [invalid\n---\nbody"
            : "---\nname: hostile\ndescription: Hostile fixture\n---\nbody"
        let entries = fixture == "traversal" ? [("SKILL.md", markdown), ("../escape.txt", "must-not-write")]
            : fixture == "external-reference" ? [("SKILL.md", markdown), ("/absolute/escape.txt", "must-not-write")]
            : [("SKILL.md", markdown)]
        for (path, string) in entries {
            let bytes = Data(string.utf8)
            try archive.addEntry(with: path, type: .file, uncompressedSize: Int64(bytes.count)) { position, size in
                let offset = Int(position)
                return bytes.subdata(in: offset..<(offset + size))
            }
        }
        do {
            let staged = try SkillImporter().stageAndInspect(fileURL: url)
            staged.cleanup(); Issue.record("Hostile fixture was admitted: \(fixture)")
        } catch { #expect(!FileManager.default.fileExists(atPath: root.appending(path: "escape.txt").path)) }
    }
}

@MainActor
private final class InstructionRuntimeWorkWitness {
    var executionIDs: Set<UUID> = []
}
