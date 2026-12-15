import Foundation
import Testing
@testable import AI_Hanlin

struct HanlinArtifactTextPreviewTests {
    @Test func preservesContentAndOnlyDefersIncompleteScalars() {
        let prefix = "\u{FEFF}שלום "
        for scalar in "ש€🌍".unicodeScalars {
            let bytes = Array(String(scalar).utf8)
            for length in 1..<bytes.count {
                let slice = Data([0] + Array(prefix.utf8) + bytes.prefix(length)).dropFirst()
                #expect(HanlinArtifactTextPreview.decode(slice, hasMore: true)?.utf8.elementsEqual((prefix + "…").utf8) == true)
                #expect(HanlinArtifactTextPreview.decode(slice, hasMore: false) == nil)
            }
        }
        #expect(HanlinArtifactTextPreview.decode(Data(prefix.utf8), hasMore: false) == prefix)
        #expect(HanlinArtifactTextPreview.decode(Data(prefix.utf8), hasMore: true) == prefix + "…")
    }

    @Test func malformedContentIsNotSilentlyTruncated() {
        let malformed: [[UInt8]] = [[0xFF], [0x80], [0xC0], [0xE0, 0x80], [0xED, 0xA0],
                                    [0xF0, 0x80], [0xF4, 0x90], [0xFF, 0xC2]]
        for suffix in malformed {
            #expect(HanlinArtifactTextPreview.decode(Data([65] + suffix), hasMore: true) == nil)
        }
    }
}
