import AppKit
import SwiftUI
import ServiceManagement
import CoreAudio
import ApplicationServices
import CrossDeskCore

final class MeterModel: ObservableObject {
    @Published var values: [Float] = [0, 0, 0, 0]
}

final class Controller: ObservableObject {
    let isDemo: Bool

    @Published var profile: DeskProfile
    @Published var capabilities: WindowsCapabilities?
    @Published var detectedMacDisplays: [MacDisplayInfo] = []
    @Published var detectedMacAudioOutputs: [MacAudioOutputInfo] = []
    @Published var pairingStatus: PairingStatus

    @Published var mode: Int = 2 {
        didSet {
            if !suppressPersistence && !dual && (0...2).contains(mode) {
                profile.audio.defaultDailyRoute = mode
                persistProfileIfNeeded()
            }
            updateAudioMix()
            if !isDemo { syncAudio() }
        }
    }
    @Published var boost: Double = 6.0 {
        didSet {
            if !suppressPersistence {
                profile.audio.macRightBoostDb = boost
                persistProfileIfNeeded()
            }
            updateAudioMix()
        }
    }
    @Published var volume: Double = 18.0 {
        didSet {
            if !suppressPersistence {
                profile.audio.outputGainPercent = volume
                persistProfileIfNeeded()
            }
            updateAudioMix()
        }
    }
    @Published var pan: Double = 0.0 {
        didSet {
            if !suppressPersistence {
                profile.audio.stereoPan = pan
                persistProfileIfNeeded()
            }
            updateAudioMix()
        }
    }
    @Published var buffer: Int = 48 {
        didSet {
            if !suppressPersistence {
                profile.audio.bufferMs = buffer
                persistProfileIfNeeded()
            }
            updateAudioMix()
        }
    }
    @Published var syncVolume: Bool = true {
        didSet {
            if !suppressPersistence {
                profile.audio.syncMasterVolume = syncVolume
                persistProfileIfNeeded()
            }
            if !isDemo && syncVolume && macOnBuiltIn && !winHeadphones && native.ready {
                let st = macVol.current()
                macDB = st.db
                masterVolume = Double(st.pct)
                masterMuted = st.muted
                winMuted = st.muted
                native.sendCommand(.setVolume(percent: st.pct, muted: st.muted))
            }
            updateAudioMix()
        }
    }
    @Published var swapMacCmd: Bool = false {
        didSet {
            if !suppressPersistence {
                profile.kvm.swapMacCtrlCmd = swapMacCmd
                persistProfileIfNeeded()
            }
            kvm.updateConfig(kvm: profile.kvm, sharedMonitor: profile.displays.sharedMonitor)
            if !isDemo && native.ready {
                native.sendCommand(.swapMacCtrlCmd(swapMacCmd))
            }
        }
    }
    @Published var clipboardSync: Bool = true {
        didSet {
            if !suppressPersistence {
                profile.kvm.clipboardSync = clipboardSync
                persistProfileIfNeeded()
            }
            kvm.updateConfig(kvm: profile.kvm, sharedMonitor: profile.displays.sharedMonitor)
            if !isDemo && !suppressPersistence && native.ready {
                native.sendCommand(.pushProfile(profile))
            }
        }
    }
    @Published var naturalScroll: Bool = false {
        didSet {
            if !suppressPersistence {
                profile.kvm.naturalScroll = naturalScroll
                persistProfileIfNeeded()
            }
            kvm.updateConfig(kvm: profile.kvm, sharedMonitor: profile.displays.sharedMonitor)
        }
    }

    @Published var cursorLocked: Bool = false
    @Published var kvmRemoteActive: Bool = false
    @Published var axTrusted: Bool = false
    @Published var masterVolume: Double = 50
    @Published var masterMuted: Bool = false
    @Published var winHeadphones: Bool = false
    @Published var macOnBuiltIn: Bool = true
    @Published var running = false
    @Published var connected = false
    @Published var label = ""
    @Published var link = ""
    @Published var testing = false
    @Published var login = false
    @Published var loginNote = ""
    @Published var wantKeys = true
    @Published var wantSound = true
    @Published var dual = false
    @Published var busy = false
    @Published var layout = ""
    @Published var paired = false
    @Published var direct = false
    @Published var advancedExpanded = false {
        didSet { updateMeterTimer() }
    }
    @Published var statusToast: String = ""

    let meterModel = MeterModel()
    let macVol = MacVolumeBridge()
    let native = NativeLink()
    let kvm: KvmClient

    var l10n: L10n {
        L10n(language: profile.appLanguage)
    }

    var sharedDisplayLabel: String {
        let s = profile.displays.sharedMonitor.label.trimmingCharacters(in: .whitespacesAndNewlines)
        return s.isEmpty ? "Shared Monitor" : s
    }

    var windowsPrimaryLabel: String {
        let s = profile.displays.windowsPrimary.label.trimmingCharacters(in: .whitespacesAndNewlines)
        return s.isEmpty ? "Windows Primary" : s
    }

    var macBuiltInLabel: String {
        let s = profile.displays.macBuiltIn.label.trimmingCharacters(in: .whitespacesAndNewlines)
        return s.isEmpty ? "MacBook" : s
    }

    var macRightSpeakerLabel: String {
        let s = profile.audio.macRightSpeakerName.trimmingCharacters(in: .whitespacesAndNewlines)
        return s.isEmpty ? macBuiltInLabel : s
    }

    var macDDCShortLabel: String {
        DDCInputPreset.shortLabel(for: profile.displays.sharedMonitor.ddcMacInputCode)
    }

    var winDDCShortLabel: String {
        DDCInputPreset.shortLabel(for: profile.displays.sharedMonitor.ddcWindowsInputCode)
    }

    var routeNames: [String] {
        [macRightSpeakerLabel, sharedDisplayLabel, l10n.splitStereoRoute]
    }

    var volumeHint: String {
        if !syncVolume { return l10n.volumeHintSyncOff }
        if !paired { return l10n.volumeHintWaitingPeer }
        if winHeadphones { return l10n.volumeHintWinHeadphones }
        if !macOnBuiltIn { return l10n.volumeHintMacExternal }
        return l10n.volumeHintActive
    }

    var audioRouteDescription: String {
        if dual {
            if direct {
                return l10n.routeSummaryDirect(shared: sharedDisplayLabel, ddcInput: winDDCShortLabel)
            }
            return l10n.routeSummaryDualForward(
                capture: profile.audio.windowsCaptureEndpointMatch.isEmpty ? windowsPrimaryLabel : profile.audio.windowsCaptureEndpointMatch,
                macRight: macRightSpeakerLabel
            )
        }
        if mode == 2 {
            return l10n.routeSummarySplit(shared: sharedDisplayLabel, macRight: macRightSpeakerLabel)
        }
        return l10n.routeSummarySingle(speaker: mode == 0 ? macRightSpeakerLabel : sharedDisplayLabel)
    }

    var layoutError = ""
    private var suppressPersistence = true
    private var macDB: Double = -15.875
    private var winMuted: Bool = false
    private var suppressMacUntil: TimeInterval = 0
    private var axPoll: Timer?
    private var fastPoll: Timer?
    private var fastUntil: TimeInterval = 0
    private var switching = 0
    private var audioSetup = 0
    private var waitingAudio: Timer?
    private var drivers: Drivers?
    private var poll: Timer?
    private var displayPoll: Timer?
    private var suspended = false
    private var terminating = false
    private var panelVisible = false
    private var discovering = false
    private var interfaces: [LocalLAN] = []
    private var discoveryID = 0
    private var lastFindHotkeyAt: TimeInterval = 0
    private var lastSentKvmEnabled: Bool?
    private var activityToken: NSObjectProtocol?
    private var demoPhase: Double = 0

    init(demo: Bool = false) {
        self.isDemo = demo
        let initialProfile: DeskProfile
        if demo {
            initialProfile = DeskProfile.demoProfile(language: .en)
            self.profile = initialProfile
            self.capabilities = WindowsCapabilities.demoCapabilities()
            self.detectedMacDisplays = DisplayManager.demoDisplays()
            self.detectedMacAudioOutputs = AudioEngine.demoAudioOutputs()
            self.pairingStatus = PairingStatus.demo()
        } else {
            initialProfile = DeskProfileStore.loadOrDefault()
            self.profile = initialProfile
            self.capabilities = nil
            self.detectedMacDisplays = []
            self.detectedMacAudioOutputs = []
            self.pairingStatus = native.inspectPairingStatus()
        }

        self.kvm = KvmClient(
            kvmConfig: initialProfile.kvm,
            sharedMonitorConfig: initialProfile.displays.sharedMonitor,
            demo: demo
        )

        // Sync published controls from loaded profile before enabling persistence.
        self.mode = profile.audio.defaultDailyRoute
        self.boost = profile.audio.macRightBoostDb
        self.volume = profile.audio.outputGainPercent
        self.pan = profile.audio.stereoPan
        self.buffer = profile.audio.bufferMs
        self.syncVolume = profile.audio.syncMasterVolume
        self.wantKeys = profile.kvm.enabled
        self.swapMacCmd = profile.kvm.swapMacCtrlCmd
        self.clipboardSync = profile.kvm.clipboardSync
        self.naturalScroll = profile.kvm.naturalScroll

        let loc = L10n(language: profile.appLanguage)
        if demo {
            self.axTrusted = true
            self.paired = true
            self.connected = true
            self.running = true
            self.dual = false
            self.direct = false
            self.masterVolume = 64
            self.masterMuted = false
            self.macOnBuiltIn = true
            self.winHeadphones = false
            self.link = loc.statusConnected
            self.label = loc.statusConnected
            self.layout = loc.layoutDailySummary(
                shared: profile.displays.sharedMonitor.label,
                ddcInput: DDCInputPreset.shortLabel(for: profile.displays.sharedMonitor.ddcMacInputCode)
            )
            self.meterModel.values = [0.46, 0.38, 0.54, 0.49]
        } else {
            self.axTrusted = AXIsProcessTrusted()
            self.label = loc.statusWaitingWindows
            self.link = wantKeys ? loc.statusWaitingWindows : loc.statusPaused
            self.layout = loc.layoutChecking
        }

        self.suppressPersistence = false
    }

    func configureForScreenshot(language: AppLanguage = .en, expandedAdvanced: Bool = false) {
        suppressPersistence = true
        profile.appLanguage = language
        advancedExpanded = expandedAdvanced
        dual = false
        mode = 2
        direct = false
        paired = true
        connected = true
        running = true
        axTrusted = true
        wantKeys = true
        clipboardSync = true
        naturalScroll = false
        masterVolume = 64
        masterMuted = false
        syncVolume = true
        cursorLocked = false
        let loc = l10n
        link = loc.statusConnected
        label = loc.statusConnected
        layout = loc.layoutDailySummary(shared: sharedDisplayLabel, ddcInput: macDDCShortLabel)
        meterModel.values = [0.18, 0.14, 0.25, 0.21]
        suppressPersistence = false
        objectWillChange.send()
    }

    private func persistProfileIfNeeded() {
        guard !isDemo, !suppressPersistence else { return }
        try? DeskProfileStore.save(profile)
    }

    func toggleLanguage() {
        let next: AppLanguage = l10n.isChinese ? .en : .zh
        profile.appLanguage = next
        persistProfileIfNeeded()
        refreshLocalizedStrings()
        objectWillChange.send()
    }

    func refreshLocalizedStrings() {
        let loc = l10n
        if isDemo {
            link = wantKeys ? loc.statusConnected : loc.statusPaused
            if !wantSound {
                label = loc.statusPaused
            } else if dual && direct {
                label = loc.statusDirectPlaybackActive(shared: sharedDisplayLabel)
            } else {
                label = loc.statusConnected
            }
            layout = dual
                ? loc.layoutDualSummary(shared: sharedDisplayLabel, ddcInput: winDDCShortLabel)
                : loc.layoutDailySummary(shared: sharedDisplayLabel, ddcInput: macDDCShortLabel)
        } else {
            if paired && layoutError.isEmpty {
                layout = dual
                    ? loc.layoutDualSummary(shared: sharedDisplayLabel, ddcInput: winDDCShortLabel)
                    : loc.layoutDailySummary(shared: sharedDisplayLabel, ddcInput: macDDCShortLabel)
            }
            syncNativeKvmState(sendToPeer: false)
        }
    }

    func refreshLocalHardware() {
        if isDemo {
            detectedMacDisplays = DisplayManager.demoDisplays()
            detectedMacAudioOutputs = AudioEngine.demoAudioOutputs()
            pairingStatus = PairingStatus.demo()
            return
        }
        detectedMacDisplays = DisplayManager.listMacDisplays()
        detectedMacAudioOutputs = AudioEngine.listAudioOutputs()
        pairingStatus = native.inspectPairingStatus()
    }

    func requestWindowsCapabilities() {
        if isDemo {
            capabilities = WindowsCapabilities.demoCapabilities()
            return
        }
        if native.ready {
            native.sendCommand(.requestCapabilities)
        }
    }

    func saveProfile(_ updated: DeskProfile, pushToWindows: Bool) {
        suppressPersistence = true
        profile = updated
        mode = updated.audio.defaultDailyRoute
        boost = updated.audio.macRightBoostDb
        volume = updated.audio.outputGainPercent
        pan = updated.audio.stereoPan
        buffer = updated.audio.bufferMs
        syncVolume = updated.audio.syncMasterVolume
        wantKeys = updated.kvm.enabled
        swapMacCmd = updated.kvm.swapMacCtrlCmd
        clipboardSync = updated.kvm.clipboardSync
        naturalScroll = updated.kvm.naturalScroll
        suppressPersistence = false

        kvm.updateConfig(kvm: profile.kvm, sharedMonitor: profile.displays.sharedMonitor)

        if !isDemo {
            try? DeskProfileStore.save(profile)
            if pushToWindows && native.ready {
                native.sendCommand(.pushProfile(profile))
            }
            syncNativeKvmState(sendToPeer: true)
            updateAudioMix()
            syncAudio()
        } else {
            refreshLocalizedStrings()
        }

        statusToast = (pushToWindows && paired) ? l10n.syncedToast : l10n.savedToast
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { [weak self] in
            self?.statusToast = ""
        }
    }

    func openPairingFolder() {
        let dir = native.pairingDirectory
        if !isDemo {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true, attributes: [
                .posixPermissions: 0o700
            ])
        }
        NSWorkspace.shared.open(dir)
    }

    func updateAudioMix() {
        let compDB = macVol.referenceDB - macDB
        let effectiveMuted = (syncVolume && macOnBuiltIn) ? (masterMuted || winMuted) : winMuted
        native.mix.settings(
            mode,
            volume,
            pan,
            bufferMS: buffer,
            boost: boost,
            rightCompDB: compDB,
            muted: effectiveMuted
        )
    }

    // MARK: - Accessibility & Relaunch

    func requestAccessibility() {
        guard !isDemo else { return }
        let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        let ok = AXIsProcessTrustedWithOptions(opts)
        axTrusted = ok
        if !ok, let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
            NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])
            startAxWatch()
        } else if ok {
            syncNativeKvmState(sendToPeer: true)
        }
    }

    /// Relaunches a fresh instance of CrossDesk.app so macOS TCC Accessibility grants apply cleanly.
    func relaunchApp() {
        guard !isDemo else { return }
        let bundleURL = Bundle.main.bundleURL
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        proc.arguments = ["-n", bundleURL.path, "--args", "--panel"]
        try? proc.run()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            NSApp.terminate(nil)
        }
    }

    private func startAxWatch() {
        guard !isDemo else { return }
        axPoll?.invalidate()
        axPoll = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] t in
            guard let self = self else { t.invalidate(); return }
            let ok = AXIsProcessTrusted()
            if ok != self.axTrusted { self.axTrusted = ok }
            if ok {
                t.invalidate()
                self.axPoll = nil
                self.syncNativeKvmState(sendToPeer: true)
            }
        }
    }

    // MARK: - Native KVM Lifecycle

    func syncNativeKvmState(sendToPeer: Bool = true) {
        guard !isDemo, !suspended, !terminating else { return }
        let trusted = AXIsProcessTrusted()
        let trustChanged = (trusted != axTrusted)
        if trustChanged { axTrusted = trusted }

        kvm.updateConfig(kvm: profile.kvm, sharedMonitor: profile.displays.sharedMonitor)

        if !wantKeys {
            kvm.resetRemoteInput()
            kvm.setSessionConnected(native.ready)
            link = l10n.statusPaused
            if native.ready && (sendToPeer || lastSentKvmEnabled != false) {
                lastSentKvmEnabled = false
                native.sendCommand(.setNativeKvmEnabled(false))
            }
            return
        }

        guard native.ready else {
            kvm.setSessionConnected(false)
            if !trusted { startAxWatch() }
            return
        }

        kvm.setSessionConnected(true)
        if trusted {
            link = l10n.statusConnected
            if sendToPeer || trustChanged || lastSentKvmEnabled != true {
                lastSentKvmEnabled = true
                native.sendCommand(.setNativeKvmEnabled(true))
            }
        } else {
            kvm.resetRemoteInput()
            link = l10n.statusNeedsAccessibility
            if sendToPeer || trustChanged || lastSentKvmEnabled != false {
                lastSentKvmEnabled = false
                native.sendCommand(.setNativeKvmEnabled(false))
            }
            startAxWatch()
        }
    }

    private func handleKvmEvent(_ event: KvmEvent) {
        guard !terminating && !suspended else { return }
        let allowInput = wantKeys && axTrusted && !busy
        kvm.handle(event, allowInput: allowInput)
    }

    // MARK: - Cursor Radar & Volume

    func triggerFindHotkey() {
        let now = ProcessInfo.processInfo.systemUptime
        let doubleTap = (now - lastFindHotkeyAt) < 1.2
        lastFindHotkeyAt = now
        if !isDemo && native.ready {
            native.sendCommand(.findCursor(mode: doubleTap ? 1 : 0))
        } else {
            CursorBeacon.shared.show(centerScreen: doubleTap)
        }
    }

    func findCursor(centerPrimary: Bool) {
        if isDemo {
            CursorBeacon.shared.show(centerScreen: centerPrimary)
            return
        }
        if centerPrimary {
            if native.ready { native.sendCommand(.findCursor(mode: 2)) }
        } else if native.ready {
            native.sendCommand(.findCursor(mode: 0))
        } else {
            CursorBeacon.shared.show(centerScreen: false)
        }
    }

    func applyMaster(pct: Int, muted: Bool) {
        let clamped = max(0, min(100, pct))
        masterVolume = Double(clamped)
        masterMuted = muted
        if isDemo { return }
        suppressMacUntil = ProcessInfo.processInfo.systemUptime + 0.35
        if macOnBuiltIn {
            macDB = macVol.set(pct: clamped, muted: muted)
        }
        if syncVolume && !winHeadphones && native.ready {
            winMuted = muted
            native.sendCommand(.setVolume(percent: clamped, muted: muted))
        }
        updateAudioMix()
    }

    func toggleMute() {
        applyMaster(pct: Int(round(masterVolume)), muted: !masterMuted)
    }

    private func handleMacVolume(pct: Int, muted: Bool, onBuiltIn: Bool, db: Double) {
        macDB = db
        macOnBuiltIn = onBuiltIn
        if ProcessInfo.processInfo.systemUptime < suppressMacUntil {
            updateAudioMix()
            return
        }
        masterVolume = Double(pct)
        masterMuted = muted
        if syncVolume && onBuiltIn && !winHeadphones && native.ready {
            winMuted = muted
            native.sendCommand(.setVolume(percent: pct, muted: muted))
        }
        updateAudioMix()
    }

    private func handleWinVolume(_ event: Int) {
        guard let decoded = WireVolumeEvent.decode(Int32(event)) else { return }
        switch decoded {
        case .headphones:
            winHeadphones = true
            winMuted = false
            updateAudioMix()
        case .level(let pct, let muted):
            winHeadphones = false
            winMuted = muted
            if syncVolume && macOnBuiltIn {
                suppressMacUntil = ProcessInfo.processInfo.systemUptime + 0.35
                macDB = macVol.set(pct: pct, muted: muted)
                masterVolume = Double(pct)
                masterMuted = muted
            }
            updateAudioMix()
        }
    }

    // MARK: - Display Mode Switching

    func layoutStatus(_ event: Int) {
        dual = (event == -11)
        let extended = DisplayManager.isSharedExtended(config: profile.displays.sharedMonitor)
        if event == -12 || dual == extended {
            layout = l10n.layoutMismatch
        } else {
            layout = dual
                ? l10n.layoutDualSummary(shared: sharedDisplayLabel, ddcInput: winDDCShortLabel)
                : l10n.layoutDailySummary(shared: sharedDisplayLabel, ddcInput: macDDCShortLabel)
        }
    }

    func changeMode(toDual: Bool) {
        if isDemo {
            guard !busy else { return }
            dual = toDual
            if toDual {
                mode = 1
                direct = true
                connected = false
                label = l10n.statusDirectPlaybackActive(shared: sharedDisplayLabel)
            } else {
                direct = false
                mode = profile.audio.defaultDailyRoute
                connected = wantSound
                label = wantSound ? l10n.statusConnected : l10n.statusPaused
            }
            layout = dual
                ? l10n.layoutDualSummary(shared: sharedDisplayLabel, ddcInput: winDDCShortLabel)
                : l10n.layoutDailySummary(shared: sharedDisplayLabel, ddcInput: macDDCShortLabel)
            return
        }

        guard !busy && native.ready else { return }
        busy = true
        switching += 1
        let task = switching
        layoutError = ""
        layout = toDual ? l10n.switchingToDual : l10n.switchingToDaily
        kvm.resetRemoteInput()
        if !toDual && !wantSound { wantSound = true }
        if wantSound { stopAudio(l10n.statusSwitchingAudio) }

        if toDual {
            native.sendCommand(.switchDualDirect)
        } else {
            DisplayManager.setSharedDisplayEnabled(true, config: profile.displays.sharedMonitor, l10n: l10n) { [weak self] err in
                guard let self = self, task == self.switching, self.busy else { return }
                if let err = err {
                    self.finishSwitch(err)
                } else {
                    self.native.sendCommand(.switchDaily)
                }
            }
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 18) { [weak self] in
            if let self = self, self.busy && self.switching == task {
                self.finishSwitch(self.l10n.switchTimeout)
            }
        }
    }

    func finishSwitch(_ error: String = "") {
        busy = false
        switching += 1
        layoutError = error
        if !error.isEmpty { layout = error }
        reconcile()
    }

    func chooseAudioRoute(_ index: Int) {
        guard !busy else { return }
        if isDemo {
            if dual {
                direct = (index == 1)
                mode = index
                connected = !direct && wantSound
                label = direct
                    ? l10n.statusDirectPlaybackActive(shared: sharedDisplayLabel)
                    : (wantSound ? l10n.statusConnected : l10n.statusPaused)
            } else {
                direct = false
                mode = index
            }
            return
        }
        if dual && native.ready {
            if wantSound { stopAudio(l10n.statusSwitchingAudio) }
            native.sendCommand(index == 1 ? .routeDirectShared : .routeCaptureToMac)
        }
        mode = index
    }

    // MARK: - Startup & Reconciliation

    func begin() {
        refreshLocalHardware()
        guard !isDemo else { return }

        login = SMAppService.mainApp.status == .enabled
        if CommandLine.arguments.contains("--install-login") && !login {
            setLogin(true)
        }
        signal(SIGPIPE, SIG_IGN)
        axTrusted = AXIsProcessTrusted()
        if !axTrusted { startAxWatch() }

        let st = macVol.current()
        macDB = st.db
        masterVolume = Double(st.pct)
        masterMuted = st.muted
        macOnBuiltIn = st.onBuiltIn
        macVol.onChange = { [weak self] pct, muted, onBuiltIn, db in
            self?.handleMacVolume(pct: pct, muted: muted, onBuiltIn: onBuiltIn, db: db)
        }
        macVol.start()

        kvm.updateConfig(kvm: profile.kvm, sharedMonitor: profile.displays.sharedMonitor)
        kvm.onSendCommand = { [weak self] cmd in
            self?.native.sendCommand(cmd)
        }
        kvm.onRemoteActiveChanged = { [weak self] active in
            self?.kvmRemoteActive = active
        }

        native.onControlCode = { [weak self] event in
            self?.handleProtocolCode(event)
        }
        native.onJSONControl = { [weak self] data in
            self?.handleJSONControl(data)
        }
        native.onKvmEvent = { [weak self] event in
            self?.handleKvmEvent(event)
        }

        updateAudioMix()
        reconcile()
        startFastReconnect()

        let t = Timer.scheduledTimer(withTimeInterval: 10, repeats: true) { [weak self] _ in
            self?.reconcile()
        }
        t.tolerance = 1
        poll = t
    }

    private func handleJSONControl(_ data: Data) {
        if let caps = WireStreamParser.decodeCapabilities(from: data) {
            capabilities = caps
        }
    }

    func startFastReconnect() {
        guard !isDemo else { return }
        fastUntil = ProcessInfo.processInfo.systemUptime + 30
        guard fastPoll == nil else { return }
        let t = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] timer in
            guard let self = self else { timer.invalidate(); return }
            let done = self.terminating
                || self.suspended
                || ProcessInfo.processInfo.systemUptime > self.fastUntil
                || self.paired
            if done {
                timer.invalidate()
                if self.fastPoll === timer { self.fastPoll = nil }
                return
            }
            self.reconcile()
        }
        t.tolerance = 0.3
        fastPoll = t
    }

    func setLogin(_ enabled: Bool) {
        if isDemo {
            login = enabled
            return
        }
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            loginNote = ""
        } catch {
            loginNote = l10n.loginItemApproveHint
        }
        login = SMAppService.mainApp.status == .enabled
        if SMAppService.mainApp.status == .requiresApproval {
            loginNote = l10n.loginItemApproveHint
        }
    }

    func visible(_ show: Bool) {
        panelVisible = show
        if show {
            refreshLocalHardware()
            if !isDemo {
                login = SMAppService.mainApp.status == .enabled
                axTrusted = AXIsProcessTrusted()
                if !axTrusted { startAxWatch() }
                let st = macVol.current()
                macDB = st.db
                macOnBuiltIn = st.onBuiltIn
                if !syncVolume || !paired || winHeadphones || !macOnBuiltIn {
                    masterVolume = Double(st.pct)
                    masterMuted = st.muted
                }
                updateAudioMix()
                reconcile()
            }
            updateMeterTimer()
        } else {
            displayPoll?.invalidate()
            displayPoll = nil
        }
    }

    func updateMeterTimer() {
        displayPoll?.invalidate()
        displayPoll = nil
        guard panelVisible, advancedExpanded, connected else {
            if !isDemo && meterModel.values != [0, 0, 0, 0] {
                meterModel.values = [0, 0, 0, 0]
            }
            return
        }

        if isDemo {
            let t = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
                guard let self = self else { return }
                self.demoPhase += 0.35
                let l = Float(0.38 + 0.16 * abs(sin(self.demoPhase)))
                let r = Float(0.42 + 0.18 * abs(cos(self.demoPhase * 0.85)))
                self.meterModel.values = [l, l * 0.9, r, r * 0.92]
            }
            t.tolerance = 0.05
            displayPoll = t
            return
        }

        let t = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            guard let self = self else { return }
            let v = self.native.mix.peaks()
            if self.meterModel.values != v {
                self.meterModel.values = v
            }
        }
        t.tolerance = 0.05
        displayPoll = t
    }

    func toggleKeys() {
        wantKeys.toggle()
        profile.kvm.enabled = wantKeys
        persistProfileIfNeeded()

        if isDemo {
            link = wantKeys ? l10n.statusConnected : l10n.statusPaused
            return
        }
        if wantKeys {
            reconcile()
        } else {
            kvm.resetRemoteInput()
            if native.ready {
                native.sendCommand(.setNativeKvmEnabled(false))
            }
            link = l10n.statusPaused
            if !wantSound { resetNetwork() }
        }
    }

    func toggleAudio() {
        wantSound.toggle()
        if isDemo {
            connected = wantSound && !(dual && direct)
            label = wantSound ? l10n.statusConnected : l10n.statusPaused
            updateMeterTimer()
            return
        }
        if wantSound {
            if dual && native.ready {
                native.sendCommand(mode == 1 ? .routeDirectShared : .routeCaptureToMac)
            }
            reconcile()
        } else {
            stopAudio(l10n.statusPaused)
            if !wantKeys { resetNetwork() }
        }
    }

    private func updateActivityAssertion() {
        guard !isDemo else { return }
        let needed = !suspended && !terminating && (paired || running)
        if needed && activityToken == nil {
            activityToken = ProcessInfo.processInfo.beginActivity(
                options: [.userInitiatedAllowingIdleSystemSleep, .latencyCritical],
                reason: "CrossDesk real-time LAN audio streaming and native KVM"
            )
        } else if !needed, let token = activityToken {
            ProcessInfo.processInfo.endActivity(token)
            activityToken = nil
        }
    }

    func resetNetwork() {
        paired = false
        busy = false
        switching += 1
        layout = l10n.statusWaitingWindows
        winHeadphones = false
        winMuted = false
        cursorLocked = false
        discoveryID += 1
        discovering = false
        lastSentKvmEnabled = nil
        kvm.resetSession()
        native.close()
        updateActivityAssertion()
    }

    func reconcile() {
        guard !isDemo, !suspended, !terminating, (wantKeys || wantSound) else { return }
        let trustedNow = AXIsProcessTrusted()
        if trustedNow != axTrusted { axTrusted = trustedNow }

        let active = LocalLAN.active(preferWiredLan: profile.network.preferWiredLan)
        if active != interfaces {
            resetNetwork()
            if wantSound { stopAudio(l10n.statusSearchingLAN, signal: false) }
            interfaces = active
        }
        guard !active.isEmpty else {
            if wantSound { label = l10n.statusWaitingLAN }
            if wantKeys { link = l10n.statusWaitingLAN }
            return
        }

        if native.verifiedHost != nil {
            if busy { return }
            native.sendCommand(.ping)
            syncNativeKvmState(sendToPeer: false)
            if wantSound { syncAudio() }
            return
        }

        guard !discovering && native.candidate == nil else { return }
        if wantKeys { link = l10n.statusSearchingLAN }
        if wantSound { label = l10n.statusSearchingLAN }
        discovering = true
        let id = discoveryID
        let discoveryPort = profile.network.discoveryPort
        let controlPort = profile.network.controlPort
        let preferWired = profile.network.preferWiredLan

        DispatchQueue.global(qos: .utility).async { [weak self] in
            let host = active.lazy.compactMap { $0.discover(port: discoveryPort) }.first
            DispatchQueue.main.async {
                guard let self = self, self.discoveryID == id else { return }
                self.discovering = false
                guard !self.suspended, !self.terminating, (self.wantKeys || self.wantSound) else { return }
                guard let host = host, active == LocalLAN.active(preferWiredLan: preferWired) else { return }
                do {
                    try self.native.connect(to: host, port: controlPort)
                } catch {
                    if self.wantKeys { self.link = self.l10n.statusCheckPairingCerts }
                    if self.wantSound { self.label = self.l10n.statusCheckPairingCerts }
                }
            }
        }
    }

    func syncAudio() {
        guard !isDemo, wantSound, !suspended, !terminating, !busy else { return }
        guard native.ready else {
            label = l10n.statusWaitingWindows
            return
        }
        let hasSharedSpeaker = AudioEngine.findSharedSpeakerID(match: profile.audio.macSharedSpeakerMatch) != 0
        if let d = drivers, d.aggregate != (mode != 0 && hasSharedSpeaker) || !d.online {
            stopAudio(l10n.statusAudioChanged)
        }
        if !hasSharedSpeaker && mode != 0 && !dual {
            let waitingMsg = l10n.statusWaitingSharedInput(shared: sharedDisplayLabel, ddcInput: macDDCShortLabel)
            if running { stopAudio(waitingMsg) } else { label = waitingMsg }
            return
        }
        guard !running else { return }
        running = true
        if !direct { label = l10n.statusConnecting }
        native.sendCommand(.startAudio)
    }

    func handleProtocolCode(_ event: Int) {
        guard !terminating && !suspended else { return }
        if event <= -1000 && event >= -2100 {
            handleWinVolume(event)
            return
        }
        switch event {
        case -23:
            if paired && !busy { changeMode(toDual: !dual) }
        case -24:
            CursorBeacon.shared.show(centerScreen: false)
        case -25:
            CursorBeacon.shared.show(centerScreen: true)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self] in
                self?.kvm.resyncCursorFromSystem()
            }
        case -26:
            cursorLocked = true
        case -27:
            cursorLocked = false
        case -10, -11, -12:
            guard !busy else { return }
            let initial = !paired
            paired = true
            updateActivityAssertion()
            if layoutError.isEmpty { layoutStatus(event) }
            if initial && event == -11 { mode = 1 }
            if initial {
                native.sendCommand(.swapMacCtrlCmd(swapMacCmd))
                native.sendCommand(.requestCapabilities)
                syncNativeKvmState(sendToPeer: true)
                syncAudio()
            }
        case -20, -21:
            guard busy else { return }
            let toDual = (event == -21)
            let task = switching
            DisplayManager.setSharedDisplayEnabled(!toDual, config: profile.displays.sharedMonitor, l10n: l10n) { [weak self] err in
                guard let self = self, self.busy, task == self.switching else { return }
                self.dual = toDual
                self.mode = toDual ? 1 : self.profile.audio.defaultDailyRoute
                self.layoutStatus(toDual ? -11 : -10)
                self.finishSwitch(err ?? "")
            }
        case -13:
            finishSwitch(l10n.errWinDisplayLayout)
        case -14:
            finishSwitch(l10n.errSharedDDCRejected)
        case -15:
            finishSwitch(l10n.errWinAudioRoute)
        case -16:
            finishSwitch(l10n.errKvmSync)
        case -22:
            syncAudio()
        case -3:
            syncNativeKvmState(sendToPeer: true)
            native.sendCommand(.requestCapabilities)
        case -4:
            paired = false
            switching += 1
            busy = false
            layout = l10n.statusWaitingWindows
            winHeadphones = false
            winMuted = false
            cursorLocked = false
            lastSentKvmEnabled = nil
            kvm.resetSession()
            updateActivityAssertion()
            if wantSound { stopAudio(l10n.statusSearchingLAN, signal: false) }
            if wantKeys { link = l10n.statusSearchingLAN }
            startFastReconnect()
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in self?.reconcile() }
        case -1, -2, -6, -7:
            guard wantSound && running && !busy else { return }
            let msg: String
            switch event {
            case -1: msg = l10n.statusWinHeadphonesAudio
            case -2: msg = l10n.statusAudioInterrupted
            case -6: msg = l10n.statusDirectPlaybackActive(shared: sharedDisplayLabel)
            default: msg = l10n.statusAudioFormatMismatch
            }
            stopAudio(msg, signal: false)
            direct = (event == -6)
            if direct || event == -1 {
                waitingAudio = Timer.scheduledTimer(withTimeInterval: 2, repeats: false) { [weak self] _ in
                    self?.syncAudio()
                }
            }
        case 0:
            guard wantSound && running && drivers == nil && !busy else { return }
            if dual && mode != 0 { mode = 0 }
            let pair = mode != 0
            let matchName = profile.audio.macSharedSpeakerMatch
            if pair && AudioEngine.findSharedSpeakerID(match: matchName) == 0 {
                stopAudio(l10n.statusWaitingSharedInput(shared: sharedDisplayLabel, ddcInput: macDDCShortLabel))
                return
            }
            direct = false
            audioSetup += 1
            let task = audioSetup
            let loc = l10n
            DispatchQueue.global(qos: .userInitiated).async {
                let result = Result { try Drivers(split: pair, sharedSpeakerMatch: matchName, l10n: loc) }
                DispatchQueue.main.async {
                    guard task == self.audioSetup && self.running && self.wantSound else { return }
                    if pair != (self.mode != 0) {
                        self.stopAudio(self.l10n.statusSwitchingAudio)
                        self.syncAudio()
                        return
                    }
                    do {
                        let d = try result.get()
                        self.drivers = d
                        try d.start(self.native.mix, l10n: loc)
                        self.label = self.l10n.statusConnected
                        self.connected = true
                        self.updateActivityAssertion()
                        self.updateMeterTimer()
                    } catch {
                        self.stopAudio(String(describing: error))
                    }
                }
            }
        default:
            break
        }
    }

    func stopAudio(_ note: String, signal: Bool = true) {
        audioSetup += 1
        waitingAudio?.invalidate()
        waitingAudio = nil
        direct = false
        let active = running
        displayPoll?.invalidate()
        displayPoll = nil
        drivers?.close()
        drivers = nil
        running = false
        connected = false
        meterModel.values = [0, 0, 0, 0]
        label = note
        updateActivityAssertion()
        if signal && active && !isDemo {
            native.sendCommand(.stopAudio)
        }
    }

    func sleep() {
        guard !isDemo else { return }
        suspended = true
        fastPoll?.invalidate()
        fastPoll = nil
        resetNetwork()
        stopAudio(l10n.statusSleeping, signal: false)
        updateActivityAssertion()
    }

    func wake() {
        guard !isDemo else { return }
        suspended = false
        if !wantSound { label = l10n.statusPaused }
        reconcile()
        startFastReconnect()
    }

    func finish() {
        terminating = true
        poll?.invalidate()
        fastPoll?.invalidate()
        fastPoll = nil
        axPoll?.invalidate()
        displayPoll?.invalidate()
        guard !isDemo else { return }
        macVol.stop()
        kvm.resetSession()
        resetNetwork()
        stopAudio(l10n.statusExited, signal: false)
        updateActivityAssertion()
    }

    func playStereoTest() {
        guard connected && !testing else { return }
        testing = true
        if !isDemo {
            native.sendCommand(.playStereoTest)
        } else {
            meterModel.values = [0.82, 0.78, 0.08, 0.08]
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { [weak self] in
                self?.meterModel.values = [0.08, 0.08, 0.84, 0.80]
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
            self?.testing = false
            if self?.isDemo == true {
                self?.meterModel.values = [0.46, 0.38, 0.54, 0.49]
            }
        }
    }
}
