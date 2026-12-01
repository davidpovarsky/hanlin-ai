import Foundation
import HanlinAgentCore
import Testing
@testable import AI_Hanlin

@MainActor
@Suite("Original MCP schema capture", .serialized)
struct MCPOriginalSchemaCaptureTests {
    @Test(.timeLimit(.minutes(2)), arguments: ["single", "paged"])
    func largeAndPaginatedOriginalCatalogsKeepExactSchemas(_ scenario: String) async throws {
        let fixture = try await fixture(scenario: scenario)
        defer { try? FileManager.default.removeItem(at: fixture.package) }
        do {
            let tools = try await fixture.session.connect()
            try verify(tools, version: 0)
            await fixture.session.disconnect()
        } catch {
            await fixture.session.disconnect()
            throw error
        }
    }

    @Test(.timeLimit(.minutes(2)))
    func concurrentRefreshReplacesAllPagesAndRemovesOldAliases() async throws {
        let fixture = try await fixture(scenario: "paged")
        defer { try? FileManager.default.removeItem(at: fixture.package) }
        do {
            let catalog = MCPToolCatalog()
            let original = try await fixture.session.connect()
            try verify(original, version: 0)
            _ = await catalog.replace(server: fixture.server, tools: original)
            let rotated = try await fixture.session.call(name: "rotate", argumentsJSON: "{}")
            #expect(!rotated.isError)

            // The same real session may be refreshed by settings and a list-changed
            // observer concurrently. Each caller must receive the complete new list.
            async let first = fixture.session.refreshTools()
            async let second = fixture.session.refreshTools()
            async let third = fixture.session.refreshTools()
            let refreshed = try await [first, second, third]
            for tools in refreshed {
                try verify(tools, version: 1)
                _ = await catalog.replace(server: fixture.server, tools: tools)
            }
            let committed = await catalog.descriptors(serverIDs: [fixture.server.id])
            try verify(committed, version: 1)
            #expect(await catalog.liveDescriptor(serverID: fixture.server.id, toolName: "v0_tool_299") == nil)
            #expect(await catalog.liveDescriptor(serverID: fixture.server.id, toolName: "v1_tool_299") != nil)
            #expect(Set(await fixture.session.tools.map(\.originalName)) == Set(committed.map(\.originalName)))
            await fixture.session.disconnect()
        } catch {
            await fixture.session.disconnect()
            throw error
        }
    }

    @Test(.timeLimit(.minutes(2)), arguments: ["duplicate_key", "duplicate_pages"])
    func invalidOriginalSchemasNeverFallBackToTheWireSDKProjection(_ scenario: String) async throws {
        let fixture = try await fixture(scenario: scenario)
        defer { try? FileManager.default.removeItem(at: fixture.package) }
        do {
            _ = try await fixture.session.connect()
            Issue.record("An ambiguous original schema was accepted through MCP.Value fallback.")
        } catch is EmbeddedNodeMCPTransport.SchemaObservationError {
            #expect(await fixture.session.tools.isEmpty)
        } catch {
            await fixture.session.disconnect()
            throw error
        }
        await fixture.session.disconnect()
    }

    private func verify(_ tools: [MCPToolDescriptor], version: Int) throws {
        #expect(tools.count == 301)
        #expect(Set(tools.map(\.originalName)) == Set((0..<300).map { "v\(version)_tool_\($0)" } + ["rotate"]))
        #expect(tools.allSatisfy { $0.originalInputSchemaVerified == true })
        // Validate schemas across both sides of the former 256-entry truncation.
        for index in [0, 149, 150, 255, 256, 299] {
            let descriptor = try #require(tools.first { $0.originalName == "v\(version)_tool_\(index)" })
            let validator = try HanlinHostSchemaValidation(schemaJSON: descriptor.inputSchemaJSON)
            try validator.validate(argumentsJSON: Data(#"{"n":1.234567890123456789}"#.utf8))
            #expect(throws: HanlinHostSchemaValidation.Failure.invalidArguments) {
                try validator.validate(argumentsJSON: Data(#"{"n":1.2345678901234567}"#.utf8))
            }
        }
    }

    private func fixture(scenario: String) async throws -> (
        package: URL, server: MCPServerDescriptor, session: MCPClientSession
    ) {
        let id = UUID()
        let package = RuntimeFileLayout.default.mcpPackages.appending(
            path: id.uuidString.lowercased(), directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: package, withIntermediateDirectories: true)
        let entry = package.appending(path: "server.mjs")
        do {
            try Data(#"{"name":"original-schema-capture","version":"1.0.0","type":"module"}"#.utf8)
                .write(to: package.appending(path: "package.json"))
            try Data(serverSource(scenario: scenario).utf8).write(to: entry)
            let server = MCPServerDescriptor(id: id, slug: "original-schema-capture",
                displayName: "Original schema capture", packageName: "original-schema-capture",
                resolvedVersion: "1.0.0", entryPoint: entry.path, packageRoot: package.path,
                compatibility: .pendingProbe)
            let configuration = try MCPServerConfiguration.make(descriptor: server, resolvedPaths: .init(
                packageRoot: package, entryPoint: entry, entryPointRelativePath: "server.mjs",
                requiredMigration: false))
            let host = try await AppRuntimeCore.shared.node.ensureRunning()
            let transport = EmbeddedNodeMCPTransport(server: configuration, connection: host)
            return (package, server, MCPClientSession(server: server, transport: transport))
        } catch {
            try? FileManager.default.removeItem(at: package)
            throw error
        }
    }

    private func serverSource(scenario: String) -> String {
        #"""
        import {createInterface} from 'node:readline';
        const scenario = "\#(scenario)";
        let version = 0;
        const exactSchema = '{"type":"object","properties":{"n":{"const":1.234567890123456789}},"required":["n"]}';
        const description = 'x'.repeat(5000);
        function reply(request, result) {
          process.stdout.write('{"jsonrpc":"2.0","id":'+JSON.stringify(request.id)+',"result":'+result+'}\n');
        }
        function tool(name, schema = exactSchema) {
          return '{"name":'+JSON.stringify(name)+',"description":'+JSON.stringify(description)+',"inputSchema":'+schema+'}';
        }
        createInterface({input:process.stdin}).on('line', line => {
          const request = JSON.parse(line);
          if (request.method === 'initialize') {
            reply(request, JSON.stringify({protocolVersion:request.params.protocolVersion,
              capabilities:{tools:{listChanged:true}},serverInfo:{name:'original-schema-capture',version:'1'}}));
          } else if (request.method === 'tools/list') {
            if (scenario === 'duplicate_key') {
              reply(request, '{"tools":['+tool('ambiguous','{"type":"object","properties":{"n":{"const":1,"const":2}}}')+']}');
              return;
            }
            if (scenario === 'duplicate_pages') {
              const next = request.params?.cursor ? '' : ',"nextCursor":"repeat"';
              reply(request, '{"tools":['+tool('same_name')+']'+next+'}');
              return;
            }
            const tools = Array.from({length:300}, (_, index) => tool('v'+version+'_tool_'+index));
            tools.push('{"name":"rotate","inputSchema":{"type":"object"}}');
            const offset = Number(request.params?.cursor ?? 0);
            const end = scenario === 'single' ? tools.length : Math.min(offset+150,tools.length);
            const next = end < tools.length ? ',"nextCursor":'+JSON.stringify(String(end)) : '';
            // Keep response delivery asynchronous, as it is for a real remote catalog.
            setTimeout(() => reply(request,'{"tools":['+tools.slice(offset,end).join(',')+']'+next+'}'), 10);
          } else if (request.method === 'tools/call' && request.params.name === 'rotate') {
            version += 1;
            reply(request, JSON.stringify({content:[{type:'text',text:'catalog rotated'}],isError:false}));
            process.stdout.write('{"jsonrpc":"2.0","method":"notifications/tools/list_changed"}\n');
          }
        });
        """#
    }
}
