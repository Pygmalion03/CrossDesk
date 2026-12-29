import Foundation

public enum WireProtocolError: Error, Equatable, Sendable {
    case invalidFrameLength(Int32)
    case unalignedPCMChunk(Int32)
    case jsonFrameTooLarge(UInt32)
    case payloadTooLarge(Int)
}

public enum WireConstants {
    public static let protocolVersion = "CrossDesk/2"
    public static let discoveryRequestPrefix = "CrossDesk/2?"
    public static let discoveryReplyPrefix = "CrossDesk/2!"
    public static let maxPCMChunkBytes: Int32 = 16384
    public static let minControlCode: Int32 = -2100
    public static let jsonControlCode: Int32 = -100
    public static let maxJSONFrameBytes: UInt32 = 65536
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
    public var displays: [WindowsDisplayInfo]
    public var audioEndpoints: [WindowsAudioEndpoint]
    public var deskflowDetected: Bool
    public var deskflowScreens: [String]

    public init(
        type: String = "capabilities",
        version: String = "1.0.0",
        displays: [WindowsDisplayInfo] = [],
        audioEndpoints: [WindowsAudioEndpoint] = [],
        deskflowDetected: Bool = false,
        deskflowScreens: [String] = []
    ) {
        self.type = type
        self.version = version
        self.displays = displays
        self.audioEndpoints = audioEndpoints
        self.deskflowDetected = deskflowDetected
        self.deskflowScreens = deskflowScreens
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        type = try c.decodeIfPresent(String.self, forKey: .type) ?? "capabilities"
        version = try c.decodeIfPresent(String.self, forKey: .version) ?? "1.0.0"
        displays = try c.decodeIfPresent([WindowsDisplayInfo].self, forKey: .displays) ?? []
        audioEndpoints = try c.decodeIfPresent([WindowsAudioEndpoint].self, forKey: .audioEndpoints) ?? []
        deskflowDetected = try c.decodeIfPresent(Bool.self, forKey: .deskflowDetected) ?? false
        deskflowScreens = try c.decodeIfPresent([String].self, forKey: .deskflowScreens) ?? []
    }

    public static func demoCapabilities() -> WindowsCapabilities {
        WindowsCapabilities(
            type: "capabilities",
            version: "1.0.0",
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
            deskflowDetected: true,
            deskflowScreens: ["WinDesktop", "MacBook"]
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
}

/// Incremental TCP stream decoder for CrossDesk/2 Windows -> Mac frames.
/// Cleanly handles arbitrary TCP segmentation (split 4-byte headers, split JSON frames,
/// or coalesced batches containing mixed PCM + control codes + JSON frames).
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
