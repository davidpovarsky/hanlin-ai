import Foundation

@_silgen_name("HanlinNodeStart")
private func HanlinNodeStart(_ argumentsJSON: UnsafePointer<CChar>) -> Int32

@_silgen_name("HanlinNodeDidExit")
private func HanlinNodeDidExit() -> Int32

enum NodeRuntimeBridge {
    static var didExit: Bool { HanlinNodeDidExit() != 0 }

    static func start(arguments: [String]) throws {
        let data = try JSONEncoder().encode(arguments)
        guard let json = String(data: data, encoding: .utf8) else {
            throw MCPError.runtimeUnavailable("Could not encode Node launch arguments.")
        }
        let result = json.withCString(HanlinNodeStart)
        switch result {
        case 0:
            return
        case 1:
            throw MCPError.runtimeUnavailable("Embedded Node has already been started in this process; a second launch is not supported.")
        case 2:
            throw MCPError.runtimeUnavailable("Not enough address space to start embedded Node. The app needs the Extended Virtual Addressing entitlement.")
        default:
            throw MCPError.runtimeUnavailable("NodeMobile rejected launch arguments (\(result)).")
        }
    }
}
