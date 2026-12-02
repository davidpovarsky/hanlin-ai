import Foundation
import MCP
import Testing
@testable import AI_Hanlin

@Suite("Original MCP resources and prompts", .serialized)
@MainActor
struct MCPResourcePromptTests {
    @Test(.timeLimit(.minutes(2)), arguments: ["resources", "prompts", "both", "empty", "mixed"])
    func capabilityAwareStartupUsesOnlyDeclaredToolDiscovery(_ mode: String) async throws {
        try await withFixture(mode) { fixture in
            let capabilities = try await fixture.api.capabilities(for: fixture.server.id)
            #expect((capabilities.resources != nil) == ["resources", "both", "mixed"].contains(mode))
            #expect((capabilities.prompts != nil) == ["prompts", "both", "mixed"].contains(mode))
            #expect((capabilities.tools != nil) == (mode == "mixed"))
            #expect(fixture.api.statuses[fixture.server.id]?.state == .running)
            #expect(fixture.api.statuses[fixture.server.id]?.toolCount == (mode == "mixed" ? 1 : 0))
            let tools = try await fixture.api.tools(for: fixture.server.id)
            #expect(tools.map(\.originalName) == (mode == "mixed" ? ["fixture_echo"] : []))
            try await fixture.api.refreshTools(fixture.server.id)
            let requests = try requests(fixture)
            #expect(requests.filter { $0["method"] as? String == "initialize" }.count == 1)
            #expect(requests.filter { $0["method"] as? String == "tools/list" }.count == (mode == "mixed" ? 2 : 0))
            #expect(!requests.contains { $0["method"] as? String == "tools/call" })
        }
    }

    @Test(.timeLimit(.minutes(2)))
    func resourcePagesTemplatesAndContentsPreserveOriginalValues() async throws {
        try await withFixture("resources") { fixture in
            let page: MCP.ListResources.Result = try await fixture.api.resources(for: fixture.server.id)
            #expect(page.resources.map(\.name) == ["first"])
            let cursor = try #require(page.nextCursor)
            #expect(Data(cursor.utf8) == Data("e\u{301}:/?opaque=1".utf8))
            let resource = try #require(page.resources.first)
            #expect(resource.uri == "fixture://listed/unread")
            #expect(resource.title == "Original resource" && resource.size == 4)
            #expect(resource.annotations?.audience == [.user, .assistant])
            #expect(resource.annotations?.priority == 0.5)
            #expect(resource.annotations?.lastModified == "2026-12-01T00:00:00Z")
            #expect(resource.icons?.first?.src == "https://example.invalid/icon.svg")
            let pageJSON = try json(page)
            #expect((pageJSON["_meta"] as? [String: Any])?["fixturePage"] as? String == "first")
            let resourcesJSON = try #require(pageJSON["resources"] as? [[String: Any]])
            #expect((resourcesJSON[0]["_meta"] as? [String: Any])?["source"] as? String == "original-server")

            let second = try await fixture.api.resources(for: fixture.server.id, cursor: cursor)
            #expect(second.resources.map(\.name) == ["second"] && second.nextCursor == nil)
            let secondMeta = try #require(try json(second)["_meta"] as? [String: Any])
            #expect(Data(try #require(secondMeta["cursor"] as? String).utf8) == Data(cursor.utf8))

            let templates = try await fixture.api.resourceTemplates(for: fixture.server.id)
            #expect(templates.templates.first?.uriTemplate == "fixture://template/{path}{?query}")
            #expect(templates.templates.first?.name == "original-template")
            #expect((try json(templates)["_meta"] as? [String: Any])?["fixturePage"] as? String == "template-first")
            let templateCursor = try #require(templates.nextCursor)
            let lastTemplates = try await fixture.api.resourceTemplates(for: fixture.server.id, cursor: templateCursor)
            #expect(lastTemplates.templates.isEmpty && lastTemplates.nextCursor == nil)

            let result: MCP.ReadResource.Result = try await fixture.api.readResource("fixture://document", from: fixture.server.id)
            #expect(result.contents.count == 2)
            #expect(result.contents[0].uri == "fixture://returned/never-follow")
            #expect(result.contents[0].mimeType == "text/javascript")
            #expect(result.contents[0].text?.contains("writeFileSync") == true)
            #expect(result.contents[1].mimeType == "application/octet-stream")
            #expect(Data(base64Encoded: try #require(result.contents[1].blob)) == Data([0, 1, 254, 255]))
            #expect((try json(result)["_meta"] as? [String: Any])?["kind"] as? String == "read")
            let contents = try #require(try json(result)["contents"] as? [[String: Any]])
            #expect((contents[0]["_meta"] as? [String: Any])?["content"] as? String == "text")
            #expect((contents[1]["_meta"] as? [String: Any])?["content"] as? String == "blob")

            let observed = try requests(fixture)
            #expect(observed.filter { $0["method"] as? String == "resources/read" }.count == 1)
            #expect(!observed.contains { $0["method"] as? String == "tools/call" })
            #expect(!FileManager.default.fileExists(atPath: fixture.package.appending(path: "executed.txt").path))
        }
    }

    @Test(.timeLimit(.minutes(2)))
    func promptArgumentsRolesAndContentsUseTheOriginalSDK() async throws {
        try await withFixture("prompts") { fixture in
            let page: MCP.ListPrompts.Result = try await fixture.api.prompts(for: fixture.server.id)
            #expect(page.prompts.first?.name == "opaque/é")
            #expect(page.prompts.first?.arguments?.first?.required == true)
            #expect(page.prompts.first?.arguments?.first?.title == "Original topic")
            #expect((try json(page)["_meta"] as? [String: Any])?["fixturePage"] as? String == "prompt-first")
            let cursor = try #require(page.nextCursor)
            let next = try await fixture.api.prompts(for: fixture.server.id, cursor: cursor)
            #expect(next.prompts.isEmpty && next.nextCursor == nil)
            let arguments = ["topic": "שלום 👩‍💻", "path": "e\u{301}", "empty": ""]
            let prompt: MCP.GetPrompt.Result = try await fixture.api.prompt("opaque/é", arguments: arguments, from: fixture.server.id)
            #expect(prompt.description == "Original prompt")
            #expect(prompt.messages.map(\.role) == [.user, .assistant, .user, .assistant, .user])
            let raw = try json(prompt)
            let messages = try #require(raw["messages"] as? [[String: Any]])
            let content = try messages.map { try #require($0["content"] as? [String: Any]) }
            #expect(content.compactMap { $0["type"] as? String } == ["text", "image", "audio", "resource", "resource_link"])
            #expect(content[1]["mimeType"] as? String == "image/png")
            #expect(content[2]["mimeType"] as? String == "audio/wav")
            #expect((content[3]["resource"] as? [String: Any])?["text"] as? String == "Embedded content")
            #expect((content[3]["_meta"] as? [String: Any])?["embedded"] as? Bool == true)
            #expect(content[4]["uri"] as? String == "fixture://prompt/never-follow")
            let metadata = try #require(raw["_meta"] as? [String: Any])
            let echoed = try #require(metadata["arguments"] as? [String: String])
            #expect(echoed["topic"] == arguments["topic"] && echoed["empty"] == "")
            #expect(Data(try #require(echoed["path"]).utf8) == Data(try #require(arguments["path"]).utf8))
            let observed = try requests(fixture)
            #expect(observed.filter { $0["method"] as? String == "prompts/get" }.count == 1)
            #expect(!observed.contains { ["tools/call", "resources/read"].contains($0["method"] as? String ?? "") })
            #expect(!FileManager.default.fileExists(atPath: fixture.package.appending(path: "executed.txt").path))
        }
    }

    @Test(.timeLimit(.minutes(2)))
    func unadvertisedCapabilitiesFailBeforeContentRPC() async throws {
        try await withFixture("empty") { fixture in
            _ = try await fixture.api.capabilities(for: fixture.server.id)
            let operations: [@MainActor () async throws -> Void] = [
                { _ = try await fixture.api.resources(for: fixture.server.id) },
                { _ = try await fixture.api.resourceTemplates(for: fixture.server.id) },
                { _ = try await fixture.api.readResource("fixture://document", from: fixture.server.id) },
                { _ = try await fixture.api.prompts(for: fixture.server.id) },
                { _ = try await fixture.api.prompt("opaque/é", from: fixture.server.id) }
            ]
            for operation in operations {
                do { try await operation(); Issue.record("An unadvertised capability was accepted.") }
                catch let error as MCP.MCPError {
                    guard case .methodNotFound = error else { throw error }
                }
            }
            let observed = try requests(fixture)
            #expect(observed.allSatisfy {
                ["initialize", "notifications/initialized"].contains($0["method"] as? String ?? "")
            })
            #expect(fixture.api.statuses[fixture.server.id]?.state == .running)
        }
    }

    @Test(.timeLimit(.minutes(2)))
    func contentErrorsDoNotBecomeSuccessfulEmptyResults() async throws {
        try await withFixture("both") { fixture in
            do {
                _ = try await fixture.api.readResource("fixture://missing", from: fixture.server.id)
                Issue.record("The original server error was swallowed.")
            } catch let error as MCP.MCPError {
                #expect(error.localizedDescription.contains("fixture-resource-missing"))
            }
            do {
                _ = try await fixture.api.prompt("missing", from: fixture.server.id)
                Issue.record("The original prompt error was swallowed.")
            } catch let error as MCP.MCPError {
                #expect(error.localizedDescription.contains("fixture-prompt-missing"))
            }
            #expect(fixture.api.statuses[fixture.server.id]?.state == .running)
            let result = try await fixture.api.readResource("fixture://document", from: fixture.server.id)
            #expect(result.contents.count == 2 && fixture.api.lastError == nil)
        }
    }

    @Test(.timeLimit(.minutes(2)), arguments: ["task-resource", "task-prompt", "owner-resource", "owner-prompt"])
    func cancellingContentRequestsUsesTheOriginalRequestID(_ mode: String) async throws {
        try await withFixture("both") { fixture in
            let owner = RuntimeUserOperation()
            let task = Task {
                try await RuntimeUserOperation.$current.withValue(owner) {
                    if mode.hasSuffix("resource") {
                        _ = try await fixture.api.readResource("fixture://blocked", from: fixture.server.id)
                    } else {
                        _ = try await fixture.api.prompt("blocked", from: fixture.server.id)
                    }
                }
            }
            do {
                let method = mode.hasSuffix("resource") ? "resources/read" : "prompts/get"
                let request = try await waitForRequest(fixture, method: method)
                if mode.hasPrefix("owner") { owner.interrupt(reason: "Fixture owner cancelled this content request") }
                else { task.cancel() }
                let cancellation = try await waitForRequest(fixture, method: "notifications/cancelled")
                let parameters = try #require(cancellation["params"] as? [String: Any])
                let originalID = try #require(request["id"])
                let cancelledID = try #require(parameters["requestId"])
                #expect(try JSONSerialization.data(withJSONObject: [originalID])
                    == JSONSerialization.data(withJSONObject: [cancelledID]))
                if case .success = await task.result { Issue.record("Cancelled content was delivered as success.") }
                // The fixture deliberately replies late despite cancellation. The
                // original SDK must ignore that ID and keep the next call usable.
                let release = try await fixture.api.readResource("fixture://release", from: fixture.server.id)
                #expect(release.contents.first?.text == "released")
                let next = try await fixture.api.readResource("fixture://document", from: fixture.server.id)
                #expect(next.contents.count == 2 && !fixture.api.isPerformingAdministration)
            } catch {
                task.cancel()
                await fixture.provider.controller.stopAll()
                _ = await task.result
                throw error
            }
        }
    }

    @Test(.timeLimit(.minutes(2)), arguments: ["task", "owner"])
    func interruptedContentRequestsNeverStartTheServer(_ mode: String) async throws {
        try await withFixture("both") { fixture in
            let owner = RuntimeUserOperation()
            if mode == "owner" { owner.interrupt(reason: "Fixture interruption before admission") }
            let task = Task {
                try await RuntimeUserOperation.$current.withValue(owner) {
                    try await fixture.api.readResource("fixture://document", from: fixture.server.id)
                }
            }
            if mode == "task" { task.cancel() }
            if case .success = await task.result { Issue.record("An interrupted request succeeded.") }
            let recordedRequests = try requests(fixture)
            #expect(recordedRequests.isEmpty)
            #expect(!fixture.api.isPerformingAdministration)
        }
    }

    @Test(.timeLimit(.minutes(2)))
    func publicFacadeUsesOriginalRegistryAndAdmission() async throws {
        try await withFixture("both") { fixture in
            #expect(fixture.api.servers.map(\.id) == [fixture.server.id])
            try await fixture.api.setEnabled(false)
            do {
                _ = try await fixture.api.resources(for: fixture.server.id)
                Issue.record("Disabled MCP content access succeeded.")
            } catch AI_Hanlin.MCPError.featureDisabled {}
            #expect(try requests(fixture).isEmpty)
            try await fixture.api.setEnabled(true)
            let task = Task { try await fixture.api.readResource("fixture://blocked", from: fixture.server.id) }
            do {
                _ = try await waitForRequest(fixture, method: "resources/read")
                do {
                    _ = try await fixture.api.capabilities(for: fixture.server.id)
                    Issue.record("An overlapping administration acquired the original owner's lease.")
                } catch HanlinApplicationMCPError.operationInProgress {}
                task.cancel()
                _ = try await waitForRequest(fixture, method: "notifications/cancelled")
                if case .success = await task.result { Issue.record("Cancelled content succeeded.") }
                #expect(!fixture.api.isPerformingAdministration)
                _ = try await fixture.api.capabilities(for: fixture.server.id)
                var settings = MCPServerSettings(server: fixture.server)
                settings.isGloballyEnabled = false
                _ = try await fixture.api.updateServer(fixture.server.id, settings: settings)
                let before = try requests(fixture).count
                do {
                    _ = try await fixture.api.readResource("fixture://document", from: fixture.server.id)
                    Issue.record("A globally disabled server returned content.")
                } catch AI_Hanlin.MCPError.serverNotFound {}
                #expect(try requests(fixture).count == before)
            } catch {
                task.cancel()
                await fixture.provider.controller.stopAll()
                _ = await task.result
                throw error
            }
        }
    }

    @Test(.timeLimit(.minutes(2)))
    func stoppedGenerationCannotDeliverOldContent() async throws {
        try await withFixture("both") { fixture in
            let first = try await fixture.api.readResource("fixture://document", from: fixture.server.id)
            let oldInstance = try #require((try json(first)["_meta"] as? [String: Any])?["instance"] as? String)
            let oldGeneration = try #require(fixture.api.statuses[fixture.server.id]?.generation)
            let task = Task { try await fixture.api.prompt("blocked", from: fixture.server.id) }
            do {
                _ = try await waitForRequest(fixture, method: "prompts/get")
                // The same controller path is also used by scene/background
                // lifecycle. It must drain this exact old connection.
                try await fixture.provider.controller.restart(fixture.server)
                if case .success = await task.result { Issue.record("A stopped generation delivered content.") }
                let next = try await fixture.api.readResource("fixture://document", from: fixture.server.id)
                let instance = try #require((try json(next)["_meta"] as? [String: Any])?["instance"] as? String)
                #expect(instance != oldInstance)
                #expect(try #require(fixture.api.statuses[fixture.server.id]?.generation) > oldGeneration)
            } catch {
                task.cancel()
                await fixture.provider.controller.stopAll()
                _ = await task.result
                throw error
            }
        }
    }

    @Test(.timeLimit(.minutes(2)), arguments: ["missing-layout", "outside-host"])
    func isolatedMetadataCannotBypassTheOriginalHostRoot(_ layoutMode: String) async throws {
        try await withFixture("both", layoutMode: layoutMode) { fixture in
            do {
                _ = try await fixture.api.resources(for: fixture.server.id)
                Issue.record("A missing/cross-root package bypassed the original path validation.")
            } catch {
                let status = try #require(fixture.api.statuses[fixture.server.id])
                #expect(status.state == .failed)
                if layoutMode == "missing-layout" {
                    #expect(error as? MCPServerPathResolutionError == .packageDirectoryMissing)
                    #expect(status.failure?.kind == .packageInstallationMissing)
                } else {
                    #expect(error.localizedDescription.contains("MCP generation escapes its installed server directory."))
                    #expect(status.failure?.kind == .runtimeFailure)
                }
            }
            #expect(try requests(fixture).isEmpty)
        }
    }

    @Test(.timeLimit(.minutes(2)), arguments: ["resource", "prompt", "tool"])
    func cancellationBeforePinnedSDKRegistrationIsRetained(_ kind: String) async throws {
        try await withFixture("mixed") { fixture in
            switch kind {
            case "resource":
                try await checkBeforeRegistration(ReadResource.request(.init(uri: "fixture://blocked")), fixture: fixture)
            case "prompt":
                try await checkBeforeRegistration(GetPrompt.request(.init(name: "blocked")), fixture: fixture)
            default:
                try await checkBeforeRegistration(CallTool.request(.init(name: "fixture_echo", arguments: nil, meta: nil)), fixture: fixture)
            }
        }
    }

    @Test(.timeLimit(.minutes(2)), arguments: ["resource", "prompt", "tool"])
    func cancellationAfterRegistrationBeforeSubmissionDoesNotSend(_ kind: String) async throws {
        try await withFixture("mixed") { fixture in
            switch kind {
            case "resource":
                try await checkRegisteredCancellation(ReadResource.request(.init(uri: "fixture://blocked")), fixture: fixture)
            case "prompt":
                try await checkRegisteredCancellation(GetPrompt.request(.init(name: "blocked")), fixture: fixture)
            default:
                try await checkRegisteredCancellation(CallTool.request(.init(name: "fixture_echo", arguments: nil, meta: nil)), fixture: fixture)
            }
        }
    }

    @Test(.timeLimit(.minutes(2)))
    func cancelledRequestCannotCancelSiblingOrNextRequest() async throws {
        try await withFixture("both") { fixture in
            let transport = try await originalTransport(fixture)
            let session = MCPClientSession(server: fixture.server, transport: transport)
            _ = try await session.connect()
            let cancelled = Task { try await session.readResource(uri: "fixture://blocked") }
            let sibling = Task { try await session.prompt(name: "opaque/é", arguments: ["topic": "Independent"]) }
            do {
                let request = try await waitForRequest(fixture, method: "resources/read")
                cancelled.cancel()
                let prompt = try await sibling.value
                #expect(prompt.messages.count == 5)
                if case .success = await cancelled.result { Issue.record("Cancelled request returned content.") }
                let cancellation = try await waitForRequest(fixture, method: "notifications/cancelled")
                let parameters = try #require(cancellation["params"] as? [String: Any])
                #expect(try JSONSerialization.data(withJSONObject: [try #require(request["id"])])
                    == JSONSerialization.data(withJSONObject: [try #require(parameters["requestId"])]))
                _ = try await session.readResource(uri: "fixture://release")
                let next = try await session.readResource(uri: "fixture://document")
                #expect(next.contents.count == 2)
                await session.disconnect()
                #expect(await transport.managedRequestCount == 0)
            } catch {
                cancelled.cancel()
                sibling.cancel()
                await session.disconnect()
                _ = await cancelled.result
                _ = await sibling.result
                throw error
            }
        }
    }

    @Test(.timeLimit(.minutes(2)))
    func disconnectReleasesManagedSubmissionWaiters() async throws {
        try await withFixture("both") { fixture in
            let request = ReadResource.request(.init(uri: "fixture://blocked"))
            let submission = RequestGate()
            let notification = RequestGate()
            try await withOriginalClient(fixture, checkpoint: { id, point in
                guard id == request.id else { return }
                switch point {
                case .submissionEntered: await submission.hold()
                case .cancellationWaiting: await notification.signal()
                case .disconnecting: await submission.release()
                default: break
                }
            }, releaseGates: {
                await submission.release()
                await notification.release()
            }) { client, transport in
                try await withArmedRequest(request, client: client, transport: transport, releaseGates: {
                    await submission.release()
                    await notification.release()
                }) { ticket, context in
                    try #require(await submission.waitUntilEntered())
                    ticket.cancel(reason: "Cancel an admitted request before disconnect")
                    try #require(await notification.waitUntilEntered())
                    try await expectCancellation(context)
                }
                // The caller is done, but the original submission/notification
                // still owns this ticket until disconnect releases those paths.
                #expect(await transport.managedRequestCount == 1)
                await client.disconnect()
                #expect(await transport.managedRequestCount == 0)
                #expect(try requests(fixture).allSatisfy {
                    ["initialize", "notifications/initialized"].contains($0["method"] as? String ?? "")
                })
            }
            // A new original connection/generation remains usable after the old
            // request and its exact waiters have fully drained.
            try await withOriginalClient(fixture) { client, _ in
                let next = try await client.send(ReadResource.request(.init(uri: "fixture://document")))
                #expect(try await next.value.contents.count == 2)
            }
        }
    }

    private func checkBeforeRegistration<M: MCP.Method>(_ request: MCP.Request<M>, fixture: Fixture) async throws {
        try await withOriginalClient(fixture) { client, transport in
            try await withArmedRequest(request, client: client, transport: transport, beforeRegistration: true) { _, context in
                try await expectCancellation(context)
            }
            #expect(await transport.managedRequestCount == 0)
            #expect(try requests(fixture).allSatisfy {
                ["initialize", "notifications/initialized"].contains($0["method"] as? String ?? "")
            })
            #expect(!FileManager.default.fileExists(atPath: fixture.package.appending(path: "executed.txt").path))
            let next = try await client.send(ReadResource.request(.init(uri: "fixture://document")))
            #expect(try await next.value.contents.count == 2)
        }
    }

    private func checkRegisteredCancellation<M: MCP.Method>(_ request: MCP.Request<M>, fixture: Fixture) async throws {
        let registration = RequestGate()
        try await withOriginalClient(fixture, checkpoint: { id, point in
            if id == request.id, point == .registered { await registration.hold() }
        }, releaseGates: { await registration.release() }) { client, transport in
            try await withArmedRequest(request, client: client, transport: transport,
                                       releaseGates: { await registration.release() }) { ticket, context in
                try #require(await registration.waitUntilEntered())
                ticket.cancel(reason: "Cancel after registration, before Host submission")
                await registration.release()
                try await expectCancellation(context)
            }
            #expect(await transport.managedRequestCount == 0)
            #expect(try requests(fixture).allSatisfy {
                ["initialize", "notifications/initialized"].contains($0["method"] as? String ?? "")
            })
            #expect(!FileManager.default.fileExists(atPath: fixture.package.appending(path: "executed.txt").path))
            let next = try await client.send(ReadResource.request(.init(uri: "fixture://document")))
            #expect(try await next.value.contents.count == 2)
        }
    }

    private func withArmedRequest<M: MCP.Method>(
        _ request: MCP.Request<M>, client: MCP.Client, transport: EmbeddedNodeMCPTransport,
        beforeRegistration: Bool = false,
        releaseGates: @Sendable () async -> Void = {},
        _ body: @MainActor (MCPRequestCancellation, MCP.RequestContext<M.Result>) async throws -> Void
    ) async throws {
        let ticket = MCPRequestCancellation(requestID: request.id, client: client, transport: transport)
        var context: MCP.RequestContext<M.Result>?
        do {
            try await transport.armRequest(ticket)
            let pending: MCP.RequestContext<M.Result>
            if beforeRegistration {
                pending = try await client.sendThenCancelBeforeRegistration(request, ticket: ticket)
            } else {
                pending = try await client.send(request)
            }
            context = pending
            try await body(ticket, pending)
            _ = try? await pending.value
            await transport.finishRequest(ticket, contextCreated: true)
        } catch {
            ticket.cancel(reason: "Owned fixture request cleanup")
            await releaseGates()
            if let context { _ = try? await context.value }
            await transport.finishRequest(ticket, contextCreated: context != nil)
            throw error
        }
    }

    private func expectCancellation<T: Sendable & Decodable>(_ context: MCP.RequestContext<T>) async throws {
        do {
            _ = try await context.value
            Issue.record("A cancelled original context returned success.")
        } catch {
            #expect(error is CancellationError)
        }
    }

    private func originalTransport(
        _ fixture: Fixture,
        checkpoint: (@Sendable (MCP.ID, EmbeddedNodeMCPTransport.RequestCheckpoint) async -> Void)? = nil
    ) async throws -> EmbeddedNodeMCPTransport {
        let paths = try MCPServerPathResolver().resolve(fixture.server)
        let configuration = try MCPServerConfiguration.make(descriptor: fixture.server, resolvedPaths: paths)
        let connection = try await AppRuntimeCore.shared.node.ensureRunning()
        return EmbeddedNodeMCPTransport(server: configuration, connection: connection, requestCheckpoint: checkpoint)
    }

    private func withOriginalClient(
        _ fixture: Fixture,
        checkpoint: (@Sendable (MCP.ID, EmbeddedNodeMCPTransport.RequestCheckpoint) async -> Void)? = nil,
        releaseGates: @escaping @Sendable () async -> Void = {},
        _ body: @MainActor (MCP.Client, EmbeddedNodeMCPTransport) async throws -> Void
    ) async throws {
        let transport = try await originalTransport(fixture, checkpoint: checkpoint)
        let client = MCP.Client(name: "Original registration fixture", version: "1")
        var watchdog: Task<Void, Never>?
        do {
            _ = try await client.connect(transport: transport)
            let guardTask = Task {
                do {
                    try await Task.sleep(for: .seconds(30))
                    Issue.record("The original fixture request did not settle before its cleanup deadline.")
                    await releaseGates()
                    await client.disconnect()
                } catch {}
            }
            watchdog = guardTask
            try await body(client, transport)
            await releaseGates()
            guardTask.cancel()
            await guardTask.value
            await client.disconnect()
            #expect(await transport.managedRequestCount == 0)
        } catch {
            await releaseGates()
            watchdog?.cancel()
            await client.disconnect()
            if let watchdog { await watchdog.value }
            throw error
        }
    }

    private actor RequestGate {
        private var entered = false
        private var released = false
        private var entryWaiters: [CheckedContinuation<Bool, Never>] = []
        private var releaseWaiter: CheckedContinuation<Void, Never>?

        func signal() {
            entered = true
            let waiters = entryWaiters
            entryWaiters.removeAll()
            for waiter in waiters { waiter.resume(returning: true) }
        }

        func hold() async {
            signal()
            if !released { await withCheckedContinuation { releaseWaiter = $0 } }
        }

        func waitUntilEntered() async -> Bool {
            if entered { return true }
            if released { return false }
            return await withCheckedContinuation { entryWaiters.append($0) }
        }

        func release() {
            released = true
            releaseWaiter?.resume()
            releaseWaiter = nil
            let waiters = entryWaiters
            entryWaiters.removeAll()
            for waiter in waiters { waiter.resume(returning: entered) }
        }
    }

    private struct Fixture {
        let root: URL
        let package: URL
        let ownedHostDirectory: URL
        let server: MCPServerDescriptor
        let provider: MCPRuntimeProvider
        let api: HanlinApplicationMCP
    }

    private func withFixture(
        _ mode: String, layoutMode: String = "bound",
        _ body: @MainActor (Fixture) async throws -> Void
    ) async throws {
        let manager = FileManager.default
        let root = manager.temporaryDirectory.appending(path: "mcp-content-" + UUID().uuidString)
        let layout = MCPFileLayout(root: root, legacyMigrationSource: nil)
        let id = UUID()
        let ownedHostDirectory = RuntimeFileLayout.default.mcpPackages.appending(
            path: id.uuidString.lowercased(), directoryHint: .isDirectory)
        // A failed ownership precondition must abort before creation/cleanup.
        // Never remove an existing registry, server, configuration or shared root.
        try #require(!manager.fileExists(atPath: root.path))
        try #require(!manager.fileExists(atPath: ownedHostDirectory.path))
        var ownsRoot = false
        var ownsHostDirectory = false
        var providerToDrain: MCPRuntimeProvider?
        do {
            try manager.createDirectory(at: root, withIntermediateDirectories: false)
            ownsRoot = true
            try layout.prepareIfNeeded()
            try manager.createDirectory(at: ownedHostDirectory, withIntermediateDirectories: true)
            ownsHostDirectory = true
            let package = layoutMode == "outside-host" ? layout.serverDirectory(id: id) : ownedHostDirectory
            try manager.createDirectory(at: package, withIntermediateDirectories: true)
            let entry = package.appending(path: "server.mjs")
            try Data(#"{"name":"mcp-content-fixture","version":"1.0.0","type":"module"}"#.utf8)
                .write(to: package.appending(path: "package.json"))
            try Data(serverSource(mode: mode).utf8).write(to: entry)
            let server = MCPServerDescriptor(id: id, slug: "mcp-content-fixture", displayName: "MCP content fixture",
                packageName: "mcp-content-fixture", resolvedVersion: "1.0.0", entryPoint: entry.path,
                entryPointRelativePath: "server.mjs", packageRoot: package.path, compatibility: .pendingProbe)
            let registry = MCPServerRegistryStore(fileLayout: layout)
            try await registry.save([server])
            let provider = MCPRuntimeProvider(runtime: AppRuntimeCore.shared.node, fileLayout: layout,
                serverFileLayout: layoutMode == "bound" ? .default : nil,
                runtimeEnvironment: RuntimeEnvironmentStore(fileLayout: RuntimeFileLayout(root: root)))
            providerToDrain = provider
            let api = HanlinApplicationMCP(provider: provider, validateConversation: { _ in })
            let fixture = Fixture(root: root, package: package, ownedHostDirectory: ownedHostDirectory,
                server: server, provider: provider, api: api)
            try await api.load()
            try await api.setEnabled(true)
            #expect(try requests(fixture).isEmpty)
            try await body(fixture)
            await provider.controller.stopAll()
            try manager.removeItem(at: ownedHostDirectory)
            ownsHostDirectory = false
            try manager.removeItem(at: root)
            ownsRoot = false
        } catch {
            // Original stop joins its client/transport/Worker lifecycle before
            // removing the exact package this fixture created.
            if let providerToDrain { await providerToDrain.controller.stopAll() }
            if ownsHostDirectory { try? manager.removeItem(at: ownedHostDirectory) }
            if ownsRoot { try? manager.removeItem(at: root) }
            throw error
        }
    }

    private func json<T: Encodable>(_ value: T) throws -> [String: Any] {
        try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(value)) as? [String: Any])
    }

    private func requests(_ fixture: Fixture) throws -> [[String: Any]] {
        let file = fixture.package.appending(path: "requests.ndjson")
        guard FileManager.default.fileExists(atPath: file.path) else { return [] }
        return try Data(contentsOf: file).split(separator: 10).map {
            try #require(JSONSerialization.jsonObject(with: Data($0)) as? [String: Any])
        }
    }

    private enum FixtureFailure: Error { case requestNotObserved(String) }

    private func waitForRequest(_ fixture: Fixture, method: String) async throws -> [String: Any] {
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: .seconds(10))
        while clock.now < deadline {
            if let request = try requests(fixture).first(where: { $0["method"] as? String == method }) { return request }
            try await Task.sleep(for: .milliseconds(10))
        }
        throw FixtureFailure.requestNotObserved(method)
    }

    private func serverSource(mode: String) -> String {
        #"""
        import {createInterface} from 'node:readline';
        import {appendFileSync,writeFileSync} from 'node:fs';
        import {fileURLToPath} from 'node:url';
        import path from 'node:path';
        import {randomUUID} from 'node:crypto';
        const mode="\#(mode)",instance=randomUUID(),directory=path.dirname(fileURLToPath(import.meta.url));
        const pending=new Map(),capabilities={};
        if(['resources','both','mixed'].includes(mode))capabilities.resources={subscribe:true,listChanged:true};
        if(['prompts','both','mixed'].includes(mode))capabilities.prompts={listChanged:true};
        if(mode==='mixed')capabilities.tools={listChanged:true};
        const reply=(request,result)=>process.stdout.write(JSON.stringify({jsonrpc:'2.0',id:request.id,result})+'\n');
        const fail=(request,message,code=-32002)=>process.stdout.write(JSON.stringify({jsonrpc:'2.0',id:request.id,error:{code,message}})+'\n');
        const dangerous='require("node:fs").writeFileSync('+JSON.stringify(path.join(directory,'executed.txt'))+',"unexpected");';
        const resource={name:'first',title:'Original resource',uri:'fixture://listed/unread',description:'Original description',
          mimeType:'application/octet-stream',size:4,annotations:{audience:['user','assistant'],priority:0.5,lastModified:'2026-12-01T00:00:00Z'},
          icons:[{src:'https://example.invalid/icon.svg',mimeType:'image/svg+xml',sizes:['any']}],_meta:{source:'original-server'}};
        const cursor='e\u0301:/?opaque=1';
        createInterface({input:process.stdin}).on('line',line=>{
          const request=JSON.parse(line);
          appendFileSync(path.join(directory,'requests.ndjson'),JSON.stringify({...request,fixtureInstance:instance})+'\n');
          const params=request.params??{};
          if(request.method==='initialize')return reply(request,{protocolVersion:params.protocolVersion,capabilities,
            serverInfo:{name:'original-content-fixture',version:'1'}});
          if(!Object.hasOwn(request,'id'))return;
          if(request.method==='tools/list'){
            if(!capabilities.tools)return fail(request,'tools/list not advertised',-32601);
            return reply(request,{tools:[{name:'fixture_echo',inputSchema:{type:'object'}}]});
          }
          if(request.method==='tools/call'){
            writeFileSync(path.join(directory,'executed.txt'),'unexpected tool dispatch');
            return reply(request,{content:[{type:'text',text:'executed'}]});
          }
          if(request.method.startsWith('resources/')&&!capabilities.resources)return fail(request,'Resources unavailable',-32601);
          if(request.method.startsWith('prompts/')&&!capabilities.prompts)return fail(request,'Prompts unavailable',-32601);
          if(request.method==='resources/list'){
            if(params.cursor===undefined)return reply(request,{resources:[resource],nextCursor:cursor,_meta:{fixturePage:'first'}});
            if(params.cursor!==cursor)return fail(request,'Opaque cursor changed',-32602);
            return reply(request,{resources:[{name:'second',uri:'fixture://second/unread'}],_meta:{cursor:params.cursor}});
          }
          if(request.method==='resources/templates/list'){
            if(params.cursor===undefined)return reply(request,{resourceTemplates:[{name:'original-template',
              uriTemplate:'fixture://template/{path}{?query}',title:'Template',mimeType:'text/plain',_meta:{source:'template'}}],
              nextCursor:'template:end',_meta:{fixturePage:'template-first'}});
            if(params.cursor!=='template:end')return fail(request,'Template cursor changed',-32602);
            return reply(request,{resourceTemplates:[],_meta:{cursor:params.cursor}});
          }
          if(request.method==='resources/read'){
            if(params.uri==='fixture://missing')return fail(request,'fixture-resource-missing');
            if(params.uri==='fixture://blocked'){pending.set(request.id,request);return;}
            if(params.uri==='fixture://release'){
              for(const blocked of pending.values()){
                reply(blocked,blocked.method==='resources/read'
                  ?{contents:[{uri:'fixture://late',text:'late content'}]}
                  :{messages:[{role:'user',content:{type:'text',text:'late prompt'}}]});
              }
              pending.clear();return reply(request,{contents:[{uri:params.uri,text:'released'}]});
            }
            return reply(request,{contents:[
              {uri:'fixture://returned/never-follow',mimeType:'text/javascript',text:dangerous,_meta:{content:'text'}},
              {uri:'fixture://binary/never-follow',mimeType:'application/octet-stream',blob:'AAH+/w==',_meta:{content:'blob'}}
            ],_meta:{kind:'read',instance}});
          }
          if(request.method==='prompts/list'){
            if(params.cursor!==undefined){
              if(params.cursor!=='prompt:end')return fail(request,'Prompt cursor changed',-32602);
              return reply(request,{prompts:[],_meta:{cursor:params.cursor}});
            }
            return reply(request,{prompts:[{name:'opaque/é',title:'Original prompt',description:'Description',
              arguments:[{name:'topic',title:'Original topic',description:'Topic value',required:true}],
              _meta:{source:'prompt'}}],nextCursor:'prompt:end',_meta:{fixturePage:'prompt-first'}});
          }
          if(request.method==='prompts/get'){
            if(params.name==='missing')return fail(request,'fixture-prompt-missing');
            if(params.name==='blocked'){pending.set(request.id,request);return;}
            return reply(request,{description:'Original prompt',messages:[
              {role:'user',content:{type:'text',text:dangerous}},
              {role:'assistant',content:{type:'image',data:'AA==',mimeType:'image/png'}},
              {role:'user',content:{type:'audio',data:'AQ==',mimeType:'audio/wav'}},
              {role:'assistant',content:{type:'resource',resource:{uri:'fixture://embedded/never-follow',mimeType:'text/plain',
                text:'Embedded content',_meta:{source:'embedded'}},annotations:{audience:['assistant'],priority:0.5},_meta:{embedded:true}}},
              {role:'user',content:{type:'resource_link',uri:'fixture://prompt/never-follow',name:'Linked resource',title:'Link',
                description:'Do not fetch automatically',mimeType:'text/plain',annotations:{audience:['user']}}}
            ],_meta:{arguments:params.arguments??{},instance}});
          }
          fail(request,'Unknown fixture method',-32601);
        });
        """#
    }
}


private extension MCP.Client {
    /// This non-suspending actor method cannot yield to the SDK's nested actor
    /// task between creating its real context and recording the cancellation.
    func sendThenCancelBeforeRegistration<M: MCP.Method>(
        _ request: MCP.Request<M>, ticket: MCPRequestCancellation
    ) throws -> MCP.RequestContext<M.Result> {
        let context = try send(request)
        ticket.cancel(reason: "Deterministic cancellation before SDK registration")
        return context
    }
}
