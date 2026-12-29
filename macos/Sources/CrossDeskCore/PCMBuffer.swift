import Foundation
import CoreAudio

/// Thread-safe 48 kHz interleaved 16-bit stereo PCM jitter buffer with gain, stereo pan,
/// Mac right-channel boost, dynamic hardware volume dB compensation, mute, and peak metering.
public final class PCMBuffer {
    private let mutex = NSLock()
    private let capacity = 16384
    private var data: [Int16]
    private var next = 0
    private var count = 0
    private var active = false
    private var outMode = 0
    private var gain: Float = 0.2
    private var balance: Float = 0
    private var rightGain: Float = 1
    private var rightComp: Float = 1
    private var muted = false
    private var target = 2304
    private var lit: [Float] = [0, 0, 0, 0]
    private var startedAt: TimeInterval = 0

    public init() {
        self.data = [Int16](repeating: 0, count: 16384 * 2)
    }

    public var bufferedFrames: Int {
        mutex.lock()
        defer { mutex.unlock() }
        return count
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
        mutex.lock()
        defer { mutex.unlock() }
        rightGain = Float(pow(10.0, boost / 20.0))
        rightComp = Float(min(64.0, max(0.05, pow(10.0, rightCompDB / 20.0))))
        self.muted = muted
        outMode = mode
        gain = Float(max(0, min(100, volume)) / 100.0)
        balance = Float(max(-1.0, min(1.0, pan)))
        let newTarget = max(48, bufferMS * 48)
        if target != newTarget {
            target = newTarget
            if count > target {
                next = (next + count - target) % capacity
                count = target
            }
            active = false
        }
    }

    public func clear() {
        mutex.lock()
        defer { mutex.unlock() }
        active = false
        next = 0
        count = 0
        lit = [0, 0, 0, 0]
    }

    public func send(_ input: Data, now: TimeInterval? = nil) {
        mutex.lock()
        defer { mutex.unlock() }
        let frames = input.count / 4
        guard frames > 0 else { return }
        if count == 0 {
            startedAt = now ?? ProcessInfo.processInfo.systemUptime
        }
        input.withUnsafeBytes { buf in
            for i in 0..<frames {
                let k = ((next + count) % capacity) * 2
                let left = Int16(littleEndian: buf.loadUnaligned(fromByteOffset: i * 4, as: Int16.self))
                let right = Int16(littleEndian: buf.loadUnaligned(fromByteOffset: i * 4 + 2, as: Int16.self))
                data[k] = left
                data[k + 1] = right
                if count == capacity {
                    next = (next + 1) % capacity
                } else {
                    count += 1
                }
            }
        }
        if count > target + 4800 {
            next = (next + count - target) % capacity
            count = target
        }
    }

    public func peaks() -> [Float] {
        mutex.lock()
        defer { mutex.unlock() }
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
        guard mutex.try() else { return }
        defer { mutex.unlock() }
        guard let first = buffers.first, first.mNumberChannels > 0 else { return }
        let frames = Int(first.mDataByteSize / first.mNumberChannels) / 4
        guard prepareRenderLocked(frames: frames, now: ProcessInfo.processInfo.systemUptime) else { return }
        let n = min(count, frames)
        if muted {
            lit = [0, 0, 0, 0]
            next = (next + n) % capacity
            count -= n
            if n < frames { active = false }
            return
        }
        var channel = 0
        for block in buffers {
            let nc = Int(block.mNumberChannels)
            guard nc > 0, let ptr = block.mData?.assumingMemoryBound(to: Float.self), channel + nc <= order.count else {
                return
            }
            for c in 0..<nc {
                let index = order[channel + c]
                let isRightSide = index >= 2
                if (outMode == 0 && !isRightSide) || (outMode == 1 && isRightSide) { continue }
                let src = outMode == 2 ? (isRightSide ? 1 : 0) : (index % 2)
                let mul = channelMultiplierLocked(isRightSide: isRightSide)
                var high = lit[index]
                for i in 0..<n {
                    let sample = Float(data[((next + i) % capacity) * 2 + src]) * mul
                    let y = max(-1, min(1, sample))
                    high = max(high, abs(y))
                    ptr[i * nc + c] = y
                }
                lit[index] = high
            }
            channel += nc
        }
        next = (next + n) % capacity
        count -= n
        if n < frames { active = false }
    }

    /// Pure-Swift render path sharing exact DSP logic with CoreAudio `render(_:_:)`,
    /// enabling deterministic unit tests without audio hardware.
    public func renderFrames(
        frameCount: Int,
        order: [Int],
        now: TimeInterval? = nil
    ) -> [[Float]] {
        var output = Array(repeating: [Float](repeating: 0, count: frameCount), count: order.count)
        mutex.lock()
        defer { mutex.unlock() }
        let ts = now ?? ProcessInfo.processInfo.systemUptime
        guard prepareRenderLocked(frames: frameCount, now: ts) else { return output }
        let n = min(count, frameCount)
        if muted {
            lit = [0, 0, 0, 0]
            next = (next + n) % capacity
            count -= n
            if n < frameCount { active = false }
            return output
        }
        for (slot, index) in order.enumerated() {
            let isRightSide = index >= 2
            if (outMode == 0 && !isRightSide) || (outMode == 1 && isRightSide) { continue }
            let src = outMode == 2 ? (isRightSide ? 1 : 0) : (index % 2)
            let mul = channelMultiplierLocked(isRightSide: isRightSide)
            var high = index < lit.count ? lit[index] : 0
            for i in 0..<n {
                let sample = Float(data[((next + i) % capacity) * 2 + src]) * mul
                let y = max(-1, min(1, sample))
                high = max(high, abs(y))
                output[slot][i] = y
            }
            if index < lit.count {
                lit[index] = high
            }
        }
        next = (next + n) % capacity
        count -= n
        if n < frameCount { active = false }
        return output
    }

    private func prepareRenderLocked(frames: Int, now: TimeInterval) -> Bool {
        guard frames > 0 else { return false }
        if !active {
            if count < target && (count == 0 || (now - startedAt) < Double(target) / 48000.0 + 0.017) {
                return false
            }
            active = true
        }
        return true
    }

    private func channelMultiplierLocked(isRightSide: Bool) -> Float {
        let comp: Float = isRightSide ? rightComp : 1.0
        let panFactor: Float
        if outMode == 2 {
            panFactor = isRightSide ? (rightGain * min(1, 1 + balance)) : min(1, 1 - balance)
        } else {
            panFactor = 1.0
        }
        return (gain / 32768.0) * comp * panFactor
    }
}
