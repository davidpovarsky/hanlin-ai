import SwiftUI

struct MCPServerLogsView: View {
    let server: MCPServerDescriptor?
    @State private var loadedLogs: (serverID: UUID?, text: String, isRuntime: Bool)?
    @State private var activeLoad: (requestID: UUID, serverID: UUID?)?

    var body: some View {
        let currentLogs = loadedLogs?.serverID == server?.id ? loadedLogs : nil
        let text = currentLogs?.text ?? ""
        ScrollView {
            Text(text.isEmpty ? MCPL10n.string("No logs") : text)
                .font(HanlinTypography.caption.monospaced())
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding()
        }
        .navigationTitle(currentLogs?.isRuntime == true
            ? MCPL10n.string("Runtime logs")
            : server?.displayName ?? MCPL10n.string("Runtime logs"))
        .task(id: server?.id) { await load() }
        .toolbar {
            Button(MCPL10n.string("Refresh")) { Task { await load() } }
                .disabled(activeLoad != nil)
        }
    }

    @MainActor
    private func load() async {
        let selectedServer = server
        let selectedID = selectedServer?.id
        if let activeLoad, activeLoad.serverID == selectedID { return }
        let requestID = UUID()
        activeLoad = (requestID, selectedID)
        defer {
            if activeLoad?.requestID == requestID { activeLoad = nil }
        }
        let text: String
        let isRuntime: Bool
        if let server = selectedServer,
           let connection = try? await MCPRuntimeProvider.shared.nodeRuntime.currentConnection(),
           let data = try? await connection.data(path: "/v1/servers/\(server.id.uuidString.lowercased())/logs"),
           let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let lines = object["lines"] as? [String] {
            text = MCPLogRedactor.redact(lines.joined(separator: "\n"))
            isRuntime = false
        } else {
            text = await MCPTraceLogger.shared.contents()
            isRuntime = true
        }
        guard activeLoad?.requestID == requestID else { return }
        loadedLogs = (selectedID, text, isRuntime)
    }
}
