import Foundation
import Testing
@testable import CrossDeskCore

@Suite("LocalLAN & Localization")
struct LocalLANAndLocalizationTests {
    @Test("RFC 1918 private IP classification and subnet filtering")
    func rfc1918PrivateIPValidationAndSubnetRules() throws {
        let ip10 = try #require(LocalLAN.parseIPv4("10.0.1.42"))
        let ip172In = try #require(LocalLAN.parseIPv4("172.16.8.12"))
        let ip172Out = try #require(LocalLAN.parseIPv4("172.32.0.1"))
        let ip192 = try #require(LocalLAN.parseIPv4("192.168.10.25"))
        let ipPeer = try #require(LocalLAN.parseIPv4("192.168.10.88"))
        let ipOtherSubnet = try #require(LocalLAN.parseIPv4("192.168.11.88"))
        let ipBroadcast = try #require(LocalLAN.parseIPv4("192.168.10.255"))
        let ipPublic = try #require(LocalLAN.parseIPv4("8.8.8.8"))
        let ipLoopback = try #require(LocalLAN.parseIPv4("127.0.0.1"))
        let mask24 = try #require(LocalLAN.parseIPv4("255.255.255.0"))

        #expect(LocalLAN.isPrivate(ip10))
        #expect(LocalLAN.isPrivate(ip172In))
        #expect(!LocalLAN.isPrivate(ip172Out))
        #expect(LocalLAN.isPrivate(ip192))
        #expect(!LocalLAN.isPrivate(ipPublic))
        #expect(!LocalLAN.isPrivate(ipLoopback))

        let lan = LocalLAN(name: "en0", address: ip192, mask: mask24)
        #expect(LocalLAN.ipv4String(from: lan.broadcast) == "192.168.10.255")
        #expect(lan.allows(ipPeer))
        #expect(!lan.allows(ip192))
        #expect(!lan.allows(ipBroadcast))
        #expect(!lan.allows(ipOtherSubnet))
        #expect(!lan.allows(ipPublic))
    }

    @Test("CrossDesk/2 UDP discovery packet construction and validation")
    func discoveryPacketFormat() {
        let id = "12345678-1234-4321-89ab-0123456789ab"
        let req = DiscoveryPacket.makeRequest(id: id)
        let rep = DiscoveryPacket.expectedReply(id: id)

        #expect(req.count == 48)
        #expect(rep.count == 48)
        #expect(String(decoding: req, as: UTF8.self) == "CrossDesk/2?\(id)")
        #expect(String(decoding: rep, as: UTF8.self) == "CrossDesk/2!\(id)")
        #expect(DiscoveryPacket.isValidReply(rep, expectedId: id))
        #expect(DiscoveryPacket.isValidReply(DiscoveryPacket.expectedReply(id: id.lowercased()), expectedId: id.uppercased()))
        #expect(!DiscoveryPacket.isValidReply(req, expectedId: id))
        #expect(!DiscoveryPacket.isValidReply(DiscoveryPacket.expectedReply(id: "other"), expectedId: id))
    }

    @Test("DeskflowConfigPatcher enforces TLS pinning and updates remoteHost")
    func deskflowConfigPatcherRequiresTLSAndPatchesHost() throws {
        let validConf = """
        [core]
        tlsEnabled=true
        checkPeerFingerprints=true
        remoteHost=10.0.0.10
        """
        let patched = try DeskflowConfigPatcher.patch(content: validConf, host: "10.0.0.42")
        #expect(patched.changed)
        #expect(patched.updated.contains("remoteHost=10.0.0.42"))

        let second = try DeskflowConfigPatcher.patch(content: patched.updated, host: "10.0.0.42")
        #expect(!second.changed)

        let insecureConf = """
        [core]
        tlsEnabled=false
        checkPeerFingerprints=true
        remoteHost=10.0.0.10
        """
        #expect(throws: DeskflowConfigError.missingTLSRequirement) {
            _ = try DeskflowConfigPatcher.patch(content: insecureConf, host: "10.0.0.42")
        }

        let tmp = FileManager.default.temporaryDirectory
            .appendingPathComponent("deskflow-test-\(UUID().uuidString).conf")
        defer { try? FileManager.default.removeItem(at: tmp) }
        try validConf.write(to: tmp, atomically: true, encoding: .utf8)
        var beforeWriteCalled = false
        try DeskflowConfigPatcher.update(host: "10.0.0.99", in: tmp) {
            beforeWriteCalled = true
        }
        #expect(beforeWriteCalled)
        let saved = try String(contentsOf: tmp, encoding: .utf8)
        #expect(saved.contains("remoteHost=10.0.0.99"))
    }

    @Test("Bilingual localization catalog has complete EN/ZH pairs and zero em-dashes")
    func localizationBilingualCatalogCompleteness() {
        let en = L10n(language: .en)
        let zh = L10n(language: .zh)

        #expect(!en.isChinese)
        #expect(zh.isChinese)
        #expect(L10n(language: .auto, preferredLanguages: ["zh-Hans-CN"]).isChinese)
        #expect(!L10n(language: .auto, preferredLanguages: ["en-US"]).isChinese)

        let pairs: [(String, String)] = [
            (en.deskModeHeading, zh.deskModeHeading),
            (en.dailyModeTitle, zh.dailyModeTitle),
            (en.dualModeTitle, zh.dualModeTitle),
            (en.volumeHeading, zh.volumeHeading),
            (en.audioHeading, zh.audioHeading),
            (en.kvmHeading, zh.kvmHeading),
            (en.setupTitle, zh.setupTitle),
            (en.shortcutLegend, zh.shortcutLegend),
            (en.volumeHintActive, zh.volumeHintActive),
            (en.errSharedDDCRejected, zh.errSharedDDCRejected),
            (en.saveAndSyncButton, zh.saveAndSyncButton),
            (en.menuOpenPanel, zh.menuOpenPanel),
            (en.axTitle, zh.axTitle),
            (en.axBody, zh.axBody),
            (en.axButton, zh.axButton),
            (en.restartAppButton, zh.restartAppButton),
            (en.statusNeedsAccessibility, zh.statusNeedsAccessibility),
            (en.clipboardSyncFullLabel, zh.clipboardSyncFullLabel),
            (en.naturalScrollLabel, zh.naturalScrollLabel),
            (en.mouseSensitivityLabel, zh.mouseSensitivityLabel),
            (en.sectionNativeKvm, zh.sectionNativeKvm),
            (en.footerNativeActive, zh.footerNativeActive),
            (en.errKvmSync, zh.errKvmSync),
            (en.edgeOverlapHint(percent: 63, macH: 900, sharedH: 1440), zh.edgeOverlapHint(percent: 63, macH: 900, sharedH: 1440))
        ]

        for (e, z) in pairs {
            #expect(!e.isEmpty)
            #expect(!z.isEmpty)
            #expect(e != z)
            #expect(!e.contains("—"))
            #expect(!z.contains("—"))
            #expect(!e.lowercased().contains("deskflow"))
            #expect(!z.lowercased().contains("deskflow"))
        }
    }
}
