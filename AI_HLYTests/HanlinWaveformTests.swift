import Testing
@testable import AI_Hanlin

struct HanlinWaveformTests {
    /// Opening a chat with an expanded voice message this short trapped on an inverted range.
    @Test(arguments: [0, 1, 10, 63, 64, 65, 1_000])
    func everyClipLengthGivesOnePeakPerBar(frameCount: Int) {
        let frames = [Float](repeating: -0.5, count: frameCount)
        let peaks = frames.withUnsafeBufferPointer { HanlinWaveform.peaks($0, bars: 64) }
        #expect(peaks.count == 64)
        #expect(peaks.filter { $0 == 0.5 }.count == min(frameCount, 64))
    }
}
