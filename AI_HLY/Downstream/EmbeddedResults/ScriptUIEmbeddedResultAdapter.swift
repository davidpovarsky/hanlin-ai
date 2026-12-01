import Foundation
import HanlinMiniAppCore
import HanlinPlatformContracts
import HanlinScriptUI
import SwiftUI

@MainActor
public enum ScriptUIEmbeddedResultAdapter {
    public static func resolve(
        packageID: HanlinPackageID,
        handler: String,
        payload: HanlinEmbeddedResultPayload?
    ) -> (any HanlinEmbeddedResultSession)? {
        guard let original = HanlinEmbeddedResultResolver.installedSelection(packageID: packageID,
            handler: handler, payload: payload, runtime: .scriptingJSC) else { return nil }
        let package = original.package, entrypoint = original.entrypoint
        let artifactRoot = original.artifactRoot, compiledURL = original.entrypointURL
        guard FileManager.default.fileExists(atPath: compiledURL.path(percentEncoded: false)),
              let program = try? String(contentsOf: compiledURL, encoding: .utf8) else {
            return nil
        }

        do {
            let payloadJSON: String = {
                if let payload = payload?.payload {
                    if let data = try? payload.canonicalJSONData(),
                       let str = String(data: data, encoding: .utf8) {
                        return str
                    }
                    switch payload {
                    case .string(let s): return s
                    case .integer(let i): return "\(i)"
                    case .number(let n): return "\(n)"
                    case .bool(let b): return "\(b)"
                    default: return "{}"
                    }
                }
                return "{}"
            }()

            // Real ScriptUI application session with independent lifecycle (never overwrites activeApplicationModel)
            let session = try HanlinScriptingApplicationSession(
                installedPackageID: package.record.installedPackageID,
                canonicalAppID: package.appID,
                program: program,
                filename: entrypoint.sourcePath,
                entrypointContext: .embeddedResult(
                    handler: handler,
                    payloadJSON: payloadJSON,
                    resultReference: payload?.resultReference,
                    ownerID: packageID.rawValue
                ),
                storageAllowed: true,
                filesAllowed: true,
                packageSourceDirectory: artifactRoot.appending(path: "source", directoryHint: .isDirectory)
            )

            let view = HanlinScriptUIView(model: session.model)

            return AnyEmbeddedResultSession(
                engine: .scriptingJSC,
                appID: package.appID,
                rootView: AnyView(view),
                onTearDown: {
                    session.dispose()
                }
            )
        } catch {
            return nil
        }
    }
}
