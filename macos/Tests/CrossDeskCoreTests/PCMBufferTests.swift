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

    @Test("Adaptive clock drift compensation prevents long-session underruns when Mac consumes faster")
    func adaptiveDriftPreventsUnderrunWhenConsumerFaster() {
        let buf = PCMBuffer()
        buf.settings(2, 50.0, 0.0, bufferMS: 48, boost: 6.0, rightCompDB: 0.0, muted: false)
        // Prime to 48 ms (2304 frames)
        buf.send(makeStereoPCM(frames: 2304, left: 8000, right: 8000), now: 1.0)

        // Simulate 15 minutes (~84,000 callbacks at 512 frames = 10.67 ms each) where Windows sends
        // ~150 ppm slower than Mac consumes (every 13th callback sends 1 frame less -> ~150 ppm slow).
        var t = 1.0
        let packet512 = makeStereoPCM(frames: 512, left: 8000, right: 8000)
        let packet511 = makeStereoPCM(frames: 511, left: 8000, right: 8000)
        for stepIdx in 0..<20_000 {
            t += 512.0 / 48000.0
            buf.send(stepIdx % 13 == 0 ? packet511 : packet512, now: t)
            let out = buf.renderFrames(frameCount: 512, order: [0, 1, 2, 3], now: t)
            #expect(abs(out[0][0]) > 0.05)
            #expect(abs(out[2][0]) > 0.05)
        }

        #expect(buf.underrunCount == 0)
        #expect(buf.bufferedFrames > 900 && buf.bufferedFrames < 3600)
    }

    @Test("Adaptive clock drift compensation prevents overflow when Windows produces faster")
    func adaptiveDriftPreventsOverflowWhenProducerFaster() {
        let buf = PCMBuffer()
        buf.settings(2, 50.0, 0.0, bufferMS: 48, boost: 6.0, rightCompDB: 0.0, muted: false)
        buf.send(makeStereoPCM(frames: 2304, left: 8000, right: 8000), now: 1.0)

        // Simulate producer ~150 ppm faster than consumer over ~20,000 callbacks (~3.5 minutes)
        var t = 1.0
        let packet512 = makeStereoPCM(frames: 512, left: 8000, right: 8000)
        let packet513 = makeStereoPCM(frames: 513, left: 8000, right: 8000)
        for stepIdx in 0..<20_000 {
            t += 512.0 / 48000.0
            buf.send(stepIdx % 13 == 0 ? packet513 : packet512, now: t)
            _ = buf.renderFrames(frameCount: 512, order: [0, 1, 2, 3], now: t)
        }

        #expect(buf.underrunCount == 0)
        #expect(buf.bufferedFrames > 1400 && buf.bufferedFrames < 3600)
    }

    @Test("Genuine underrun applies fade-out and anti-oscillation fade-in recovery")
    func underrunAppliesSmoothFadeAndRecoversCleanly() {
        let buf = PCMBuffer()
        buf.settings(2, 100.0, 0.0, bufferMS: 24, boost: 0.0, rightCompDB: 0.0, muted: false)
        buf.send(makeStereoPCM(frames: 1200, left: 16384, right: 16384), now: 10.0)

        // Render two full callbacks (1024 frames) -> 176 frames remain
        _ = buf.renderFrames(frameCount: 512, order: [0, 1, 2, 3], now: 10.02)
        _ = buf.renderFrames(frameCount: 512, order: [0, 1, 2, 3], now: 10.03)

        // Third callback starves after 176 frames -> should fade out to ~0 at sample 175
        let starved = buf.renderFrames(frameCount: 512, order: [0, 1, 2, 3], now: 10.04)
        #expect(buf.underrunCount == 1)
        #expect(abs(starved[0][0] - 0.5) < 0.01)
        #expect(abs(starved[0][175]) < 0.01)
        #expect(starved[0][200] == 0.0)

        // A single small packet (256 frames) must NOT wake immediately even after long pause
        buf.send(makeStereoPCM(frames: 256, left: 16384, right: 16384), now: 10.50)
        let stillWaiting = buf.renderFrames(frameCount: 512, order: [0, 1, 2, 3], now: 10.60)
        #expect(stillWaiting[0][0] == 0.0)
        #expect(buf.underrunCount == 1)

        // Refill to target -> resumes smoothly with fade-in on first sample
        buf.send(makeStereoPCM(frames: 1024, left: 16384, right: 16384), now: 10.62)
        let resumed = buf.renderFrames(frameCount: 512, order: [0, 1, 2, 3], now: 10.63)
        #expect(resumed[0][0] > 0.0 && resumed[0][0] < 0.05)
        #expect(abs(resumed[0][200] - 0.5) < 0.01)
    }
}
