#if canImport(SwiftUI)
import SwiftUI
import Foundation
import XCTest
import HanlinChatUI

final class HanlinResponseMotionTests: XCTestCase {
    func testIndependentChoicesAndUnchangedDefault() throws {
        XCTAssertEqual(HanlinResponseMotion.original.thinking, .original)
        XCTAssertEqual(HanlinResponseMotion.original.streaming, .original)
        var motion = HanlinResponseMotion()
        motion.thinking = .dotOrb
        XCTAssertEqual(motion.streaming, .original)
        motion.streaming = .wordReveal
        XCTAssertEqual(motion.thinking, .dotOrb)
        motion.thinking = .original
        XCTAssertEqual(motion.streaming, .wordReveal)
        let data = try JSONEncoder().encode(motion)
        XCTAssertEqual(try JSONDecoder().decode(HanlinResponseMotion.self, from: data), motion)
    }

    func testExclusiveToolbarPlacementAndSavedPreferences() throws {
        XCTAssertEqual(HanlinThinkingAnimation.allCases.count, 3)
        for mode in HanlinThinkingAnimation.allCases {
            XCTAssertFalse(mode.displaysInlineOrb && mode.displaysToolbarOrb)
            let motion = HanlinResponseMotion(thinking: mode, streaming: .wordReveal)
            XCTAssertEqual(try JSONDecoder().decode(HanlinResponseMotion.self,
                from: JSONEncoder().encode(motion)), motion)
        }
        XCTAssertTrue(HanlinThinkingAnimation.dotOrb.displaysInlineOrb)
        XCTAssertTrue(HanlinThinkingAnimation.toolbarOrb.displaysToolbarOrb)
        XCTAssertEqual(HanlinThinkingAnimation(rawValue: "dotOrb"), .dotOrb)
    }

    func testAllOriginalOrbShapesRemainAvailable() {
        XCTAssertEqual(HanlinOrbPhase.allCases.map(\.rawValue), Array(0...8))
    }
}
#endif
