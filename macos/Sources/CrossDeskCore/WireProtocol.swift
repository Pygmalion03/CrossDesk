import Foundation

public enum WireProtocolError: Error, Equatable, Sendable {
    case invalidFrameLength(Int32)
    case unalignedPCMChunk(Int32)
    case jsonFrameTooLarge(UInt32)
    case kvmFrameInvalidLength(UInt32)
    case payloadTooLarge(Int)
    case malformedKvmEvent
}

public enum WireConstants {
    public static let protocolVersion = "CrossDesk/2"
    public static let discoveryRequestPrefix = "CrossDesk/2?"
    public static let discoveryReplyPrefix = "CrossDesk/2!"
    public static let maxPCMChunkBytes: Int32 = 16384
    public static let minControlCode: Int32 = -2100
    public static let jsonControlCode: Int32 = -100
    public static let maxJSONFrameBytes: UInt32 = 65536
    public static let kvmEventCode: Int32 = -101
    public static let maxKvmFrameBytes: UInt32 = 262144
}

public enum KvmEventType: UInt8, Sendable {
    case enterMac = 0x01
    case leaveMac = 0x02
    case mouseMoveRelative = 0x03
    case mouseButton = 0x04
    case mouseWheel = 0x05
    case keyEvent = 0x06
    case releaseAll = 0x07
    case clipboardText = 0x08
}

/// Typed binary Native KVM & Clipboard events sent from Windows -> Mac inside frame code -101.
public enum KvmEvent: Equatable, Sendable {
    /// entryEdge: 0 = Win primary right -> Mac built-in left;
    ///            1 = Win primary left -> Mac shared right (Daily 3-Screen);
    ///            2 = warp to Mac built-in center.
    case enterMac(entryEdge: UInt8, normY: UInt16, modifiers: UInt16)
    case leaveMac
    case mouseMoveRelative(dx: Int16, dy: Int16)
    /// button: 0=Left, 1=Right, 2=Middle, 3=Back(X1), 4=Forward(X2)
    case mouseButton(button: UInt8, pressed: Bool)
    /// deltaX / deltaY in Win32 wheel units (120 = 1 notch).
    case mouseWheel(deltaX: Int16, deltaY: Int16)
    /// PS/2 Set 1 hardware scanCode + extended flag.
    case keyEvent(scanCode: UInt16, extended: Bool, pressed: Bool, isRepeat: Bool)
    case releaseAll
    case clipboardText(seq: UInt32, text: String)

    public func encodePayload() throws -> Data {
        switch self {
        case .enterMac(let entryEdge, let normY, let modifiers):
            var out = Data(capacity: 7)
            out.append(KvmEventType.enterMac.rawValue)
            out.append(entryEdge)
            var ny = normY.littleEndian
            var mods = modifiers.littleEndian
            withUnsafeBytes(of: &ny) { out.append(contentsOf: $0) }
            withUnsafeBytes(of: &mods) { out.append(contentsOf: $0) }
            out.append(0) // reserved
            return out

        case .leaveMac:
            return Data([KvmEventType.leaveMac.rawValue])

        case .mouseMoveRelative(let dx, let dy):
            var out = Data(capacity: 5)
            out.append(KvmEventType.mouseMoveRelative.rawValue)
            var dxLE = dx.littleEndian
            var dyLE = dy.littleEndian
            withUnsafeBytes(of: &dxLE) { out.append(contentsOf: $0) }
            withUnsafeBytes(of: &dyLE) { out.append(contentsOf: $0) }
            return out

        case .mouseButton(let button, let pressed):
            return Data([KvmEventType.mouseButton.rawValue, button, pressed ? 1 : 0])

        case .mouseWheel(let deltaX, let deltaY):
            var out = Data(capacity: 5)
            out.append(KvmEventType.mouseWheel.rawValue)
            var xLE = deltaX.littleEndian
            var yLE = deltaY.littleEndian
            withUnsafeBytes(of: &xLE) { out.append(contentsOf: $0) }
            withUnsafeBytes(of: &yLE) { out.append(contentsOf: $0) }
            return out

        case .keyEvent(let scanCode, let extended, let pressed, let isRepeat):
            var out = Data(capacity: 6)
            out.append(KvmEventType.keyEvent.rawValue)
            var scLE = scanCode.littleEndian
            withUnsafeBytes(of: &scLE) { out.append(contentsOf: $0) }
            out.append(extended ? 1 : 0)
            out.append(pressed ? 1 : 0)
            out.append(isRepeat ? 1 : 0)
            return out

        case .releaseAll:
            return Data([KvmEventType.releaseAll.rawValue])

        case .clipboardText(let seq, let text):
            let utf8 = Data(text.utf8)
            let totalLen = 5 + utf8.count
            guard totalLen <= Int(WireConstants.maxKvmFrameBytes) else {
                throw WireProtocolError.payloadTooLarge(totalLen)
            }
            var out = Data(capacity: totalLen)
            out.append(KvmEventType.clipboardText.rawValue)
            var seqLE = seq.littleEndian
            withUnsafeBytes(of: &seqLE) { out.append(contentsOf: $0) }
            out.append(utf8)
            return out
        }
    }

    public static func decode(from payload: Data) throws -> KvmEvent {
        guard !payload.isEmpty, payload.count <= Int(WireConstants.maxKvmFrameBytes) else {
            throw WireProtocolError.malformedKvmEvent
        }
        return try payload.withUnsafeBytes { raw in
            let typeByte = raw.load(fromByteOffset: 0, as: UInt8.self)
            guard let kind = KvmEventType(rawValue: typeByte) else {
                throw WireProtocolError.malformedKvmEvent
            }
            switch kind {
            case .enterMac:
                guard raw.count == 7 else { throw WireProtocolError.malformedKvmEvent }
                let edge = raw.load(fromByteOffset: 1, as: UInt8.self)
                let normY = UInt16(littleEndian: raw.loadUnaligned(fromByteOffset: 2, as: UInt16.self))
                let modifiers = UInt16(littleEndian: raw.loadUnaligned(fromByteOffset: 4, as: UInt16.self))
                return .enterMac(entryEdge: edge, normY: normY, modifiers: modifiers)

            case .leaveMac:
                guard raw.count == 1 else { throw WireProtocolError.malformedKvmEvent }
                return .leaveMac

            case .mouseMoveRelative:
                guard raw.count == 5 else { throw WireProtocolError.malformedKvmEvent }
                let dx = Int16(littleEndian: raw.loadUnaligned(fromByteOffset: 1, as: Int16.self))
                let dy = Int16(littleEndian: raw.loadUnaligned(fromByteOffset: 3, as: Int16.self))
                return .mouseMoveRelative(dx: dx, dy: dy)

            case .mouseButton:
                guard raw.count == 3 else { throw WireProtocolError.malformedKvmEvent }
                let button = raw.load(fromByteOffset: 1, as: UInt8.self)
                let pressed = raw.load(fromByteOffset: 2, as: UInt8.self) != 0
                return .mouseButton(button: button, pressed: pressed)

            case .mouseWheel:
                guard raw.count == 5 else { throw WireProtocolError.malformedKvmEvent }
                let dx = Int16(littleEndian: raw.loadUnaligned(fromByteOffset: 1, as: Int16.self))
                let dy = Int16(littleEndian: raw.loadUnaligned(fromByteOffset: 3, as: Int16.self))
                return .mouseWheel(deltaX: dx, deltaY: dy)

            case .keyEvent:
                guard raw.count == 6 else { throw WireProtocolError.malformedKvmEvent }
                let scanCode = UInt16(littleEndian: raw.loadUnaligned(fromByteOffset: 1, as: UInt16.self))
                let extended = raw.load(fromByteOffset: 3, as: UInt8.self) != 0
                let pressed = raw.load(fromByteOffset: 4, as: UInt8.self) != 0
                let isRepeat = raw.load(fromByteOffset: 5, as: UInt8.self) != 0
                return .keyEvent(scanCode: scanCode, extended: extended, pressed: pressed, isRepeat: isRepeat)

            case .releaseAll:
                guard raw.count == 1 else { throw WireProtocolError.malformedKvmEvent }
                return .releaseAll

            case .clipboardText:
                guard raw.count >= 5 else { throw WireProtocolError.malformedKvmEvent }
                let seq = UInt32(littleEndian: raw.loadUnaligned(fromByteOffset: 1, as: UInt32.self))
                let start = payload.startIndex + 5
                let text = String(decoding: payload[start...], as: UTF8.self)
                return .clipboardText(seq: seq, text: text)
            }
        }
    }
}

public struct WindowsDisplayInfo: Codable, Equatable, Identifiable, Hashable, Sendable {
    public var deviceName: String
    public var hardwareId: String
    public var friendlyName: String
    public var isPrimary: Bool
    public var x: Int
    public var y: Int
    public var width: Int
    public var height: Int
    public var ddcSupported: Bool

    public var id: String {
        if !deviceName.isEmpty { return deviceName }
        if !hardwareId.isEmpty { return hardwareId }
        return friendlyName
    }

    public init(
        deviceName: String,
        hardwareId: String,
        friendlyName: String,
        isPrimary: Bool,
        x: Int = 0,
        y: Int = 0,
        width: Int = 0,
        height: Int = 0,
        ddcSupported: Bool = false
    ) {
        self.deviceName = deviceName
        self.hardwareId = hardwareId
        self.friendlyName = friendlyName
        self.isPrimary = isPrimary
        self.x = x
        self.y = y
        self.width = width
        self.height = height
        self.ddcSupported = ddcSupported
    }

    public var resolutionSummary: String {
        "\(width)x\(height)"
    }
}

public struct WindowsAudioEndpoint: Codable, Equatable, Identifiable, Hashable, Sendable {
    public var id: String
    public var name: String
    public var isDefault: Bool

    public init(id: String, name: String, isDefault: Bool = false) {
        self.id = id
        self.name = name
        self.isDefault = isDefault
    }
}

public struct WindowsCapabilities: Codable, Equatable, Sendable {
    public var type: String
    public var version: String
    public var kvmMode: String
    public var displays: [WindowsDisplayInfo]
    public var audioEndpoints: [WindowsAudioEndpoint]
    public var deskflowDetected: Bool
    public var deskflowScreens: [String]

    public init(
        type: String = "capabilities",
        version: String = "2.0.0",
        kvmMode: String = "native",
        displays: [WindowsDisplayInfo] = [],
        audioEndpoints: [WindowsAudioEndpoint] = [],
        deskflowDetected: Bool = false,
        deskflowScreens: [String] = []
    ) {
        self.type = type
        self.version = version
        self.kvmMode = kvmMode
        self.displays = displays
        self.audioEndpoints = audioEndpoints
        self.deskflowDetected = deskflowDetected
        self.deskflowScreens = deskflowScreens
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        type = try c.decodeIfPresent(String.self, forKey: .type) ?? "capabilities"
        version = try c.decodeIfPresent(String.self, forKey: .version) ?? "2.0.0"
        kvmMode = try c.decodeIfPresent(String.self, forKey: .kvmMode) ?? "native"
        displays = try c.decodeIfPresent([WindowsDisplayInfo].self, forKey: .displays) ?? []
        audioEndpoints = try c.decodeIfPresent([WindowsAudioEndpoint].self, forKey: .audioEndpoints) ?? []
        deskflowDetected = try c.decodeIfPresent(Bool.self, forKey: .deskflowDetected) ?? false
        deskflowScreens = try c.decodeIfPresent([String].self, forKey: .deskflowScreens) ?? []
    }

    public static func demoCapabilities() -> WindowsCapabilities {
        WindowsCapabilities(
            type: "capabilities",
            version: "2.0.0",
            kvmMode: "native",
            displays: [
                WindowsDisplayInfo(
                    deviceName: "\\\\.\\DISPLAY1",
                    hardwareId: "MONITOR\\WINMAIN4K\\{4d36e96e-e325-11ce-bfc1-08002be10318}\\0001",
                    friendlyName: "ProDisplay 27\" 4K",
                    isPrimary: true,
                    x: 0,
                    y: 0,
                    width: 3840,
                    height: 2160,
                    ddcSupported: true
                ),
                WindowsDisplayInfo(
                    deviceName: "\\\\.\\DISPLAY2",
                    hardwareId: "MONITOR\\SHARED27\\{4d36e96e-e325-11ce-bfc1-08002be10318}\\0002",
                    friendlyName: "Studio 27\" QHD",
                    isPrimary: false,
                    x: -2560,
                    y: 0,
                    width: 2560,
                    height: 1440,
                    ddcSupported: true
                )
            ],
            audioEndpoints: [
                WindowsAudioEndpoint(
                    id: "{0.0.0.00000000}.{11111111-2222-3333-4444-555555555555}",
                    name: "ProDisplay 27\" 4K (HD Audio)",
                    isDefault: true
                ),
                WindowsAudioEndpoint(
                    id: "{0.0.0.00000000}.{66666666-7777-8888-9999-aaaaaaaaaaaa}",
                    name: "Studio 27\" QHD (DisplayPort Audio)",
                    isDefault: false
                ),
                WindowsAudioEndpoint(
                    id: "{0.0.0.00000000}.{bbbbbbbb-cccc-dddd-eeee-ffffffffffff}",
                    name: "USB Studio Headphones",
                    isDefault: false
                )
            ],
            deskflowDetected: false,
            deskflowScreens: []
        )
    }
}

public enum WireVolumeEvent: Equatable, Sendable {
    case headphones
    case level(percent: Int, muted: Bool)

    public static func decode(_ code: Int32) -> WireVolumeEvent? {
        if code == -1999 {
            return .headphones
        }
        if code <= -1000 && code >= -1100 {
            let pct = Int(-1000 - code)
            return .level(percent: max(0, min(100, pct)), muted: false)
        }
        if code <= -2000 && code >= -2100 {
            let pct = Int(-2000 - code)
            return .level(percent: max(0, min(100, pct)), muted: true)
        }
        return nil
    }

    public static func encode(percent: Int, muted: Bool) -> Int32 {
        let clamped = max(0, min(100, percent))
        return Int32(muted ? (-2000 - clamped) : (-1000 - clamped))
    }
}

public enum WireInboundFrame: Equatable, Sendable {
    case pcm(Data)
    case audioStreamStarted
    case controlCode(Int32)
    case jsonControl(Data)
    case kvmEvent(Data)
}

public enum WireOutboundCommand: Equatable, Sendable {
    case ping
    case requestCapabilities
    case switchDualDirect
    case switchDualForward
    case switchDaily
    case routeDirectShared
    case routeCaptureToMac
    case startAudio
    case stopAudio
    case playStereoTest
    case setVolume(percent: Int, muted: Bool)
    case findCursor(mode: UInt8)
    case swapMacCtrlCmd(Bool)
    case pushProfile(DeskProfile)
    /// 'R' (5 bytes): exitEdge (0=Mac Built-In left -> Win right; 1=Mac Shared right -> Win left), normY (UInt16LE), reserved (0).
    case returnToWindows(exitEdge: UInt8, normY: UInt16)
    /// 'C' (9+N bytes): payloadLen (UInt32LE, 4+N), seq (UInt32LE), UTF-8 bytes.
    case clipboardText(seq: UInt32, text: String)
    /// 'N' (2 bytes): enabled (1=enabled, 0=paused).
    case setNativeKvmEnabled(Bool)

    public func encode() throws -> Data {
        switch self {
        case .ping:
            return Data([UInt8(ascii: "P")])
        case .requestCapabilities:
            return Data([UInt8(ascii: "I")])
        case .switchDualDirect:
            return Data([UInt8(ascii: "D")])
        case .switchDualForward:
            return Data([UInt8(ascii: "W")])
        case .switchDaily:
            return Data([UInt8(ascii: "M")])
        case .routeDirectShared:
            return Data([UInt8(ascii: "L")])
        case .routeCaptureToMac:
            return Data([UInt8(ascii: "G")])
        case .startAudio:
            return Data([UInt8(ascii: "A")])
        case .stopAudio:
            return Data([UInt8(ascii: "a")])
        case .playStereoTest:
            return Data([UInt8(ascii: "T")])
        case .setVolume(let percent, let muted):
            let p = UInt8(max(0, min(100, percent)))
            let m: UInt8 = muted ? 1 : 0
            return Data([UInt8(ascii: "V"), p, m])
        case .findCursor(let mode):
            return Data([UInt8(ascii: "F"), mode])
        case .swapMacCtrlCmd(let swap):
            return Data([UInt8(ascii: "K"), swap ? 1 : 0])
        case .pushProfile(let profile):
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys]
            let payload = try encoder.encode(profile)
            guard payload.count <= Int(WireConstants.maxJSONFrameBytes) else {
                throw WireProtocolError.payloadTooLarge(payload.count)
            }
            var out = Data(capacity: 1 + 4 + payload.count)
            out.append(UInt8(ascii: "J"))
            var lenLE = UInt32(payload.count).littleEndian
            withUnsafeBytes(of: &lenLE) { out.append(contentsOf: $0) }
            out.append(payload)
            return out
        case .returnToWindows(let exitEdge, let normY):
            var out = Data(capacity: 5)
            out.append(UInt8(ascii: "R"))
            out.append(exitEdge)
            var nyLE = normY.littleEndian
            withUnsafeBytes(of: &nyLE) { out.append(contentsOf: $0) }
            out.append(0) // reserved
            return out
        case .clipboardText(let seq, let text):
            let utf8 = Data(text.utf8)
            let payloadLen = 4 + utf8.count
            guard payloadLen <= Int(WireConstants.maxKvmFrameBytes) else {
                throw WireProtocolError.payloadTooLarge(payloadLen)
            }
            var out = Data(capacity: 1 + 4 + payloadLen)
            out.append(UInt8(ascii: "C"))
            var lenLE = UInt32(payloadLen).littleEndian
            var seqLE = seq.littleEndian
            withUnsafeBytes(of: &lenLE) { out.append(contentsOf: $0) }
            withUnsafeBytes(of: &seqLE) { out.append(contentsOf: $0) }
            out.append(utf8)
            return out
        case .setNativeKvmEnabled(let enabled):
            return Data([UInt8(ascii: "N"), enabled ? 1 : 0])
        }
    }
}

public enum WireFrameEncoder {
    public static func encodeControlCode(_ code: Int32) -> Data {
        var le = code.littleEndian
        return withUnsafeBytes(of: &le) { Data($0) }
    }

    public static func encodePCM(_ pcm: Data) throws -> Data {
        guard !pcm.isEmpty, pcm.count <= Int(WireConstants.maxPCMChunkBytes) else {
            throw WireProtocolError.payloadTooLarge(pcm.count)
        }
        guard pcm.count % 4 == 0 else {
            throw WireProtocolError.unalignedPCMChunk(Int32(pcm.count))
        }
        var out = Data(capacity: 4 + pcm.count)
        var le = Int32(pcm.count).littleEndian
        withUnsafeBytes(of: &le) { out.append(contentsOf: $0) }
        out.append(pcm)
        return out
    }

    public static func encodeJSONControl(_ jsonData: Data) throws -> Data {
        guard jsonData.count <= Int(WireConstants.maxJSONFrameBytes) else {
            throw WireProtocolError.jsonFrameTooLarge(UInt32(min(jsonData.count, Int(UInt32.max))))
        }
        var out = Data(capacity: 8 + jsonData.count)
        var codeLE = WireConstants.jsonControlCode.littleEndian
        var lenLE = UInt32(jsonData.count).littleEndian
        withUnsafeBytes(of: &codeLE) { out.append(contentsOf: $0) }
        withUnsafeBytes(of: &lenLE) { out.append(contentsOf: $0) }
        out.append(jsonData)
        return out
    }

    public static func encodeKvmFrame(_ payload: Data) throws -> Data {
        guard !payload.isEmpty, payload.count <= Int(WireConstants.maxKvmFrameBytes) else {
            throw WireProtocolError.kvmFrameInvalidLength(UInt32(min(payload.count, Int(UInt32.max))))
        }
        var out = Data(capacity: 8 + payload.count)
        var codeLE = WireConstants.kvmEventCode.littleEndian
        var lenLE = UInt32(payload.count).littleEndian
        withUnsafeBytes(of: &codeLE) { out.append(contentsOf: $0) }
        withUnsafeBytes(of: &lenLE) { out.append(contentsOf: $0) }
        out.append(payload)
        return out
    }

    public static func encodeKvmEvent(_ event: KvmEvent) throws -> Data {
        let payload = try event.encodePayload()
        return try encodeKvmFrame(payload)
    }
}

/// Incremental TCP stream decoder for CrossDesk/2 Windows -> Mac frames.
/// Cleanly handles arbitrary TCP segmentation (split 4-byte headers, split JSON/KVM frames,
/// or coalesced batches containing mixed PCM + control codes + JSON + KVM binary frames).
public struct WireStreamParser: Sendable {
    private var buffer = Data()

    public init() {}

    public var pendingByteCount: Int { buffer.count }

    public mutating func reset() {
        buffer.removeAll(keepingCapacity: false)
    }

    public mutating func append(_ chunk: Data) throws -> [WireInboundFrame] {
        if !chunk.isEmpty {
            buffer.append(chunk)
        }
        var frames: [WireInboundFrame] = []
        var offset = 0
        let total = buffer.count

        while total - offset >= 4 {
            let nLE = buffer.withUnsafeBytes { raw in
                raw.loadUnaligned(fromByteOffset: offset, as: Int32.self)
            }
            let n = Int32(littleEndian: nLE)

            if n > 0 {
                guard n <= WireConstants.maxPCMChunkBytes else {
                    throw WireProtocolError.invalidFrameLength(n)
                }
                guard n % 4 == 0 else {
                    throw WireProtocolError.unalignedPCMChunk(n)
                }
                let frameSize = 4 + Int(n)
                if total - offset < frameSize {
                    break
                }
                let start = buffer.startIndex + offset + 4
                let end = start + Int(n)
                frames.append(.pcm(Data(buffer[start..<end])))
                offset += frameSize
            } else if n == 0 {
                frames.append(.audioStreamStarted)
                offset += 4
            } else if n == WireConstants.jsonControlCode {
                if total - offset < 8 {
                    break
                }
                let lenLE = buffer.withUnsafeBytes { raw in
                    raw.loadUnaligned(fromByteOffset: offset + 4, as: UInt32.self)
                }
                let jsonLen = UInt32(littleEndian: lenLE)
                guard jsonLen <= WireConstants.maxJSONFrameBytes else {
                    throw WireProtocolError.jsonFrameTooLarge(jsonLen)
                }
                let frameSize = 8 + Int(jsonLen)
                if total - offset < frameSize {
                    break
                }
                let start = buffer.startIndex + offset + 8
                let end = start + Int(jsonLen)
                frames.append(.jsonControl(Data(buffer[start..<end])))
                offset += frameSize
            } else if n == WireConstants.kvmEventCode {
                if total - offset < 8 {
                    break
                }
                let lenLE = buffer.withUnsafeBytes { raw in
                    raw.loadUnaligned(fromByteOffset: offset + 4, as: UInt32.self)
                }
                let kvmLen = UInt32(littleEndian: lenLE)
                guard kvmLen >= 1 && kvmLen <= WireConstants.maxKvmFrameBytes else {
                    throw WireProtocolError.kvmFrameInvalidLength(kvmLen)
                }
                let frameSize = 8 + Int(kvmLen)
                if total - offset < frameSize {
                    break
                }
                let start = buffer.startIndex + offset + 8
                let end = start + Int(kvmLen)
                frames.append(.kvmEvent(Data(buffer[start..<end])))
                offset += frameSize
            } else {
                guard n >= WireConstants.minControlCode else {
                    throw WireProtocolError.invalidFrameLength(n)
                }
                frames.append(.controlCode(n))
                offset += 4
            }
        }

        if offset > 0 {
            if offset == total {
                buffer.removeAll(keepingCapacity: true)
            } else {
                buffer = Data(buffer[(buffer.startIndex + offset)...])
            }
        }
        return frames
    }

    public static func decodeCapabilities(from jsonData: Data) -> WindowsCapabilities? {
        guard let caps = try? JSONDecoder().decode(WindowsCapabilities.self, from: jsonData) else {
            return nil
        }
        guard caps.type == "capabilities" else { return nil }
        return caps
    }
}
