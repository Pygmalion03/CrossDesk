import Foundation
import Testing
@testable import CrossDeskCore

@Suite("WireProtocol")
struct WireProtocolTests {
    @Test("Volume control codes encode and decode accurately")
    func volumeCodeRoundTripAndHeadphones() {
        #expect(WireVolumeEvent.decode(-1999) == .headphones)
        #expect(WireVolumeEvent.encode(percent: 0, muted: false) == -1000)
        #expect(WireVolumeEvent.encode(percent: 64, muted: false) == -1064)
        #expect(WireVolumeEvent.encode(percent: 100, muted: false) == -1100)
        #expect(WireVolumeEvent.encode(percent: 64, muted: true) == -2064)
        #expect(WireVolumeEvent.encode(percent: 100, muted: true) == -2100)

        #expect(WireVolumeEvent.decode(-1064) == .level(percent: 64, muted: false))
        #expect(WireVolumeEvent.decode(-2064) == .level(percent: 64, muted: true))
        #expect(WireVolumeEvent.decode(-10) == nil)
        #expect(WireVolumeEvent.decode(-1500) == nil)
    }

    @Test("All 8 v2.0 KVM binary event types match exact wire byte layout")
    func kvmEventExactWireLayoutAndRoundTrip() throws {
        // 1. 0x01 EnterMac (7 bytes)
        let enterPayload = try KvmEvent.enterMac(entryEdge: 1, normY: 0x8040, modifiers: 0x0015).encodePayload()
        #expect(enterPayload == Data([0x01, 0x01, 0x40, 0x80, 0x15, 0x00, 0x00]))
        #expect(try KvmEvent.decode(from: enterPayload) == .enterMac(entryEdge: 1, normY: 0x8040, modifiers: 0x0015))

        // 2. 0x02 LeaveMac (1 byte)
        let leavePayload = try KvmEvent.leaveMac.encodePayload()
        #expect(leavePayload == Data([0x02]))
        #expect(try KvmEvent.decode(from: leavePayload) == .leaveMac)

        // 3. 0x03 MouseMoveRelative (5 bytes, signed Int16LE)
        let movePayload = try KvmEvent.mouseMoveRelative(dx: -12, dy: 345).encodePayload()
        // -12 in Int16LE = 0xFFF4 -> [0xF4, 0xFF]; 345 = 0x0159 -> [0x59, 0x01]
        #expect(movePayload == Data([0x03, 0xF4, 0xFF, 0x59, 0x01]))
        #expect(try KvmEvent.decode(from: movePayload) == .mouseMoveRelative(dx: -12, dy: 345))

        // 4. 0x04 MouseButton (3 bytes)
        let btnDown = try KvmEvent.mouseButton(button: 3, pressed: true).encodePayload()
        let btnUp = try KvmEvent.mouseButton(button: 0, pressed: false).encodePayload()
        #expect(btnDown == Data([0x04, 0x03, 0x01]))
        #expect(btnUp == Data([0x04, 0x00, 0x00]))
        #expect(try KvmEvent.decode(from: btnDown) == .mouseButton(button: 3, pressed: true))
        #expect(try KvmEvent.decode(from: btnUp) == .mouseButton(button: 0, pressed: false))

        // 5. 0x05 MouseWheel (5 bytes)
        let wheelPayload = try KvmEvent.mouseWheel(deltaX: 120, deltaY: -240).encodePayload()
        // 120 = 0x0078 -> [0x78, 0x00]; -240 = 0xFF10 -> [0x10, 0xFF]
        #expect(wheelPayload == Data([0x05, 0x78, 0x00, 0x10, 0xFF]))
        #expect(try KvmEvent.decode(from: wheelPayload) == .mouseWheel(deltaX: 120, deltaY: -240))

        // 6. 0x06 KeyEvent (6 bytes)
        let keyPayload = try KvmEvent.keyEvent(scanCode: 0x005B, extended: true, pressed: true, isRepeat: false).encodePayload()
        #expect(keyPayload == Data([0x06, 0x5B, 0x00, 0x01, 0x01, 0x00]))
        #expect(try KvmEvent.decode(from: keyPayload) == .keyEvent(scanCode: 0x005B, extended: true, pressed: true, isRepeat: false))

        // 7. 0x07 ReleaseAll (1 byte)
        let releasePayload = try KvmEvent.releaseAll.encodePayload()
        #expect(releasePayload == Data([0x07]))
        #expect(try KvmEvent.decode(from: releasePayload) == .releaseAll)

        // 8. 0x08 ClipboardText (5 + N bytes, UTF-8 with CJK & emoji)
        let sampleText = "CrossDesk 跨屏同步 🚀"
        let utf8 = Data(sampleText.utf8)
        let clipPayload = try KvmEvent.clipboardText(seq: 0x01020304, text: sampleText).encodePayload()
        var expectedClip = Data([0x08, 0x04, 0x03, 0x02, 0x01])
        expectedClip.append(utf8)
        #expect(clipPayload == expectedClip)
        #expect(try KvmEvent.decode(from: clipPayload) == .clipboardText(seq: 0x01020304, text: sampleText))

        // Empty clipboard string (5 bytes exact)
        let emptyClip = try KvmEvent.clipboardText(seq: 7, text: "").encodePayload()
        #expect(emptyClip == Data([0x08, 0x07, 0x00, 0x00, 0x00]))
        #expect(try KvmEvent.decode(from: emptyClip) == .clipboardText(seq: 7, text: ""))
    }

    @Test("Malformed KVM event payloads are rejected cleanly")
    func malformedKvmPayloadsRejected() {
        #expect(throws: WireProtocolError.malformedKvmEvent) {
            _ = try KvmEvent.decode(from: Data())
        }
        #expect(throws: WireProtocolError.malformedKvmEvent) {
            _ = try KvmEvent.decode(from: Data([0x99]))
        }
        #expect(throws: WireProtocolError.malformedKvmEvent) {
            // Truncated enterMac (6 bytes instead of 7)
            _ = try KvmEvent.decode(from: Data([0x01, 0x00, 0x00, 0x00, 0x00, 0x00]))
        }
        #expect(throws: WireProtocolError.malformedKvmEvent) {
            // Truncated keyEvent (5 bytes instead of 6)
            _ = try KvmEvent.decode(from: Data([0x06, 0x1E, 0x00, 0x00, 0x01]))
        }
        #expect(throws: WireProtocolError.malformedKvmEvent) {
            // Truncated clipboardText (4 bytes instead of >= 5)
            _ = try KvmEvent.decode(from: Data([0x08, 0x01, 0x00, 0x00]))
        }
    }

    @Test("Incremental stream parser handles 1-byte fragmentation with -101 KVM frames mixed with PCM and JSON")
    func incrementalStreamParserHandlesByteByByteAndCoalescedFrames() throws {
        let caps = WindowsCapabilities.demoCapabilities()
        let capsJSON = try JSONEncoder().encode(caps)
        let pcmPayload = Data([0x01, 0x02, 0x03, 0x04, 0x10, 0x20, 0x30, 0x40])
        let kvmEvents: [KvmEvent] = [
            .enterMac(entryEdge: 0, normY: 32768, modifiers: 0),
            .mouseMoveRelative(dx: 14, dy: -6),
            .mouseButton(button: 0, pressed: true),
            .mouseWheel(deltaX: 0, deltaY: -120),
            .keyEvent(scanCode: 0x1E, extended: false, pressed: true, isRepeat: false),
            .clipboardText(seq: 99, text: "Hello from Windows 你好"),
            .releaseAll,
            .leaveMac
        ]

        var wire = Data()
        wire.append(WireFrameEncoder.encodeControlCode(-3))
        wire.append(WireFrameEncoder.encodeControlCode(-10))
        wire.append(try WireFrameEncoder.encodeJSONControl(capsJSON))
        wire.append(WireFrameEncoder.encodeControlCode(0))
        wire.append(try WireFrameEncoder.encodePCM(pcmPayload))
        for ev in kvmEvents {
            wire.append(try WireFrameEncoder.encodeKvmEvent(ev))
        }
        wire.append(WireFrameEncoder.encodeControlCode(-1072))

        // 1. Coalesced single chunk
        var coalescedParser = WireStreamParser()
        let allFrames = try coalescedParser.append(wire)
        #expect(coalescedParser.pendingByteCount == 0)
        #expect(allFrames.count == 6 + kvmEvents.count)
        #expect(allFrames[0] == .controlCode(-3))
        #expect(allFrames[1] == .controlCode(-10))
        #expect(allFrames[2] == .jsonControl(capsJSON))
        #expect(allFrames[3] == .audioStreamStarted)
        #expect(allFrames[4] == .pcm(pcmPayload))
        for (i, expectedEv) in kvmEvents.enumerated() {
            if case .kvmEvent(let payload) = allFrames[5 + i] {
                #expect(try KvmEvent.decode(from: payload) == expectedEv)
            } else {
                Issue.record("Expected kvmEvent frame at index \(5 + i)")
            }
        }
        #expect(allFrames[5 + kvmEvents.count] == .controlCode(-1072))

        if case .jsonControl(let rawJSON) = allFrames[2] {
            let decodedCaps = WireStreamParser.decodeCapabilities(from: rawJSON)
            #expect(decodedCaps == caps)
            #expect(decodedCaps?.kvmMode == "native")
        } else {
            Issue.record("Expected jsonControl frame at index 2")
        }

        // 2. Worst-case 1-byte-at-a-time TCP fragmentation
        var byteParser = WireStreamParser()
        var collected: [WireInboundFrame] = []
        for byte in wire {
            let chunk = Data([byte])
            collected.append(contentsOf: try byteParser.append(chunk))
        }
        #expect(byteParser.pendingByteCount == 0)
        #expect(collected == allFrames)
    }

    @Test("Stream parser rejects malformed framing lengths, zero/oversized -101 KVM frames, and unaligned PCM")
    func streamParserRejectsMalformedFrames() {
        var parser1 = WireStreamParser()
        let badAlign = WireFrameEncoder.encodeControlCode(6)
        #expect(throws: WireProtocolError.unalignedPCMChunk(6)) {
            _ = try parser1.append(badAlign)
        }

        var parser2 = WireStreamParser()
        let hugePCM = WireFrameEncoder.encodeControlCode(20000)
        #expect(throws: WireProtocolError.invalidFrameLength(20000)) {
            _ = try parser2.append(hugePCM)
        }

        var parser3 = WireStreamParser()
        var badJSON = WireFrameEncoder.encodeControlCode(-100)
        var hugeLen = UInt32(70000).littleEndian
        withUnsafeBytes(of: &hugeLen) { badJSON.append(contentsOf: $0) }
        #expect(throws: WireProtocolError.jsonFrameTooLarge(70000)) {
            _ = try parser3.append(badJSON)
        }

        var parser4 = WireStreamParser()
        let badCode = WireFrameEncoder.encodeControlCode(-3000)
        #expect(throws: WireProtocolError.invalidFrameLength(-3000)) {
            _ = try parser4.append(badCode)
        }

        var parser5 = WireStreamParser()
        var zeroKvm = WireFrameEncoder.encodeControlCode(-101)
        var zeroLen = UInt32(0).littleEndian
        withUnsafeBytes(of: &zeroLen) { zeroKvm.append(contentsOf: $0) }
        #expect(throws: WireProtocolError.kvmFrameInvalidLength(0)) {
            _ = try parser5.append(zeroKvm)
        }

        var parser6 = WireStreamParser()
        var hugeKvm = WireFrameEncoder.encodeControlCode(-101)
        var overKvmLen = UInt32(WireConstants.maxKvmFrameBytes + 1).littleEndian
        withUnsafeBytes(of: &overKvmLen) { hugeKvm.append(contentsOf: $0) }
        #expect(throws: WireProtocolError.kvmFrameInvalidLength(WireConstants.maxKvmFrameBytes + 1)) {
            _ = try parser6.append(hugeKvm)
        }
    }

    @Test("Outbound Mac->Windows commands including R, C, N and J profile push encode accurately")
    func outboundCommandsEncodeAccurately() throws {
        #expect(try WireOutboundCommand.ping.encode() == Data("P".utf8))
        #expect(try WireOutboundCommand.requestCapabilities.encode() == Data("I".utf8))
        #expect(try WireOutboundCommand.switchDualDirect.encode() == Data("D".utf8))
        #expect(try WireOutboundCommand.switchDualForward.encode() == Data("W".utf8))
        #expect(try WireOutboundCommand.switchDaily.encode() == Data("M".utf8))
        #expect(try WireOutboundCommand.routeDirectShared.encode() == Data("L".utf8))
        #expect(try WireOutboundCommand.routeCaptureToMac.encode() == Data("G".utf8))
        #expect(try WireOutboundCommand.startAudio.encode() == Data("A".utf8))
        #expect(try WireOutboundCommand.stopAudio.encode() == Data("a".utf8))
        #expect(try WireOutboundCommand.playStereoTest.encode() == Data("T".utf8))
        #expect(try WireOutboundCommand.setVolume(percent: 82, muted: true).encode() == Data([UInt8(ascii: "V"), 82, 1]))
        #expect(try WireOutboundCommand.findCursor(mode: 2).encode() == Data([UInt8(ascii: "F"), 2]))
        #expect(try WireOutboundCommand.swapMacCtrlCmd(true).encode() == Data([UInt8(ascii: "K"), 1]))

        // 'R' ReturnToWindows (5 bytes)
        let ret0 = try WireOutboundCommand.returnToWindows(exitEdge: 0, normY: 0x1234).encode()
        #expect(ret0 == Data([0x52, 0x00, 0x34, 0x12, 0x00]))
        let ret1 = try WireOutboundCommand.returnToWindows(exitEdge: 1, normY: 0xABCD).encode()
        #expect(ret1 == Data([0x52, 0x01, 0xCD, 0xAB, 0x00]))

        // 'C' MacClipboardText (9 + N bytes)
        let text = "Hello 跨屏剪贴板"
        let utf8 = Data(text.utf8)
        let clipCmd = try WireOutboundCommand.clipboardText(seq: 42, text: text).encode()
        #expect(clipCmd.first == 0x43)
        let clipPayloadLen = UInt32(littleEndian: clipCmd.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: 1, as: UInt32.self) })
        let clipSeq = UInt32(littleEndian: clipCmd.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: 5, as: UInt32.self) })
        #expect(clipPayloadLen == UInt32(4 + utf8.count))
        #expect(clipSeq == 42)
        #expect(clipCmd.count == 9 + utf8.count)
        #expect(Data(clipCmd.dropFirst(9)) == utf8)

        // Oversized clipboard (> 262140 UTF-8 bytes) rejected
        let oversized = String(repeating: "A", count: Int(WireConstants.maxKvmFrameBytes))
        #expect(throws: WireProtocolError.payloadTooLarge(4 + oversized.utf8.count)) {
            _ = try WireOutboundCommand.clipboardText(seq: 1, text: oversized).encode()
        }

        // 'N' SetNativeKvmEnabled (2 bytes)
        #expect(try WireOutboundCommand.setNativeKvmEnabled(true).encode() == Data([0x4E, 0x01]))
        #expect(try WireOutboundCommand.setNativeKvmEnabled(false).encode() == Data([0x4E, 0x00]))

        // 'J' PushProfile
        let profile = DeskProfile.demoProfile()
        let pushed = try WireOutboundCommand.pushProfile(profile).encode()
        #expect(pushed.first == UInt8(ascii: "J"))
        let lenLE = pushed.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: 1, as: UInt32.self) }
        let len = Int(UInt32(littleEndian: lenLE))
        #expect(pushed.count == 5 + len)
        let decoded = try JSONDecoder().decode(DeskProfile.self, from: pushed.subdata(in: 5..<(5 + len)))
        #expect(decoded == profile)
    }
}
