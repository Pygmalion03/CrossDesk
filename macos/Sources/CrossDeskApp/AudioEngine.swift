import Foundation
import CoreAudio
import AVFoundation
import CrossDeskCore

public enum AudioIssue: Error, CustomStringConvertible {
    case message(String)
    public var description: String {
        switch self {
        case .message(let s): return s
        }
    }
}

public struct MacAudioOutputInfo: Identifiable, Equatable, Hashable, Sendable {
    public let id: AudioObjectID
    public let uid: String
    public let name: String
    public let isBuiltIn: Bool
    public let isDefault: Bool
    public let sampleRate: Double

    public init(
        id: AudioObjectID,
        uid: String,
        name: String,
        isBuiltIn: Bool,
        isDefault: Bool,
        sampleRate: Double
    ) {
        self.id = id
        self.uid = uid
        self.name = name
        self.isBuiltIn = isBuiltIn
        self.isDefault = isDefault
        self.sampleRate = sampleRate
    }
}

enum AudioEngine {
    static func property<T>(
        _ id: AudioObjectID,
        _ sel: AudioObjectPropertySelector,
        _ initial: T,
        _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal,
        _ elem: AudioObjectPropertyElement = kAudioObjectPropertyElementMain
    ) -> T {
        var addr = AudioObjectPropertyAddress(mSelector: sel, mScope: scope, mElement: elem)
        var value = initial
        var size = UInt32(MemoryLayout<T>.size)
        _ = withUnsafeMutablePointer(to: &value) { ptr in
            AudioObjectGetPropertyData(id, &addr, 0, nil, &size, UnsafeMutableRawPointer(ptr))
        }
        return value
    }

    static func hasProperty(
        _ id: AudioObjectID,
        _ sel: AudioObjectPropertySelector,
        _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal,
        _ elem: AudioObjectPropertyElement = kAudioObjectPropertyElementMain
    ) -> Bool {
        var addr = AudioObjectPropertyAddress(mSelector: sel, mScope: scope, mElement: elem)
        return AudioObjectHasProperty(id, &addr)
    }

    @discardableResult
    static func setProperty<T>(
        _ id: AudioObjectID,
        _ sel: AudioObjectPropertySelector,
        _ value: T,
        _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal,
        _ elem: AudioObjectPropertyElement = kAudioObjectPropertyElementMain
    ) -> OSStatus {
        var addr = AudioObjectPropertyAddress(mSelector: sel, mScope: scope, mElement: elem)
        var mutable = value
        let size = UInt32(MemoryLayout<T>.size)
        return withUnsafePointer(to: &mutable) { ptr in
            AudioObjectSetPropertyData(id, &addr, 0, nil, size, UnsafeRawPointer(ptr))
        }
    }

    static func objectList(
        _ id: AudioObjectID = AudioObjectID(kAudioObjectSystemObject),
        _ sel: AudioObjectPropertySelector = kAudioHardwarePropertyDevices,
        _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal
    ) -> [AudioObjectID] {
        var addr = AudioObjectPropertyAddress(mSelector: sel, mScope: scope, mElement: kAudioObjectPropertyElementMain)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(id, &addr, 0, nil, &size) == noErr, size > 0 else { return [] }
        var list = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(id, &addr, 0, nil, &size, &list) == noErr else { return [] }
        return list
    }

    static func stringProp(_ id: AudioObjectID, _ sel: AudioObjectPropertySelector) -> String {
        guard let cf = property(id, sel, Optional<Unmanaged<CFString>>.none) else { return "" }
        return cf.takeRetainedValue() as String
    }

    static func deviceName(_ id: AudioObjectID) -> String {
        stringProp(id, kAudioObjectPropertyName)
    }

    static func deviceUID(_ id: AudioObjectID) -> String {
        stringProp(id, kAudioDevicePropertyDeviceUID)
    }

    static func hasOutputStreams(_ id: AudioObjectID) -> Bool {
        !objectList(id, kAudioDevicePropertyStreams, kAudioDevicePropertyScopeOutput).isEmpty
    }

    static func check(_ status: OSStatus, _ message: String) throws {
        if status != noErr {
            throw AudioIssue.message("\(message) (\(status))")
        }
    }

    static func builtInSpeakerID() -> AudioObjectID {
        let all = objectList()
        if let exact = all.first(where: { deviceUID($0) == "BuiltInSpeakerDevice" && hasOutputStreams($0) }) {
            return exact
        }
        if let named = all.first(where: {
            property($0, kAudioDevicePropertyTransportType, UInt32(0)) == kAudioDeviceTransportTypeBuiltIn &&
            hasOutputStreams($0) &&
            (deviceName($0).localizedCaseInsensitiveContains("Speaker") || deviceName($0).contains("扬声器"))
        }) {
            return named
        }
        return all.first(where: {
            property($0, kAudioDevicePropertyTransportType, UInt32(0)) == kAudioDeviceTransportTypeBuiltIn &&
            hasOutputStreams($0)
        }) ?? 0
    }

    static func listAudioOutputs() -> [MacAudioOutputInfo] {
        let defaultOut = property(
            AudioObjectID(kAudioObjectSystemObject),
            kAudioHardwarePropertyDefaultOutputDevice,
            AudioObjectID(0)
        )
        let builtIn = builtInSpeakerID()
        return objectList()
            .filter { id in
                let u = deviceUID(id)
                guard !u.hasPrefix("dev.crossdesk.aggregate.") else { return false }
                return hasOutputStreams(id)
            }
            .map { id in
                MacAudioOutputInfo(
                    id: id,
                    uid: deviceUID(id),
                    name: deviceName(id),
                    isBuiltIn: id == builtIn || property(id, kAudioDevicePropertyTransportType, UInt32(0)) == kAudioDeviceTransportTypeBuiltIn,
                    isDefault: id == defaultOut,
                    sampleRate: property(id, kAudioDevicePropertyNominalSampleRate, 0.0)
                )
            }
            .sorted { lhs, rhs in
                if lhs.isBuiltIn != rhs.isBuiltIn { return lhs.isBuiltIn }
                return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
            }
    }

    static func findSharedSpeakerID(match: String) -> AudioObjectID {
        let builtIn = builtInSpeakerID()
        let candidates = objectList().filter { id in
            guard id != builtIn else { return false }
            let u = deviceUID(id)
            guard !u.hasPrefix("dev.crossdesk.aggregate.") else { return false }
            return hasOutputStreams(id)
        }

        let trimmed = match.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            if let found = candidates.first(where: {
                deviceName($0).localizedCaseInsensitiveContains(trimmed) ||
                deviceUID($0).localizedCaseInsensitiveContains(trimmed)
            }) {
                return found
            }
            return 0
        }

        let displayTransports: Set<UInt32> = [
            kAudioDeviceTransportTypeHDMI,
            kAudioDeviceTransportTypeDisplayPort,
            kAudioDeviceTransportTypeThunderbolt
        ]
        if let displayOut = candidates.first(where: {
            displayTransports.contains(property($0, kAudioDevicePropertyTransportType, UInt32(0)))
        }) {
            return displayOut
        }
        return 0
    }

    static func demoAudioOutputs() -> [MacAudioOutputInfo] {
        [
            MacAudioOutputInfo(
                id: 101,
                uid: "BuiltInSpeakerDevice",
                name: "MacBook Speakers",
                isBuiltIn: true,
                isDefault: true,
                sampleRate: 48000
            ),
            MacAudioOutputInfo(
                id: 102,
                uid: "HDMI-STUDIO27-QHD",
                name: "Studio 27\" QHD (HDMI)",
                isBuiltIn: false,
                isDefault: false,
                sampleRate: 48000
            )
        ]
    }
}

final class MacVolumeBridge {
    private var speaker: AudioObjectID = 0
    private var volumeElement: AudioObjectPropertyElement = 0
    private var volBlock: AudioObjectPropertyListenerBlock?
    private var muteBlock: AudioObjectPropertyListenerBlock?
    private var defBlock: AudioObjectPropertyListenerBlock?

    private(set) var referenceDB: Double = -15.875
    var onChange: ((Int, Bool, Bool, Double) -> Void)?

    var isDefaultBuiltIn: Bool {
        let spk = AudioEngine.builtInSpeakerID()
        guard spk != 0 else { return false }
        let def = AudioEngine.property(
            AudioObjectID(kAudioObjectSystemObject),
            kAudioHardwarePropertyDefaultOutputDevice,
            AudioObjectID(0)
        )
        return def == spk
    }

    private func resolveVolumeElement(for spk: AudioObjectID) -> AudioObjectPropertyElement {
        if AudioEngine.hasProperty(spk, kAudioDevicePropertyVolumeScalar, kAudioDevicePropertyScopeOutput, 0) {
            return 0
        }
        if AudioEngine.hasProperty(spk, kAudioDevicePropertyVolumeScalar, kAudioDevicePropertyScopeOutput, 1) {
            return 1
        }
        return 0
    }

    func calibrateReferenceDB(for spk: AudioObjectID) -> Double {
        guard spk != 0 else { return -15.875 }
        let elem = resolveVolumeElement(for: spk)
        var range = AudioValueRange(mMinimum: -63.5, mMaximum: 0.0)
        var size = UInt32(MemoryLayout<AudioValueRange>.size)
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyVolumeRangeDecibels,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: elem
        )
        let status = AudioObjectGetPropertyData(spk, &addr, 0, nil, &size, &range)
        if status == noErr && range.mMinimum.isFinite && range.mMinimum < -10 && range.mMinimum > -120 {
            // 25% of hardware dB span matches ~56% perceptual volume on Apple Silicon
            // (exact -15.875 dB on [-63.5, 0] built-in speakers) without relying on the
            // asymmetric linear VolumeScalarToDecibels curve.
            return max(-20.0, min(-10.0, range.mMinimum * 0.25))
        }
        return -15.875
    }

    func current() -> (pct: Int, muted: Bool, db: Double, onBuiltIn: Bool) {
        let spk = AudioEngine.builtInSpeakerID()
        guard spk != 0 else { return (50, false, referenceDB, false) }
        let elem = resolveVolumeElement(for: spk)
        referenceDB = calibrateReferenceDB(for: spk)
        let scalar = AudioEngine.property(spk, kAudioDevicePropertyVolumeScalar, Float32(0.5), kAudioDevicePropertyScopeOutput, elem)
        let db = AudioEngine.property(spk, kAudioDevicePropertyVolumeDecibels, Float32(referenceDB), kAudioDevicePropertyScopeOutput, elem)
        let muteElem: AudioObjectPropertyElement = AudioEngine.hasProperty(spk, kAudioDevicePropertyMute, kAudioDevicePropertyScopeOutput, 0) ? 0 : elem
        let muted = AudioEngine.property(spk, kAudioDevicePropertyMute, UInt32(0), kAudioDevicePropertyScopeOutput, muteElem) != 0
        let pct = max(0, min(100, Int(round(scalar * 100))))
        return (pct, muted, Double(db), isDefaultBuiltIn)
    }

    @discardableResult
    func set(pct: Int, muted: Bool) -> Double {
        let spk = AudioEngine.builtInSpeakerID()
        guard spk != 0 else { return referenceDB }
        let elem = resolveVolumeElement(for: spk)
        let clamped = max(0, min(100, pct))
        let scalar = Float32(clamped) / 100.0
        AudioEngine.setProperty(spk, kAudioDevicePropertyVolumeScalar, scalar, kAudioDevicePropertyScopeOutput, elem)
        if elem == 1 && AudioEngine.hasProperty(spk, kAudioDevicePropertyVolumeScalar, kAudioDevicePropertyScopeOutput, 2) {
            AudioEngine.setProperty(spk, kAudioDevicePropertyVolumeScalar, scalar, kAudioDevicePropertyScopeOutput, 2)
        }
        let muteElem: AudioObjectPropertyElement = AudioEngine.hasProperty(spk, kAudioDevicePropertyMute, kAudioDevicePropertyScopeOutput, 0) ? 0 : elem
        AudioEngine.setProperty(spk, kAudioDevicePropertyMute, UInt32(muted ? 1 : 0), kAudioDevicePropertyScopeOutput, muteElem)
        let db = AudioEngine.property(spk, kAudioDevicePropertyVolumeDecibels, Float32(referenceDB), kAudioDevicePropertyScopeOutput, elem)
        return Double(db)
    }

    func start() {
        stop()
        let spk = AudioEngine.builtInSpeakerID()
        speaker = spk
        volumeElement = resolveVolumeElement(for: spk)
        referenceDB = calibrateReferenceDB(for: spk)

        let notify: () -> Void = { [weak self] in
            guard let self = self else { return }
            let st = self.current()
            self.onChange?(st.pct, st.muted, st.onBuiltIn, st.db)
        }

        let defB: AudioObjectPropertyListenerBlock = { _, _ in notify() }
        defBlock = defB
        var defAddr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &defAddr, DispatchQueue.main, defB)

        guard spk != 0 else { return }
        let vB: AudioObjectPropertyListenerBlock = { _, _ in notify() }
        let mB: AudioObjectPropertyListenerBlock = { _, _ in notify() }
        volBlock = vB
        muteBlock = mB
        var vAddr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyVolumeScalar,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: volumeElement
        )
        let muteElem: AudioObjectPropertyElement = AudioEngine.hasProperty(spk, kAudioDevicePropertyMute, kAudioDevicePropertyScopeOutput, 0) ? 0 : volumeElement
        var mAddr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyMute,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: muteElem
        )
        AudioObjectAddPropertyListenerBlock(spk, &vAddr, DispatchQueue.main, vB)
        AudioObjectAddPropertyListenerBlock(spk, &mAddr, DispatchQueue.main, mB)
    }

    func stop() {
        if let b = defBlock {
            var a = AudioObjectPropertyAddress(
                mSelector: kAudioHardwarePropertyDefaultOutputDevice,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain
            )
            AudioObjectRemovePropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &a, DispatchQueue.main, b)
            defBlock = nil
        }
        if speaker != 0 {
            if let b = volBlock {
                var a = AudioObjectPropertyAddress(
                    mSelector: kAudioDevicePropertyVolumeScalar,
                    mScope: kAudioDevicePropertyScopeOutput,
                    mElement: volumeElement
                )
                AudioObjectRemovePropertyListenerBlock(speaker, &a, DispatchQueue.main, b)
                volBlock = nil
            }
            if let b = muteBlock {
                let muteElem: AudioObjectPropertyElement = AudioEngine.hasProperty(speaker, kAudioDevicePropertyMute, kAudioDevicePropertyScopeOutput, 0) ? 0 : volumeElement
                var a = AudioObjectPropertyAddress(
                    mSelector: kAudioDevicePropertyMute,
                    mScope: kAudioDevicePropertyScopeOutput,
                    mElement: muteElem
                )
                AudioObjectRemovePropertyListenerBlock(speaker, &a, DispatchQueue.main, b)
                muteBlock = nil
            }
            speaker = 0
        }
    }

    deinit { stop() }
}

final class Drivers {
    var id: AudioObjectID = 0
    var channels: [Int] = []
    var mac: AudioObjectID = 0
    var shared: AudioObjectID = 0
    var aggregate = false
    var io: AudioDeviceIOProcID?

    init(split: Bool = true, sharedSpeakerMatch: String, l10n: L10n) throws {
        mac = AudioEngine.builtInSpeakerID()
        shared = AudioEngine.findSharedSpeakerID(match: sharedSpeakerMatch)
        guard mac != 0 else { throw AudioIssue.message(l10n.errNoBuiltInSpeaker) }
        if split {
            guard shared != 0 else { throw AudioIssue.message(l10n.errNoSharedSpeaker) }
            let def: [String: Any] = [
                "uid": "dev.crossdesk.aggregate." + UUID().uuidString,
                "name": "CrossDesk Split Audio",
                "master": AudioEngine.deviceUID(mac),
                "private": 1,
                "stacked": 0,
                "subdevices": [
                    ["uid": AudioEngine.deviceUID(shared), "drift": 1],
                    ["uid": AudioEngine.deviceUID(mac), "drift": 0]
                ]
            ]
            try AudioEngine.check(AudioHardwareCreateAggregateDevice(def as CFDictionary, &id), l10n.errAggregateInit)
            aggregate = true
            Thread.sleep(forTimeInterval: 0.15)
            let active = AudioEngine.objectList(id, kAudioAggregateDevicePropertyActiveSubDeviceList)
            let sharedUID = AudioEngine.deviceUID(shared)
            let macUID = AudioEngine.deviceUID(mac)
            for dev in active {
                let u = AudioEngine.deviceUID(dev)
                if u == sharedUID { channels += [0, 1] }
                if u == macUID { channels += [2, 3] }
            }
            guard channels.count == 4 else { throw AudioIssue.message(l10n.errAggregateChannels) }
        } else {
            id = mac
            channels = [2, 3]
        }

        var sr = AudioEngine.property(id, kAudioDevicePropertyNominalSampleRate, 0.0)
        if sr != 48000 {
            AudioEngine.setProperty(id, kAudioDevicePropertyNominalSampleRate, 48000.0)
            Thread.sleep(forTimeInterval: 0.06)
            sr = AudioEngine.property(id, kAudioDevicePropertyNominalSampleRate, 0.0)
        }
        guard sr == 48000 else { throw AudioIssue.message(l10n.errSampleRate48k) }
    }

    func start(_ buffer: PCMBuffer, l10n: L10n) throws {
        let map = channels
        try AudioEngine.check(AudioDeviceCreateIOProcIDWithBlock(&io, id, nil) { _, _, _, out, _ in
            buffer.render(out, map)
        }, l10n.errAudioBind)
        try AudioEngine.check(AudioDeviceStart(id, io), l10n.errAudioStart)
    }

    var online: Bool {
        let ids = AudioEngine.objectList()
        return ids.contains(mac)
            && (!aggregate || ids.contains(shared))
            && AudioEngine.property(id, kAudioDevicePropertyDeviceIsAlive, UInt32(0)) != 0
    }

    func close() {
        if let io = io {
            AudioDeviceStop(id, io)
            AudioDeviceDestroyIOProcID(id, io)
            self.io = nil
        }
        if aggregate && id != 0 {
            AudioHardwareDestroyAggregateDevice(id)
            id = 0
        }
    }

    deinit { close() }
}
