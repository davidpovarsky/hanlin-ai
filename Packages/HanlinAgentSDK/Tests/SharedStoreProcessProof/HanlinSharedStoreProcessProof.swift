import Foundation
import HanlinHostContracts
import HanlinPersistenceAdapters
#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

/// Executed as distinct OS processes by the native tests. Every mutation uses the actual
/// public store; the parent may kill this process while SQLite holds its write transaction.
@main
enum HanlinSharedStoreProcessProof {
    static func main() async {
        do { try await run() }
        catch {
            FileHandle.standardError.write(Data("PROCESS_PROOF_ERROR \(error)\n".utf8))
            exit(1)
        }
    }
    static func stableID(_ worker: Int, _ index: Int, operation: Bool = false) throws -> UUID {
        let value = String(format: "%08x-0000-4000-8000-%04x%08x", operation ? 1 : 0, worker, index)
        guard let id = UUID(uuidString: value) else { throw HanlinHostError.invalidArguments }
        return id
    }
    static func run() async throws {
        let args = Array(CommandLine.arguments.dropFirst())
        guard args.count >= 5, let id = UUID(uuidString: args[2]), let worker = Int(args[3]),
              let count = Int(args[4]), (1...1000).contains(count), (0...65535).contains(worker) else {
            throw HanlinHostError.invalidArguments
        }
        let namespace = try HanlinConversationNamespace(app: "otzaria", account: "account", workspace: "workspace", space: "space")
        let context = HanlinHostContext(namespace: namespace, sceneID: UUID(), generation: UUID())
        let access = try HanlinSharedConversationAccess(verifiedContext: context, isTemporary: false, isPrivate: false)
        let store = try HanlinSQLiteConversationStore(directory: URL(fileURLWithPath: args[1]), access: access)
        switch args[0] {
        case "writer":
            for index in 0..<count {
                let message = HanlinSharedConversationMessage(id: try stableID(worker, index), namespace: namespace,
                    role: .user, createdAt: Date(timeIntervalSince1970: Double(1_700_000_000 + index)),
                    text: "worker-\(worker)-\(index)")
                let operation = try stableID(worker, index, operation: true)
                var saved = false
                for _ in 0..<100 {
                    guard let summary = try await store.conversation(id) else { throw HanlinHostError.invalidRecord }
                    do {
                        _ = try await store.appendMessages([message], to: id, replacing: summary.revision,
                            operationID: operation, joinMembership: false)
                        saved = true
                        break
                    } catch HanlinHostError.storeConflict { try await Task.sleep(for: .milliseconds(5)) }
                }
                guard saved else { throw HanlinHostError.storeConflict }
            }
            print("WRITER_PASS \(worker) \(count)")
        case "crash":
            guard args.count == 6, count <= 200 else { throw HanlinHostError.invalidArguments }
            guard let summary = try await store.conversation(id) else { throw HanlinHostError.invalidRecord }
            let large = String(repeating: "x", count: 128 * 1_024)
            let messages = try (0..<count).map { index in
                HanlinSharedConversationMessage(id: try stableID(worker, index), namespace: namespace,
                    role: .assistant, createdAt: Date(timeIntervalSince1970: Double(1_700_000_000 + index)),
                    text: large + String(index))
            }
            try Data("READY".utf8).write(to: URL(fileURLWithPath: args[5]), options: .atomic)
            _ = try await store.appendMessages(messages, to: id, replacing: summary.revision,
                operationID: try stableID(worker, count, operation: true), joinMembership: false)
            print("CRASH_TRANSACTION_COMMITTED")
        default: throw HanlinHostError.invalidArguments
        }
    }
}
