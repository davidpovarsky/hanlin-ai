#if os(iOS)
import UIKit

extension AppOpeningArt {
    /// The four tiles come into place one after another, from the right.
    static var miniApps: Self {
        .init(name: text(hebrew: "תוספים", other: "MiniApps"), launch: .init(opening: 0xd43297),
              paper: [.init(opening: 0xff4fbe), .init(opening: 0xa8146f)], seconds: 0.7,
              message: text(hebrew: "מכין את האחסון…", other: "Preparing app storage…")) { canvas in
            for (index, tile) in [(270.0, 95.0), (95, 95), (270, 271), (95, 271)].enumerated() {
                let late = Double(index) * 0.1
                canvas.fill(.box(tile.0, tile.1, 147, 149, 32),
                            .gradient([.white, .init(opening: 0xf7cdea)], from: .init(x: 0, y: tile.1), to: .init(x: 0, y: tile.1 + 149)),
                            around: .init(x: tile.0 + 73.5, y: tile.1 + 74.5)) { t in
                    let p = openingSpring(openingPart(t, late, late + 0.36))
                    return .at(y: -90 * (1 - p), scale: 0.6 + 0.4 * p, opacity: min(1, p * 2))
                }
            }
        }
    }
}

extension HanlinNotificationApplicationDelegate {
    @objc(application:configurationForConnectingSceneSession:options:)
    public func application(_ application: UIApplication, configurationForConnecting session: UISceneSession,
                     options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        AppOpening.shared.connect(session, options)
    }
}
#endif
