#if os(iOS)
import AI_Hanlin
import UIKit

extension AppOpeningArt {
    /// The wave is drawn from right to left and two stars light up above it. A greeting stands in the name's place.
    static var navon: Self {
        .init(name: greeting(), ink: .init { $0.userInterfaceStyle == .dark ? .init(opening: 0xd6e8f7) : .init(opening: 0x1d4d74) },
              launch: .systemBackground, paper: [.systemBackground, .systemBackground], seconds: 0.85) { canvas in
            canvas.group(clip: { t in
                .box(470 - 430 * openingEase(openingPart(t, 0, 0.5)), 0, 440, 512)
            }) { wave in
                wave.fill(.svg("M60 320Q50 291 84 291C170 293 190 188 262 188C330 188 370 291 428 291Q461 291 455 314C448 345 415 360 386 360C340 360 325 303 288 303C245 303 225 380 170 380C120 380 70 350 60 320Z"),
                          .gradient([.init(opening: 0x2a84c4), .init(opening: 0x5fa9e8)], from: .init(x: 55, y: 0), to: .init(x: 458, y: 0))) {
                    .at(y: 40 * (1 - openingEase(openingPart($0, 0, 0.5))))
                }
            }
            for (x, y, r, from) in [(402.0, 208.0, 46.0, 0.42), (341, 141, 28, 0.55)] {
                let c = r * 0.14
                canvas.fill(.svg("M\(x) \(y - r)Q\(x + c) \(y - c) \(x + r) \(y)Q\(x + c) \(y + c) \(x) \(y + r)Q\(x - c) \(y + c) \(x - r) \(y)Q\(x - c) \(y - c) \(x) \(y - r)Z"),
                            .colour(.init(opening: 0x5fa9e8)), around: .init(x: x, y: y)) { t in
                    let p = openingSpring(openingPart(t, from, from + 0.3))
                    return .at(scale: p, turn: 90 * (1 - p))
                }
            }
        }
    }

    static func greeting(_ date: Date = .init(), calendar: Calendar = .current) -> String {
        switch calendar.component(.hour, from: date) {
        case 5..<12: text(hebrew: "בוקר טוב", other: "Good morning")
        case 12..<17: text(hebrew: "צהריים טובים", other: "Good afternoon")
        case 17..<22: text(hebrew: "ערב טוב", other: "Good evening")
        default: text(hebrew: "לילה טוב", other: "Good night")
        }
    }
}

/// The delegate belongs to the package; only the app itself has an opening.
extension HanlinNotificationApplicationDelegate {
    @objc(application:configurationForConnectingSceneSession:options:)
    public func application(_ application: UIApplication, configurationForConnecting session: UISceneSession,
                     options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        AppOpening.shared.connect(session, options)
    }
}
#endif
