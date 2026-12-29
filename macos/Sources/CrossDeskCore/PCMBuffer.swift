import Foundation
import CoreAudio
import os

/// Real-time safe 48 kHz interleaved 16-bit stereo PCM jitter buffer with:
/// - Split `os_unfair_lock` locks (UI parameter/meter updates never block CoreAudio or network copy)
/// - Bulk `memcpy` ring writes for sub-microsecond lock hold time
/// - Adaptive micro-rate clock-drift compensation (±0.2% linear interpolation) to prevent
///   long-session crystal drift underruns or overflows between Windows and Mac audio clocks
/// - Click-free fade-out / fade-in underrun recovery with anti-oscillation rebuffering
/// - Gain, stereo pan, Mac right-channel boost, dynamic hardware volume dB compensation, and peak metering
public final class PCMBuffer {
    private struct RenderParams {
        var outMode: Int = 0
        var gain: Float = 0.2
        var balance: Float = 0
        var rightGain: Float = 1
        var rightComp: Float = 1
        var muted: Bool = false
    }

    private let ringLock: UnsafeMutablePointer<os_unfair_lock_s>
    private let paramsLock: UnsafeMutablePointer<os_unfair_lock_s>

    private let capacity = 16384 // Power of two (~341 ms at 48 kHz)
    private let mask = 16383
    private var data: [Int16]

    // Protected by ringLock
    private var next = 0
    private var count = 0
    private var active = false
    private var target = 2304
    private var startedAt: TimeInterval = 0
    private var fracPos: Double = 0.0
    private var smoothedFill: Double = 2304.0
    private var recoveringFromUnderrun = false
    private var _underrunCount = 0

    // Protected by paramsLock
    private var pendingParams = RenderParams()
    private var lit: [Float] = [0, 0, 0, 0]

    // Consumer-only cache refreshed via trylock(paramsLock) so UI updates never drop audio
    private var cachedParams = RenderParams()

    public init() {
        self.ringLock = .allocate(capacity: 1)
        self.ringLock.initialize(to: os_unfair_lock_s())
        self.paramsLock = .allocate(capacity: 1)
        self.paramsLock.initialize(to: os_unfair_lock_s())
        self.data = [Int16](repeating: 0, count: 16384 * 2)
    }

    deinit {
        ringLock.deinitialize(count: 1)
        ringLock.deallocate()
        paramsLock.deinitialize(count: 1)
        paramsLock.deallocate()
    }

    public var bufferedFrames: Int {
        os_unfair_lock_lock(ringLock)
        defer { os_unfair_lock_unlock(ringLock) }
        return count
    }

    public var underrunCount: Int {
        os_unfair_lock_lock(ringLock)
        defer { os_unfair_lock_unlock(ringLock) }
        return _underrunCount
    }

    public func settings(
        _ mode: Int,
        _ volume: Double,
        _ pan: Double,
        bufferMS: Int = 48,
        boost: Double = 0,
        rightCompDB: Double = 0,
        muted: Bool = false
    ) {
        let updated = RenderParams(
            outMode: mode,
            gain: Float(max(0, min(100, volume)) / 100.0),
            balance: Float(max(-1.0, min(1.0, pan))),
            rightGain: Float(pow(10.0, boost / 20.0)),
            rightComp: Float(min(64.0, max(0.05, pow(10.0, rightCompDB / 20.0)))),
            muted: muted
        )

        os_unfair_lock_lock(paramsLock)
        pendingParams = updated
        os_unfair_lock_unlock(paramsLock)

        let newTarget = max(48, bufferMS * 48)
        os_unfair_lock_lock(ringLock)
        if target != newTarget {
            target = newTarget
            if count > target {
                next = (next + count - target) & mask
                count = target
            }
            active = false
            fracPos = 0.0
            smoothedFill = Double(target)
        }
        os_unfair_lock_unlock(ringLock)
    }

    public func clear() {
        os_unfair_lock_lock(ringLock)
        active = false
        next = 0
        count = 0
        fracPos = 0.0
        smoothedFill = Double(target)
        recoveringFromUnderrun = false
        os_unfair_lock_unlock(ringLock)

        os_unfair_lock_lock(paramsLock)
        lit = [0, 0, 0, 0]
        os_unfair_lock_unlock(paramsLock)
    }

    public func send(_ input: Data, now: TimeInterval? = nil) {
        let frames = input.count / 4
        guard frames > 0 else { return }
        let timestamp = now ?? ProcessInfo.processInfo.systemUptime

        os_unfair_lock_lock(ringLock)
        defer { os_unfair_lock_unlock(ringLock) }

        if count == 0 {
            startedAt = timestamp
        }

        input.withUnsafeBytes { rawBuf in
            guard let srcBase = rawBuf.baseAddress else { return }

            let framesToCopy: Int
            let srcByteOffset: Int
            if frames >= capacity {
                framesToCopy = capacity
                srcByteOffset = (frames - capacity) * 4
                next = 0
                count = 0
            } else {
                framesToCopy = frames
                srcByteOffset = 0
            }

            let writeStart = (next + count) & mask
            let firstPart = min(framesToCopy, capacity - writeStart)
            let secondPart = framesToCopy - firstPart

            #if _endian(little)
            data.withUnsafeMutableBytes { dstBuf in
                guard let dstBase = dstBuf.baseAddress else { return }
                memcpy(dstBase + writeStart * 4, srcBase + srcByteOffset, firstPart * 4)
                if secondPart > 0 {
                    memcpy(dstBase, srcBase + srcByteOffset + firstPart * 4, secondPart * 4)
                }
            }
            #else
            for i in 0..<framesToCopy {
                let byteOff = srcByteOffset + i * 4
                let k = ((writeStart + i) & mask) * 2
                data[k] = Int16(littleEndian: rawBuf.loadUnaligned(fromByteOffset: byteOff, as: Int16.self))
                data[k + 1] = Int16(littleEndian: rawBuf.loadUnaligned(fromByteOffset: byteOff + 2, as: Int16.self))
            }
            #endif

            let newCount = count + framesToCopy
            if newCount > capacity {
                next = (next + newCount - capacity) & mask
                count = capacity
                fracPos = 0.0
            } else {
                count = newCount
            }
        }

        if count > target + 4800 {
            next = (next + count - target) & mask
            count = target
            fracPos = 0.0
        }
    }

    public func peaks() -> [Float] {
        os_unfair_lock_lock(paramsLock)
        defer { os_unfair_lock_unlock(paramsLock) }
        let v = lit
        lit = [0, 0, 0, 0]
        return v
    }

    /// Real-time safe CoreAudio IOProc render path.
    public func render(_ out: UnsafeMutablePointer<AudioBufferList>, _ order: [Int]) {
        let buffers = UnsafeMutableAudioBufferListPointer(out)
        for b in buffers {
            if let ptr = b.mData {
                memset(ptr, 0, Int(b.mDataByteSize))
            }
        }

        if os_unfair_lock_trylock(paramsLock) {
            cachedParams = pendingParams
            os_unfair_lock_unlock(paramsLock)
        }

        guard os_unfair_lock_trylock(ringLock) else { return }
        defer { os_unfair_lock_unlock(ringLock) }

        guard let first = buffers.first, first.mNumberChannels > 0 else { return }
        let frames = Int(first.mDataByteSize / first.mNumberChannels) / 4
        let now = ProcessInfo.processInfo.systemUptime
        guard prepareRenderLocked(frames: frames, now: now) else { return }

        if cachedParams.muted {
            let n = min(count, frames)
            next = (next + n) & mask
            count -= n
            fracPos = 0.0
            if n < frames {
                active = false
                startedAt = now
            }
            if os_unfair_lock_trylock(paramsLock) {
                lit = [0, 0, 0, 0]
                os_unfair_lock_unlock(paramsLock)
            }
            return
        }

        let plan = computeRenderPlanLocked(frames: frames)
        let outN = plan.outN
        let step = plan.step
        let underrun = outN < frames
        let applyFadeIn = recoveringFromUnderrun && outN > 0
        let fadeInLen = applyFadeIn ? min(outN, 128) : 0
        let fadeOutLen = (underrun && outN > 0) ? min(outN, 128) : 0

        var localPeaks: (Float, Float, Float, Float) = (0, 0, 0, 0)
        var channel = 0
        for block in buffers {
            let nc = Int(block.mNumberChannels)
            guard nc > 0,
                  let ptr = block.mData?.assumingMemoryBound(to: Float.self),
                  channel + nc <= order.count else {
                break
            }
            for c in 0..<nc {
                let index = order[channel + c]
                let isRightSide = index >= 2
                if (cachedParams.outMode == 0 && !isRightSide) || (cachedParams.outMode == 1 && isRightSide) {
                    continue
                }
                let src = cachedParams.outMode == 2 ? (isRightSide ? 1 : 0) : (index % 2)
                let mul = channelMultiplier(params: cachedParams, isRightSide: isRightSide)
                var high: Float = 0

                if step == 1.0 && fracPos == 0.0 {
                    for i in 0..<outN {
                        var sample = Float(data[((next + i) & mask) * 2 + src]) * mul
                        if fadeInLen > 0 && i < fadeInLen {
                            sample *= Float(i + 1) / Float(fadeInLen)
                        }
                        if fadeOutLen > 0 && i >= outN - fadeOutLen {
                            sample *= Float(outN - 1 - i) / Float(fadeOutLen)
                        }
                        let y = max(-1, min(1, sample))
                        high = max(high, abs(y))
                        ptr[i * nc + c] = y
                    }
                } else {
                    let maxIndex = count - 1
                    for i in 0..<outN {
                        let pos = fracPos + Double(i) * step
                        let idx0 = Int(pos)
                        let idx1 = idx0 < maxIndex ? idx0 + 1 : maxIndex
                        let frac = Float(pos - Double(idx0))
                        let s0 = Float(data[((next + idx0) & mask) * 2 + src])
                        let s1 = Float(data[((next + idx1) & mask) * 2 + src])
                        var sample = (s0 + (s1 - s0) * frac) * mul
                        if fadeInLen > 0 && i < fadeInLen {
                            sample *= Float(i + 1) / Float(fadeInLen)
                        }
                        if fadeOutLen > 0 && i >= outN - fadeOutLen {
                            sample *= Float(outN - 1 - i) / Float(fadeOutLen)
                        }
                        let y = max(-1, min(1, sample))
                        high = max(high, abs(y))
                        ptr[i * nc + c] = y
                    }
                }

                switch index {
                case 0: localPeaks.0 = max(localPeaks.0, high)
                case 1: localPeaks.1 = max(localPeaks.1, high)
                case 2: localPeaks.2 = max(localPeaks.2, high)
                case 3: localPeaks.3 = max(localPeaks.3, high)
                default: break
                }
            }
            channel += nc
        }

        commitRenderPlanLocked(plan: plan, underrun: underrun, appliedFadeIn: applyFadeIn, now: now)

        if os_unfair_lock_trylock(paramsLock) {
            lit[0] = max(lit[0], localPeaks.0)
            lit[1] = max(lit[1], localPeaks.1)
            lit[2] = max(lit[2], localPeaks.2)
            lit[3] = max(lit[3], localPeaks.3)
            os_unfair_lock_unlock(paramsLock)
        }
    }

    /// Pure-Swift render path sharing exact DSP and drift-compensation logic with CoreAudio `render(_:_:)`,
    /// enabling deterministic unit tests without audio hardware.
    public func renderFrames(
        frameCount: Int,
        order: [Int],
        now: TimeInterval? = nil
    ) -> [[Float]] {
        var output = Array(repeating: [Float](repeating: 0, count: frameCount), count: order.count)

        os_unfair_lock_lock(paramsLock)
        cachedParams = pendingParams
        os_unfair_lock_unlock(paramsLock)

        os_unfair_lock_lock(ringLock)
        defer { os_unfair_lock_unlock(ringLock) }

        let ts = now ?? ProcessInfo.processInfo.systemUptime
        guard prepareRenderLocked(frames: frameCount, now: ts) else { return output }

        if cachedParams.muted {
            let n = min(count, frameCount)
            next = (next + n) & mask
            count -= n
            fracPos = 0.0
            if n < frameCount {
                active = false
                startedAt = ts
            }
            os_unfair_lock_lock(paramsLock)
            lit = [0, 0, 0, 0]
            os_unfair_lock_unlock(paramsLock)
            return output
        }

        let plan = computeRenderPlanLocked(frames: frameCount)
        let outN = plan.outN
        let step = plan.step
        let underrun = outN < frameCount
        let applyFadeIn = recoveringFromUnderrun && outN > 0
        let fadeInLen = applyFadeIn ? min(outN, 128) : 0
        let fadeOutLen = (underrun && outN > 0) ? min(outN, 128) : 0

        var localPeaks: [Float] = [0, 0, 0, 0]
        for (slot, index) in order.enumerated() {
            let isRightSide = index >= 2
            if (cachedParams.outMode == 0 && !isRightSide) || (cachedParams.outMode == 1 && isRightSide) {
                continue
            }
            let src = cachedParams.outMode == 2 ? (isRightSide ? 1 : 0) : (index % 2)
            let mul = channelMultiplier(params: cachedParams, isRightSide: isRightSide)
            var high: Float = 0

            if step == 1.0 && fracPos == 0.0 {
                for i in 0..<outN {
                    var sample = Float(data[((next + i) & mask) * 2 + src]) * mul
                    if fadeInLen > 0 && i < fadeInLen {
                        sample *= Float(i + 1) / Float(fadeInLen)
                    }
                    if fadeOutLen > 0 && i >= outN - fadeOutLen {
                        sample *= Float(outN - 1 - i) / Float(fadeOutLen)
                    }
                    let y = max(-1, min(1, sample))
                    high = max(high, abs(y))
                    output[slot][i] = y
                }
            } else {
                let maxIndex = count - 1
                for i in 0..<outN {
                    let pos = fracPos + Double(i) * step
                    let idx0 = Int(pos)
                    let idx1 = idx0 < maxIndex ? idx0 + 1 : maxIndex
                    let frac = Float(pos - Double(idx0))
                    let s0 = Float(data[((next + idx0) & mask) * 2 + src])
                    let s1 = Float(data[((next + idx1) & mask) * 2 + src])
                    var sample = (s0 + (s1 - s0) * frac) * mul
                    if fadeInLen > 0 && i < fadeInLen {
                        sample *= Float(i + 1) / Float(fadeInLen)
                    }
                    if fadeOutLen > 0 && i >= outN - fadeOutLen {
                        sample *= Float(outN - 1 - i) / Float(fadeOutLen)
                    }
                    let y = max(-1, min(1, sample))
                    high = max(high, abs(y))
                    output[slot][i] = y
                }
            }
            if index < localPeaks.count {
                localPeaks[index] = max(localPeaks[index], high)
            }
        }

        commitRenderPlanLocked(plan: plan, underrun: underrun, appliedFadeIn: applyFadeIn, now: ts)

        os_unfair_lock_lock(paramsLock)
        for idx in 0..<4 {
            lit[idx] = max(lit[idx], localPeaks[idx])
        }
        os_unfair_lock_unlock(paramsLock)

        return output
    }

    private struct RenderPlan {
        let outN: Int
        let step: Double
        let consumed: Int
        let nextFracPos: Double
    }

    private func computeRenderPlanLocked(frames: Int) -> RenderPlan {
        smoothedFill += 0.02 * (Double(count) - smoothedFill)
        let deadband = max(192.0, Double(target) * 0.10)
        let err = smoothedFill - Double(target)

        let step: Double
        if abs(err) <= deadband {
            step = 1.0
        } else {
            let excess = err > 0 ? (err - deadband) : (err + deadband)
            let maxDelta = 0.0020 // ±0.2% (~3.5 cents), imperceptible clock drift tracking
            let delta = max(-maxDelta, min(maxDelta, excess / (Double(target) * 32.0)))
            step = 1.0 + delta
        }

        if step == 1.0 && fracPos == 0.0 {
            let outN = min(count, frames)
            return RenderPlan(outN: outN, step: 1.0, consumed: outN, nextFracPos: 0.0)
        }

        let maxAvail = max(0.0, Double(count) - fracPos)
        let outN = min(frames, Int(floor(maxAvail / step)))
        let endPos = fracPos + Double(outN) * step
        let consumed = min(count, Int(floor(endPos)))
        let nextFrac = max(0.0, endPos - Double(consumed))
        return RenderPlan(outN: outN, step: step, consumed: consumed, nextFracPos: nextFrac)
    }

    private func commitRenderPlanLocked(plan: RenderPlan, underrun: Bool, appliedFadeIn: Bool, now: TimeInterval) {
        if appliedFadeIn {
            recoveringFromUnderrun = false
        }
        if underrun {
            next = (next + count) & mask
            count = 0
            fracPos = 0.0
            active = false
            recoveringFromUnderrun = true
            _underrunCount += 1
            startedAt = now
        } else {
            next = (next + plan.consumed) & mask
            count -= plan.consumed
            fracPos = count == 0 ? 0.0 : plan.nextFracPos
        }
    }

    private func prepareRenderLocked(frames: Int, now: TimeInterval) -> Bool {
        guard frames > 0 else { return false }
        if !active {
            let minResume = max(frames, target / 2)
            let waitedEnough = count >= minResume && (now - startedAt) >= Double(target) / 48000.0 + 0.025
            if count < target && !waitedEnough {
                return false
            }
            active = true
            smoothedFill = Double(count)
            fracPos = 0.0
        }
        return true
    }

    private func channelMultiplier(params: RenderParams, isRightSide: Bool) -> Float {
        let comp: Float = isRightSide ? params.rightComp : 1.0
        let panFactor: Float
        if params.outMode == 2 {
            panFactor = isRightSide ? (params.rightGain * min(1, 1 + params.balance)) : min(1, 1 - params.balance)
        } else {
            panFactor = 1.0
        }
        return (params.gain / 32768.0) * comp * panFactor
    }
}
