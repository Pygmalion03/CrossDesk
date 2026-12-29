import Foundation
import Testing
@testable import CrossDeskCore

@Suite("DeskProfile")
struct DeskProfileTests {
    @Test("Default and demo profile JSON round-trip")
    func defaultAndDemoProfileRoundTrip() throws {
        let profile = DeskProfile.demoProfile(language: .en)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(profile)
        let decoded = try JSONDecoder().decode(DeskProfile.self, from: data)
        #expect(decoded == profile)
        #expect(decoded.schemaVersion == 2)
        #expect(decoded.network.controlPort == 24801)
        #expect(decoded.network.discoveryPort == 24802)
        #expect(decoded.network.deskflowPort == 24800)
        #expect(decoded.displays.sharedMonitor.ddcMacInputCode == 18)
        #expect(decoded.displays.sharedMonitor.ddcWindowsInputCode == 15)
        #expect(decoded.displays.sharedMonitor.positionInDualMode == "left")
    }

    @Test("Partial JSON decodes with safe clamped defaults")
    func partialJSONDecodesWithSafeDefaults() throws {
        let partial = Data(#"{"schemaVersion":2,"language":"zh","audio":{"outputGainPercent":150,"bufferMs":33}}"#.utf8)
        let decoded = try JSONDecoder().decode(DeskProfile.self, from: partial)
        #expect(decoded.appLanguage == .zh)
        #expect(decoded.audio.outputGainPercent == 100)
        #expect(decoded.audio.bufferMs == 48)
        #expect(decoded.network.controlPort == 24801)
        #expect(decoded.displays.sharedMonitor.label == "Shared Monitor")
    }

    @Test("Save and load enforces 0600 permissions")
    func saveAndLoadEnforces0600Permissions() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("crossdesk-profile-test-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let fileURL = tempDir.appendingPathComponent("profile.json")
        var profile = DeskProfile.demoProfile(language: .zh)
        profile.audio.macRightBoostDb = 4.0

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

    @Test("Dynamic Deskflow built-in vertical edge overlap calculation")
    func builtInEdgePercentMath() {
        #expect(DeskProfile.builtInEdgePercent(macHeight: 900, sharedHeight: 1440) == 63)
        #expect(DeskProfile.builtInEdgePercent(macHeight: 1080, sharedHeight: 1440) == 75)
        #expect(DeskProfile.builtInEdgePercent(macHeight: 1440, sharedHeight: 1440) == 100)
        #expect(DeskProfile.builtInEdgePercent(macHeight: 1600, sharedHeight: 1080) == 100)
        #expect(DeskProfile.builtInEdgePercent(macHeight: 0, sharedHeight: 1440) == 100)
        #expect(DeskProfile.builtInEdgePercent(macHeight: 50, sharedHeight: 1440) == 10)
    }
}
