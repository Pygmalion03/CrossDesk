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

    @Test("Incremental stream parser handles 1-byte fragmentation and coalesced batches")
    func incrementalStreamParserHandlesByteByByteAndCoalescedFrames() throws {
        let caps = WindowsCapabilities.demoCapabilities()
        let capsJSON = try JSONEncoder().encode(caps)
        let pcmPayload = Data([0x01, 0x02, 0x03, 0x04, 0x10, 0x20, 0x30, 0x40])

        var wire = Data()
        wire.append(WireFrameEncoder.encodeControlCode(-3))
        wire.append(WireFrameEncoder.encodeControlCode(-10))
        wire.append(try WireFrameEncoder.encodeJSONControl(capsJSON))
        wire.append(WireFrameEncoder.encodeControlCode(0))
        wire.append(try WireFrameEncoder.encodePCM(pcmPayload))
        wire.append(WireFrameEncoder.encodeControlCode(-1072))

        // 1. Coalesced single chunk
        var coalescedParser = WireStreamParser()
        let allFrames = try coalescedParser.append(wire)
        #expect(coalescedParser.pendingByteCount == 0)
        #expect(allFrames.count == 6)
        #expect(allFrames[0] == .controlCode(-3))
        #expect(allFrames[1] == .controlCode(-10))
        #expect(allFrames[2] == .jsonControl(capsJSON))
        #expect(allFrames[3] == .audioStreamStarted)
        #expect(allFrames[4] == .pcm(pcmPayload))
        #expect(allFrames[5] == .controlCode(-1072))

        if case .jsonControl(let rawJSON) = allFrames[2] {
            let decodedCaps = WireStreamParser.decodeCapabilities(from: rawJSON)
            #expect(decodedCaps == caps)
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

    @Test("Stream parser rejects malformed framing lengths and unaligned PCM")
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
    }

    @Test("Outbound Mac->Windows commands including J profile push encode accurately")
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
