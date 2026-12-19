import Foundation

/// Short, in-memory mono PCM for the original chat player's WAV adapter.
/// The limit applies across callbacks, before any allocation or sample copy.
struct HanlinSpeechPlaybackPCM {
    enum Failure: Error { case format, size, empty }
    private(set) var rate = 0
    private(set) var bytes = Data()
    private var isFloat: Bool?

    private mutating func validate(count: Int, sampleRate: Double, floating: Bool) throws {
        guard let hz = Int(exactly: sampleRate), (8_000...48_000).contains(hz),
              rate == 0 || (rate == hz && isFloat == floating) else { throw Failure.format }
        guard count > 0, count <= hz * 30 - bytes.count / 2 else { throw Failure.size }
        rate = hz
        isFloat = floating
    }

    mutating func append(_ samples: UnsafeBufferPointer<Int16>, rate: Double) throws {
        try validate(count: samples.count, sampleRate: rate, floating: false)
        // Apple platforms are little endian, as required by makeWavFile.
        bytes.append(contentsOf: UnsafeRawBufferPointer(samples))
    }

    mutating func append(_ samples: UnsafeBufferPointer<Float>, rate: Double) throws {
        try validate(count: samples.count, sampleRate: rate, floating: true)
        for sample in samples {
            guard sample.isFinite else { throw Failure.format }
            let value = Int16((min(1, max(-1, sample)) * 32767).rounded())
            bytes.append(UInt8(truncatingIfNeeded: value))
            bytes.append(UInt8(truncatingIfNeeded: value >> 8))
        }
    }

    func result() throws -> (bytes: Data, sampleRate: Int) {
        guard !bytes.isEmpty else { throw Failure.empty }
        return (bytes, rate)
    }
}
