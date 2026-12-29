import Foundation
import Testing
@testable import CrossDeskCore

@Suite("PCMBuffer")
struct PCMBufferTests {
    private func makeStereoPCM(frames: Int, left: Int16, right: Int16) -> Data {
        var data = Data(capacity: frames * 4)
        var lLE = left.littleEndian
        var rLE = right.littleEndian
        let lBytes = withUnsafeBytes(of: &lLE) { Data($0) }
        let rBytes = withUnsafeBytes(of: &rLE) { Data($0) }
        for _ in 0..<frames {
            data.append(lBytes)
            data.append(rBytes)
        }
        return data
    }

    @Test("Split stereo routes Left to shared speaker and Right to Mac with right boost")
    func splitStereoModeRoutesLeftToSharedAndRightToMacWithBoost() {
        let buf = PCMBuffer()
        buf.settings(2, 50.0, 0.0, bufferMS: 24, boost: 6.0, rightCompDB: 0.0, muted: false)
        buf.send(makeStereoPCM(frames: 1200, left: 16384, right: 8192), now: 10.0)

        let rendered = buf.renderFrames(frameCount: 256, order: [0, 1, 2, 3], now: 10.1)
        #expect(abs(rendered[0][0] - 0.25) < 0.005)
        #expect(abs(rendered[1][0] - 0.25) < 0.005)

        let expectedRight = Float(8192.0 / 32768.0) * 0.5 * Float(pow(10.0, 6.0 / 20.0))
        #expect(abs(rendered[2][0] - expectedRight) < 0.005)
        #expect(abs(rendered[3][0] - expectedRight) < 0.005)

        let peaks = buf.peaks()
        #expect(abs(peaks[0] - 0.25) < 0.005)
        #expect(abs(peaks[2] - expectedRight) < 0.005)
        #expect(buf.peaks() == [0, 0, 0, 0])
    }

    @Test("Pan and dynamic dB compensation apply cleanly")
    func panAndDynamicCompensation() {
        let buf = PCMBuffer()
        buf.settings(2, 50.0, 1.0, bufferMS: 24, boost: 0.0, rightCompDB: 6.0, muted: false)
        buf.send(makeStereoPCM(frames: 1200, left: 16384, right: 8192), now: 1.0)
        let rendered = buf.renderFrames(frameCount: 64, order: [0, 1, 2, 3], now: 1.1)

        #expect(abs(rendered[0][0]) < 0.0001)
        let expectedRight = Float(8192.0 / 32768.0) * 0.5 * Float(pow(10.0, 6.0 / 20.0))
        #expect(abs(rendered[2][0] - expectedRight) < 0.005)
    }

    @Test("Single speaker routing modes and mute drain behavior")
    func singleOutputModesAndMuteDraining() {
        let buf = PCMBuffer()
        buf.settings(0, 100.0, 0.0, bufferMS: 24, boost: 0.0, rightCompDB: 0.0, muted: false)
        buf.send(makeStereoPCM(frames: 1200, left: 16384, right: 8192), now: 2.0)

        let macOnly = buf.renderFrames(frameCount: 100, order: [0, 1, 2, 3], now: 2.1)
        #expect(abs(macOnly[0][0]) < 0.0001)
        #expect(abs(macOnly[1][0]) < 0.0001)
        #expect(abs(macOnly[2][0] - 0.5) < 0.005)
        #expect(abs(macOnly[3][0] - 0.25) < 0.005)

        buf.settings(1, 100.0, 0.0, bufferMS: 24, boost: 0.0, rightCompDB: 0.0, muted: false)
        let sharedOnly = buf.renderFrames(frameCount: 100, order: [0, 1, 2, 3], now: 2.1)
        #expect(abs(sharedOnly[0][0] - 0.5) < 0.005)
        #expect(abs(sharedOnly[1][0] - 0.25) < 0.005)
        #expect(abs(sharedOnly[2][0]) < 0.0001)
        #expect(abs(sharedOnly[3][0]) < 0.0001)

        let beforeMute = buf.bufferedFrames
        buf.settings(1, 100.0, 0.0, bufferMS: 24, boost: 0.0, rightCompDB: 0.0, muted: true)
        let mutedOut = buf.renderFrames(frameCount: 200, order: [0, 1, 2, 3], now: 2.1)
        #expect(mutedOut[0][0] == 0.0)
        #expect(buf.bufferedFrames == beforeMute - 200)
        #expect(buf.peaks() == [0, 0, 0, 0])
    }

    @Test("Overflow guard caps jitter buffer to target latency")
    func overflowGuardCapsJitterBuffer() {
        let buf = PCMBuffer()
        buf.settings(2, 50.0, 0.0, bufferMS: 24)
        buf.send(makeStereoPCM(frames: 7000, left: 1000, right: 1000), now: 5.0)
        #expect(buf.bufferedFrames == 1152)
    }
}
