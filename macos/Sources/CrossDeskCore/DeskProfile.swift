import Foundation

public enum AppLanguage: String, CaseIterable, Codable, Sendable, Identifiable {
    case auto = "auto"
    case en = "en"
    case zh = "zh"

    public var id: String { rawValue }
}

public enum DDCInputPreset: Int, CaseIterable, Identifiable, Sendable {
    case displayPort1 = 15   // 0x0F
    case displayPort2 = 16   // 0x10
    case hdmi1 = 17          // 0x11
    case hdmi2 = 18          // 0x12
    case usbc = 27           // 0x1B

    public var id: Int { rawValue }

    public var displayName: String {
        switch self {
        case .displayPort1: return "DisplayPort 1 (0x0F)"
        case .displayPort2: return "DisplayPort 2 (0x10)"
        case .hdmi1: return "HDMI 1 (0x11)"
        case .hdmi2: return "HDMI 2 (0x12)"
        case .usbc: return "USB-C / DP Alt (0x1B)"
        }
    }

    public var shortName: String {
        switch self {
        case .displayPort1: return "DP 1"
        case .displayPort2: return "DP 2"
        case .hdmi1: return "HDMI 1"
        case .hdmi2: return "HDMI 2"
        case .usbc: return "USB-C"
        }
    }

    public static func label(for code: Int) -> String {
        if let preset = DDCInputPreset(rawValue: code) {
            return preset.displayName
        }
        return String(format: "Custom (0x%02X)", code & 0xFF)
    }

    public static func shortLabel(for code: Int) -> String {
        if let preset = DDCInputPreset(rawValue: code) {
            return preset.shortName
        }
        return String(format: "0x%02X", code & 0xFF)
    }
}

public struct NetworkConfig: Codable, Equatable, Sendable {
    public var controlPort: UInt16
    public var discoveryPort: UInt16
    public var deskflowPort: UInt16
    public var preferWiredLan: Bool

    public init(
        controlPort: UInt16 = 24801,
        discoveryPort: UInt16 = 24802,
        deskflowPort: UInt16 = 24800,
        preferWiredLan: Bool = true
    ) {
        self.controlPort = controlPort
        self.discoveryPort = discoveryPort
        self.deskflowPort = deskflowPort
        self.preferWiredLan = preferWiredLan
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        controlPort = try c.decodeIfPresent(UInt16.self, forKey: .controlPort) ?? 24801
        discoveryPort = try c.decodeIfPresent(UInt16.self, forKey: .discoveryPort) ?? 24802
        deskflowPort = try c.decodeIfPresent(UInt16.self, forKey: .deskflowPort) ?? 24800
        preferWiredLan = try c.decodeIfPresent(Bool.self, forKey: .preferWiredLan) ?? true
    }
}

public struct SharedMonitorConfig: Codable, Equatable, Sendable {
    public var label: String
    public var macVendorId: UInt32
    public var macModelId: UInt32
    public var macDisplayNameMatch: String
    public var windowsHardwareIdMatch: String
    public var windowsMonitorNameMatch: String
    public var ddcMacInputCode: Int
    public var ddcWindowsInputCode: Int
    public var positionInDualMode: String
    public var macBuiltInLogicalHeight: Int
    public var sharedLogicalHeight: Int

    public init(
        label: String = "Shared Monitor",
        macVendorId: UInt32 = 0,
        macModelId: UInt32 = 0,
        macDisplayNameMatch: String = "",
        windowsHardwareIdMatch: String = "",
        windowsMonitorNameMatch: String = "",
        ddcMacInputCode: Int = 18,
        ddcWindowsInputCode: Int = 15,
        positionInDualMode: String = "left",
        macBuiltInLogicalHeight: Int = 900,
        sharedLogicalHeight: Int = 1440
    ) {
        self.label = label
        self.macVendorId = macVendorId
        self.macModelId = macModelId
        self.macDisplayNameMatch = macDisplayNameMatch
        self.windowsHardwareIdMatch = windowsHardwareIdMatch
        self.windowsMonitorNameMatch = windowsMonitorNameMatch
        self.ddcMacInputCode = ddcMacInputCode
        self.ddcWindowsInputCode = ddcWindowsInputCode
        self.positionInDualMode = positionInDualMode
        self.macBuiltInLogicalHeight = macBuiltInLogicalHeight
        self.sharedLogicalHeight = sharedLogicalHeight
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        label = try c.decodeIfPresent(String.self, forKey: .label) ?? "Shared Monitor"
        macVendorId = try c.decodeIfPresent(UInt32.self, forKey: .macVendorId) ?? 0
        macModelId = try c.decodeIfPresent(UInt32.self, forKey: .macModelId) ?? 0
        macDisplayNameMatch = try c.decodeIfPresent(String.self, forKey: .macDisplayNameMatch) ?? ""
        windowsHardwareIdMatch = try c.decodeIfPresent(String.self, forKey: .windowsHardwareIdMatch) ?? ""
        windowsMonitorNameMatch = try c.decodeIfPresent(String.self, forKey: .windowsMonitorNameMatch) ?? ""
        ddcMacInputCode = try c.decodeIfPresent(Int.self, forKey: .ddcMacInputCode) ?? 18
        ddcWindowsInputCode = try c.decodeIfPresent(Int.self, forKey: .ddcWindowsInputCode) ?? 15
        positionInDualMode = try c.decodeIfPresent(String.self, forKey: .positionInDualMode) ?? "left"
        macBuiltInLogicalHeight = try c.decodeIfPresent(Int.self, forKey: .macBuiltInLogicalHeight) ?? 900
        sharedLogicalHeight = try c.decodeIfPresent(Int.self, forKey: .sharedLogicalHeight) ?? 1440
    }
}

public struct WindowsPrimaryConfig: Codable, Equatable, Sendable {
    public var label: String
    public var windowsHardwareIdMatch: String
    public var windowsMonitorNameMatch: String

    public init(
        label: String = "Windows Primary",
        windowsHardwareIdMatch: String = "",
        windowsMonitorNameMatch: String = ""
    ) {
        self.label = label
        self.windowsHardwareIdMatch = windowsHardwareIdMatch
        self.windowsMonitorNameMatch = windowsMonitorNameMatch
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        label = try c.decodeIfPresent(String.self, forKey: .label) ?? "Windows Primary"
        windowsHardwareIdMatch = try c.decodeIfPresent(String.self, forKey: .windowsHardwareIdMatch) ?? ""
        windowsMonitorNameMatch = try c.decodeIfPresent(String.self, forKey: .windowsMonitorNameMatch) ?? ""
    }
}

public struct MacBuiltInConfig: Codable, Equatable, Sendable {
    public var label: String

    public init(label: String = "MacBook") {
        self.label = label
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        label = try c.decodeIfPresent(String.self, forKey: .label) ?? "MacBook"
    }
}

public struct DisplaysConfig: Codable, Equatable, Sendable {
    public var sharedMonitor: SharedMonitorConfig
    public var windowsPrimary: WindowsPrimaryConfig
    public var macBuiltIn: MacBuiltInConfig

    public init(
        sharedMonitor: SharedMonitorConfig = SharedMonitorConfig(),
        windowsPrimary: WindowsPrimaryConfig = WindowsPrimaryConfig(),
        macBuiltIn: MacBuiltInConfig = MacBuiltInConfig()
    ) {
        self.sharedMonitor = sharedMonitor
        self.windowsPrimary = windowsPrimary
        self.macBuiltIn = macBuiltIn
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        sharedMonitor = try c.decodeIfPresent(SharedMonitorConfig.self, forKey: .sharedMonitor) ?? SharedMonitorConfig()
        windowsPrimary = try c.decodeIfPresent(WindowsPrimaryConfig.self, forKey: .windowsPrimary) ?? WindowsPrimaryConfig()
        macBuiltIn = try c.decodeIfPresent(MacBuiltInConfig.self, forKey: .macBuiltIn) ?? MacBuiltInConfig()
    }
}

public struct AudioConfig: Codable, Equatable, Sendable {
    public var windowsCaptureEndpointMatch: String
    public var windowsDirectEndpointMatch: String
    public var macSharedSpeakerMatch: String
    public var macRightSpeakerName: String
    public var defaultDailyRoute: Int
    public var syncMasterVolume: Bool
    public var outputGainPercent: Double
    public var stereoPan: Double
    public var macRightBoostDb: Double
    public var bufferMs: Int

    public static let validLatencies: [Int] = [24, 48, 96]

    public init(
        windowsCaptureEndpointMatch: String = "",
        windowsDirectEndpointMatch: String = "",
        macSharedSpeakerMatch: String = "",
        macRightSpeakerName: String = "MacBook",
        defaultDailyRoute: Int = 2,
        syncMasterVolume: Bool = true,
        outputGainPercent: Double = 18,
        stereoPan: Double = 0.0,
        macRightBoostDb: Double = 6.0,
        bufferMs: Int = 48
    ) {
        self.windowsCaptureEndpointMatch = windowsCaptureEndpointMatch
        self.windowsDirectEndpointMatch = windowsDirectEndpointMatch
        self.macSharedSpeakerMatch = macSharedSpeakerMatch
        self.macRightSpeakerName = macRightSpeakerName
        self.defaultDailyRoute = (0...2).contains(defaultDailyRoute) ? defaultDailyRoute : 2
        self.syncMasterVolume = syncMasterVolume
        self.outputGainPercent = min(100, max(0, outputGainPercent))
        self.stereoPan = min(1, max(-1, stereoPan))
        self.macRightBoostDb = min(12, max(0, macRightBoostDb))
        self.bufferMs = Self.validLatencies.contains(bufferMs) ? bufferMs : 48
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        windowsCaptureEndpointMatch = try c.decodeIfPresent(String.self, forKey: .windowsCaptureEndpointMatch) ?? ""
        windowsDirectEndpointMatch = try c.decodeIfPresent(String.self, forKey: .windowsDirectEndpointMatch) ?? ""
        macSharedSpeakerMatch = try c.decodeIfPresent(String.self, forKey: .macSharedSpeakerMatch) ?? ""
        macRightSpeakerName = try c.decodeIfPresent(String.self, forKey: .macRightSpeakerName) ?? "MacBook"
        let route = try c.decodeIfPresent(Int.self, forKey: .defaultDailyRoute) ?? 2
        defaultDailyRoute = (0...2).contains(route) ? route : 2
        syncMasterVolume = try c.decodeIfPresent(Bool.self, forKey: .syncMasterVolume) ?? true
        let gain = try c.decodeIfPresent(Double.self, forKey: .outputGainPercent) ?? 18
        outputGainPercent = min(100, max(0, gain))
        let pan = try c.decodeIfPresent(Double.self, forKey: .stereoPan) ?? 0.0
        stereoPan = min(1, max(-1, pan))
        let boost = try c.decodeIfPresent(Double.self, forKey: .macRightBoostDb) ?? 6.0
        macRightBoostDb = min(12, max(0, boost))
        let buf = try c.decodeIfPresent(Int.self, forKey: .bufferMs) ?? 48
        bufferMs = Self.validLatencies.contains(buf) ? buf : 48
    }
}

public struct KVMConfig: Codable, Equatable, Sendable {
    public var windowsScreenName: String
    public var macScreenName: String
    public var swapMacCtrlCmd: Bool
    public var switchDelayMs: Int
    public var switchCornerSize: Int
    public var deskflowConfigPathMac: String
    public var deskflowCorePathMac: String
    public var deskflowExecutableWindows: String

    public init(
        windowsScreenName: String = "WinDesktop",
        macScreenName: String = "MacBook",
        swapMacCtrlCmd: Bool = false,
        switchDelayMs: Int = 90,
        switchCornerSize: Int = 48,
        deskflowConfigPathMac: String = "",
        deskflowCorePathMac: String = "/Applications/Deskflow.app/Contents/MacOS/deskflow-core",
        deskflowExecutableWindows: String = ""
    ) {
        self.windowsScreenName = windowsScreenName
        self.macScreenName = macScreenName
        self.swapMacCtrlCmd = swapMacCtrlCmd
        self.switchDelayMs = max(0, switchDelayMs)
        self.switchCornerSize = max(0, switchCornerSize)
        self.deskflowConfigPathMac = deskflowConfigPathMac
        self.deskflowCorePathMac = deskflowCorePathMac
        self.deskflowExecutableWindows = deskflowExecutableWindows
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        windowsScreenName = try c.decodeIfPresent(String.self, forKey: .windowsScreenName) ?? "WinDesktop"
        macScreenName = try c.decodeIfPresent(String.self, forKey: .macScreenName) ?? "MacBook"
        swapMacCtrlCmd = try c.decodeIfPresent(Bool.self, forKey: .swapMacCtrlCmd) ?? false
        switchDelayMs = max(0, try c.decodeIfPresent(Int.self, forKey: .switchDelayMs) ?? 90)
        switchCornerSize = max(0, try c.decodeIfPresent(Int.self, forKey: .switchCornerSize) ?? 48)
        deskflowConfigPathMac = try c.decodeIfPresent(String.self, forKey: .deskflowConfigPathMac) ?? ""
        deskflowCorePathMac = try c.decodeIfPresent(String.self, forKey: .deskflowCorePathMac) ?? "/Applications/Deskflow.app/Contents/MacOS/deskflow-core"
        deskflowExecutableWindows = try c.decodeIfPresent(String.self, forKey: .deskflowExecutableWindows) ?? ""
    }
}

public struct DeskProfile: Codable, Equatable, Sendable {
    public static let currentSchemaVersion = 2

    public var schemaVersion: Int
    public var language: String
    public var network: NetworkConfig
    public var displays: DisplaysConfig
    public var audio: AudioConfig
    public var kvm: KVMConfig

    public init(
        schemaVersion: Int = DeskProfile.currentSchemaVersion,
        language: String = AppLanguage.auto.rawValue,
        network: NetworkConfig = NetworkConfig(),
        displays: DisplaysConfig = DisplaysConfig(),
        audio: AudioConfig = AudioConfig(),
        kvm: KVMConfig = KVMConfig()
    ) {
        self.schemaVersion = schemaVersion
        self.language = language
        self.network = network
        self.displays = displays
        self.audio = audio
        self.kvm = kvm
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = try c.decodeIfPresent(Int.self, forKey: .schemaVersion) ?? DeskProfile.currentSchemaVersion
        language = try c.decodeIfPresent(String.self, forKey: .language) ?? AppLanguage.auto.rawValue
        network = try c.decodeIfPresent(NetworkConfig.self, forKey: .network) ?? NetworkConfig()
        displays = try c.decodeIfPresent(DisplaysConfig.self, forKey: .displays) ?? DisplaysConfig()
        audio = try c.decodeIfPresent(AudioConfig.self, forKey: .audio) ?? AudioConfig()
        kvm = try c.decodeIfPresent(KVMConfig.self, forKey: .kvm) ?? KVMConfig()
    }

    public var appLanguage: AppLanguage {
        get { AppLanguage(rawValue: language) ?? .auto }
        set { language = newValue.rawValue }
    }

    /// Computes the percentage of the Mac virtual edge covered by the built-in display
    /// when a taller external shared monitor sits beside it in Daily 3-Screen mode.
    public static func builtInEdgePercent(macHeight: Int, sharedHeight: Int) -> Int {
        guard macHeight > 0, sharedHeight > 0 else { return 100 }
        let total = max(macHeight, sharedHeight)
        let pct = Int((Double(macHeight) / Double(total) * 100.0).rounded())
        return min(100, max(10, pct))
    }

    public var builtInEdgePercent: Int {
        Self.builtInEdgePercent(
            macHeight: displays.sharedMonitor.macBuiltInLogicalHeight,
            sharedHeight: displays.sharedMonitor.sharedLogicalHeight
        )
    }

    /// Clean generic fixture used for Demo Mode and UI previews.
    public static func demoProfile(language: AppLanguage = .en) -> DeskProfile {
        DeskProfile(
            schemaVersion: currentSchemaVersion,
            language: language.rawValue,
            network: NetworkConfig(
                controlPort: 24801,
                discoveryPort: 24802,
                deskflowPort: 24800,
                preferWiredLan: true
            ),
            displays: DisplaysConfig(
                sharedMonitor: SharedMonitorConfig(
                    label: "Studio 27\" QHD",
                    macVendorId: 0x4C44,
                    macModelId: 0x2701,
                    macDisplayNameMatch: "Studio 27\" QHD",
                    windowsHardwareIdMatch: "SHARED27",
                    windowsMonitorNameMatch: "Studio 27\" QHD",
                    ddcMacInputCode: DDCInputPreset.hdmi2.rawValue,
                    ddcWindowsInputCode: DDCInputPreset.displayPort1.rawValue,
                    positionInDualMode: "left",
                    macBuiltInLogicalHeight: 900,
                    sharedLogicalHeight: 1440
                ),
                windowsPrimary: WindowsPrimaryConfig(
                    label: "ProDisplay 27\" 4K",
                    windowsHardwareIdMatch: "WINMAIN4K",
                    windowsMonitorNameMatch: "ProDisplay 27\" 4K"
                ),
                macBuiltIn: MacBuiltInConfig(label: "MacBook")
            ),
            audio: AudioConfig(
                windowsCaptureEndpointMatch: "ProDisplay 27\" 4K",
                windowsDirectEndpointMatch: "Studio 27\" QHD",
                macSharedSpeakerMatch: "Studio 27\" QHD",
                macRightSpeakerName: "MacBook",
                defaultDailyRoute: 2,
                syncMasterVolume: true,
                outputGainPercent: 22,
                stereoPan: 0.0,
                macRightBoostDb: 6.0,
                bufferMs: 48
            ),
            kvm: KVMConfig(
                windowsScreenName: "WinDesktop",
                macScreenName: "MacBook",
                swapMacCtrlCmd: false,
                switchDelayMs: 90,
                switchCornerSize: 48,
                deskflowConfigPathMac: "",
                deskflowCorePathMac: "/Applications/Deskflow.app/Contents/MacOS/deskflow-core",
                deskflowExecutableWindows: ""
            )
        )
    }
}

public enum DeskProfileStore {
    public static var appSupportDirectory: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/CrossDesk", isDirectory: true)
    }

    public static var defaultProfileURL: URL {
        appSupportDirectory.appendingPathComponent("profile.json", isDirectory: false)
    }

    public static var defaultPairingDirectory: URL {
        appSupportDirectory.appendingPathComponent("Pairing", isDirectory: true)
    }

    public static func load(from url: URL = defaultProfileURL) throws -> DeskProfile {
        let data = try Data(contentsOf: url)
        let decoder = JSONDecoder()
        return try decoder.decode(DeskProfile.self, from: data)
    }

    public static func loadOrDefault(from url: URL = defaultProfileURL) -> DeskProfile {
        (try? load(from: url)) ?? DeskProfile()
    }

    public static func save(_ profile: DeskProfile, to url: URL = defaultProfileURL) throws {
        let fm = FileManager.default
        let parent = url.deletingLastPathComponent()
        if !fm.fileExists(atPath: parent.path) {
            try fm.createDirectory(at: parent, withIntermediateDirectories: true, attributes: [
                .posixPermissions: 0o700
            ])
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(profile)
        try data.write(to: url, options: .atomic)
        try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }
}
