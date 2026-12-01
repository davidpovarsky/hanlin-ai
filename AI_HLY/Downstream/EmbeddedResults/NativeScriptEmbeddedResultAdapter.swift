import Foundation
import HanlinMiniAppCore
import HanlinNativeScriptCoreSupport
import HanlinNativeScriptRuntime
import HanlinPlatformContracts
import HanlinScriptContracts
import SwiftUI
import UIKit

private struct UIViewControllerHostView: UIViewControllerRepresentable {
    let controller: UIViewController

    func makeUIViewController(context: Context) -> UIViewController {
        controller
    }

    func updateUIViewController(_ uiViewController: UIViewController, context: Context) {}
}

@MainActor
public enum NativeScriptEmbeddedResultAdapter {
    public static func resolve(
        packageID: HanlinPackageID,
        handler: String,
        payload: HanlinEmbeddedResultPayload?,
        agentWorkspaceAccess: HanlinAgentWorkspaceAccess? = nil
    ) -> (any HanlinEmbeddedResultSession)? {
        let platform = HanlinScriptingPlatform.shared
        guard let original = HanlinEmbeddedResultResolver.installedSelection(packageID: packageID,
            handler: handler, payload: payload, runtime: .hanlinNativeScript) else { return nil }
        let package = original.package

        let sessionID = UUID().uuidString.lowercased()
        var ownedSession: HanlinNativeScriptSession?
        do {
            let entrypointURL = original.entrypointURL
            let adapter = NativeScriptHostServicesAdapter(
                appID: package.appID,
                installedPackageID: package.record.installedPackageID,
                grantedCapabilities: Set(package.grantedCapabilities.map(\.rawValue)),
                sessionID: sessionID,
                assistantServiceFactory: platform.assistantServiceFactory,
                agentWorkspaceAccess: agentWorkspaceAccess
            )
            // Own only this renderer's environment keys. Explicit empty values
            // prevent a missing field from inheriting another session's payload.
            let env: [String: String] = [
                "HANLIN_APP_ID": package.appID.rawValue,
                "HANLIN_EMBEDDED": "1",
                "HANLIN_HANDLER": handler,
                "HANLIN_RESULT_REF": payload?.resultReference ?? "",
                "HANLIN_PAYLOAD": try payloadJSON(payload?.payload ?? .null)
            ]

            let session = try HanlinNativeScriptSession(
                applicationRoot: entrypointURL.deletingLastPathComponent(),
                environment: env,
                sessionID: sessionID
            )

            ownedSession = session
            HanlinNativeServicesBridge.register(adapter, forSessionID: sessionID)
            try session.start()

            let wrapper = UIViewControllerHostView(controller: session.containerController)

            return AnyEmbeddedResultSession(
                sessionID: UUID(uuidString: sessionID) ?? UUID(),
                engine: .nativeScript,
                appID: package.appID,
                rootView: AnyView(wrapper),
                onTearDown: {
                    HanlinNativeServicesBridge.unregisterProvider(forSessionID: sessionID)
                    session.shutdown()
                }
            )
        } catch {
            // Release JS handler blocks before a partially started VM closes.
            HanlinNativeServicesBridge.unregisterProvider(forSessionID: sessionID)
            ownedSession?.shutdown()
            return nil
        }
    }

    static func payloadJSON(_ value: HanlinValue) throws -> String {
        let bytes = try value.jsonValue(destination: .javaScriptBinary64).canonicalJSONData(limits: .unbounded)
        return String(decoding: bytes, as: UTF8.self)
    }
}
