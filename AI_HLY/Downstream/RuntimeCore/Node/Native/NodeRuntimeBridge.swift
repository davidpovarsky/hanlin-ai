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
        // HanlinNodeStartAddressSpaceUnavailable in NodeRunner.h.
        guard result != -4 else {
            throw MCPError.runtimeUnavailable(
                "This app does not have enough address space to start embedded Node. The host app needs the com.apple.developer.kernel.extended-virtual-addressing entitlement."
            )
        }
        guard result == 0 else {
            throw MCPError.runtimeUnavailable(
                result == 1
                    ? "Embedded Node has already been started in this process; a second launch is not supported."
                    : "NodeMobile rejected launch arguments (\(result))."
            )
        }
    }
}
