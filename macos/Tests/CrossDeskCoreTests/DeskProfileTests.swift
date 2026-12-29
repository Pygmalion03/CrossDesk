import Foundation
import Testing
@testable import CrossDeskCore

@Suite("DeskProfile")
struct DeskProfileTests {
    @Test("Default and demo profile JSON round-trip (v2.0 native KVM)")
    func defaultAndDemoProfileRoundTrip() throws {
        let profile = DeskProfile.demoProfile(language: .en)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(profile)
        let jsonText = String(decoding: data, as: UTF8.self)
        #expect(!jsonText.lowercased().contains("deskflow"))

        let decoded = try JSONDecoder().decode(DeskProfile.self, from: data)
        #expect(decoded == profile)
        #expect(decoded.schemaVersion == 2)
        #expect(decoded.network.controlPort == 24801)
        #expect(decoded.network.discoveryPort == 24802)
        #expect(decoded.displays.sharedMonitor.ddcMacInputCode == 18)
        #expect(decoded.displays.sharedMonitor.ddcWindowsInputCode == 15)
        #expect(decoded.displays.sharedMonitor.positionInDualMode == "left")
        #expect(decoded.kvm.enabled == true)
        #expect(decoded.kvm.clipboardSync == true)
        #expect(decoded.kvm.naturalScroll == false)
        #expect(decoded.kvm.mouseSensitivity == 1.0)
        #expect(decoded.kvm.swapMacCtrlCmd == false)
        #expect(decoded.kvm.switchDelayMs == 90)
        #expect(decoded.kvm.switchCornerSize == 48)
    }

    @Test("Backward-compatible decoding of legacy v1 profile.json with Deskflow fields")
    func legacyV1ProfileDecodesCleanlyWithV2Defaults() throws {
        let legacyJSON = Data("""
        {
          "schemaVersion": 2,
          "language": "zh",
          "network": {
            "controlPort": 24801,
            "discoveryPort": 24802,
            "deskflowPort": 24800,
            "preferWiredLan": false
          },
          "kvm": {
            "windowsScreenName": "WinDesktop",
            "macScreenName": "MacBook",
            "swapMacCtrlCmd": true,
            "switchDelayMs": 120,
            "switchCornerSize": 64,
            "deskflowConfigPathMac": "~/Library/Deskflow/Deskflow.conf",
            "deskflowCorePathMac": "/Applications/Deskflow.app/Contents/MacOS/deskflow-core",
            "deskflowExecutableWindows": "C:\\\\Program Files\\\\Deskflow\\\\deskflow-core.exe"
          }
        }
        """.utf8)

        let decoded = try JSONDecoder().decode(DeskProfile.self, from: legacyJSON)
        #expect(decoded.appLanguage == .zh)
        #expect(decoded.network.controlPort == 24801)
        #expect(decoded.network.discoveryPort == 24802)
        #expect(decoded.network.preferWiredLan == false)
        #expect(decoded.kvm.enabled == true)
        #expect(decoded.kvm.clipboardSync == true)
        #expect(decoded.kvm.naturalScroll == false)
        #expect(decoded.kvm.mouseSensitivity == 1.0)
        #expect(decoded.kvm.swapMacCtrlCmd == true)
        #expect(decoded.kvm.switchDelayMs == 120)
        #expect(decoded.kvm.switchCornerSize == 64)
    }

    @Test("Partial JSON decodes with safe clamped defaults")
    func partialJSONDecodesWithSafeDefaults() throws {
        let partial = Data(#"{"schemaVersion":2,"language":"zh","audio":{"outputGainPercent":150,"bufferMs":33},"kvm":{"mouseSensitivity":9.5,"switchDelayMs":-10,"switchCornerSize":-5}}"#.utf8)
        let decoded = try JSONDecoder().decode(DeskProfile.self, from: partial)
        #expect(decoded.appLanguage == .zh)
        #expect(decoded.audio.outputGainPercent == 100)
        #expect(decoded.audio.bufferMs == 48)
        #expect(decoded.network.controlPort == 24801)
        #expect(decoded.displays.sharedMonitor.label == "Shared Monitor")
        #expect(decoded.kvm.mouseSensitivity == 3.0)
        #expect(decoded.kvm.switchDelayMs == 0)
        #expect(decoded.kvm.switchCornerSize == 0)

        let tooLow = Data(#"{"kvm":{"mouseSensitivity":0.05}}"#.utf8)
        let decodedLow = try JSONDecoder().decode(DeskProfile.self, from: tooLow)
        #expect(decodedLow.kvm.mouseSensitivity == 0.3)
    }

    @Test("Save and load enforces 0600 permissions")
    func saveAndLoadEnforces0600Permissions() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("crossdesk-profile-test-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let fileURL = tempDir.appendingPathComponent("profile.json")
        var profile = DeskProfile.demoProfile(language: .zh)
        profile.audio.macRightBoostDb = 4.0
        profile.kvm.naturalScroll = true
        profile.kvm.mouseSensitivity = 1.35

        try DeskProfileStore.save(profile, to: fileURL)
        let attrs = try FileManager.default.attributesOfItem(atPath: fileURL.path)
        let perms = attrs[.posixPermissions] as? Int
        #expect(perms == 0o600)

        let loaded = try DeskProfileStore.load(from: fileURL)
        #expect(loaded == profile)
    }

    @Test("DDC/CI VCP 0x60 preset labels and custom hex formatting")
    func ddcPresetLabelsAndCustomHex() {
        #expect(DDCInputPreset.shortLabel(for: 15) == "DP 1")
        #expect(DDCInputPreset.shortLabel(for: 16) == "DP 2")
        #expect(DDCInputPreset.shortLabel(for: 17) == "HDMI 1")
        #expect(DDCInputPreset.shortLabel(for: 18) == "HDMI 2")
        #expect(DDCInputPreset.shortLabel(for: 27) == "USB-C")
        #expect(DDCInputPreset.shortLabel(for: 0x05) == "0x05")
        #expect(DDCInputPreset.label(for: 0x05) == "Custom (0x05)")
        #expect(DDCInputPreset.label(for: 18) == "HDMI 2 (0x12)")
    }

    @Test("Built-in vertical edge scale calculation")
    func builtInEdgePercentMath() {
        #expect(DeskProfile.builtInEdgePercent(macHeight: 900, sharedHeight: 1440) == 63)
        #expect(DeskProfile.builtInEdgePercent(macHeight: 1080, sharedHeight: 1440) == 75)
        #expect(DeskProfile.builtInEdgePercent(macHeight: 1440, sharedHeight: 1440) == 100)
        #expect(DeskProfile.builtInEdgePercent(macHeight: 1600, sharedHeight: 1080) == 100)
        #expect(DeskProfile.builtInEdgePercent(macHeight: 0, sharedHeight: 1440) == 100)
        #expect(DeskProfile.builtInEdgePercent(macHeight: 50, sharedHeight: 1440) == 10)
    }
}
