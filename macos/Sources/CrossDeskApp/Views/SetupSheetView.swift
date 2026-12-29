import SwiftUI
import AppKit
import CrossDeskCore

enum SetupTab: String, CaseIterable, Identifiable {
    case displays
    case audio
    case kvm
    case pairing

    var id: String { rawValue }
}

struct SetupSheetView: View {
    @ObservedObject var controller: Controller
    var onClose: () -> Void

    @State private var draft: DeskProfile
    @State private var selectedTab: SetupTab
    @State private var copiedCommand: Bool = false
    @Environment(\.colorScheme) private var scheme

    init(controller: Controller, initialTab: SetupTab = .displays, onClose: @escaping () -> Void) {
        self.controller = controller
        self.onClose = onClose
        _draft = State(initialValue: controller.profile)
        _selectedTab = State(initialValue: initialTab)
    }

    private var l10n: L10n { L10n(language: draft.appLanguage) }
    private var macAccent: Color { CrossDeskTheme.macAccent(scheme) }
    private var winAccent: Color { CrossDeskTheme.winAccent(scheme) }
    private var amber: Color { CrossDeskTheme.amber(scheme) }

    private var pairingCommand: String {
        "python3 tools/crossdesk-pair.py init-mac && python3 tools/crossdesk-pair.py import-server CrossDeskServer.cer"
    }

    private var sensitivityBinding: Binding<Double> {
        Binding(
            get: { min(2.0, max(0.5, draft.kvm.mouseSensitivity)) },
            set: { draft.kvm.mouseSensitivity = (round($0 * 20) / 20) }
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Header
            HStack(spacing: 10) {
                CrossDeskMark(size: 24)
                VStack(alignment: .leading, spacing: 1) {
                    Text(l10n.setupTitle)
                        .font(.system(size: 15.5, weight: .semibold))
                        .foregroundStyle(CrossDeskTheme.ink(scheme))
                    Text(l10n.edgeOverlapHint(
                        percent: draft.builtInEdgePercent,
                        macH: draft.displays.sharedMonitor.macBuiltInLogicalHeight,
                        sharedH: draft.displays.sharedMonitor.sharedLogicalHeight
                    ))
                    .font(.system(size: 11))
                    .foregroundStyle(CrossDeskTheme.secondary(scheme))
                }
                Spacer()
                Button {
                    controller.refreshLocalHardware()
                    controller.requestWindowsCapabilities()
                } label: {
                    Label(l10n.refreshHardware, systemImage: "arrow.clockwise")
                        .font(.system(size: 11.5, weight: .medium))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }

            // Tab selector
            Picker("", selection: $selectedTab) {
                Text(l10n.tabDisplays).tag(SetupTab.displays)
                Text(l10n.tabAudio).tag(SetupTab.audio)
                Text(l10n.tabKVM).tag(SetupTab.kvm)
                Text(l10n.tabPairing).tag(SetupTab.pairing)
            }
            .labelsHidden()
            .pickerStyle(.segmented)

            // Active tab content
            Group {
                switch selectedTab {
                case .displays:
                    displaysTab
                case .audio:
                    audioTab
                case .kvm:
                    kvmTab
                case .pairing:
                    pairingTab
                }
            }

            // Bottom action bar
            HStack(spacing: 8) {
                if controller.isDemo {
                    Text(l10n.demoBadge)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(CrossDeskTheme.secondary(scheme))
                }
                Spacer()
                Button(l10n.cancelButton) {
                    onClose()
                }
                .keyboardShortcut(.cancelAction)

                Button(l10n.saveOnlyButton) {
                    controller.saveProfile(draft, pushToWindows: false)
                    onClose()
                }

                Button {
                    controller.saveProfile(draft, pushToWindows: true)
                    onClose()
                } label: {
                    Text(l10n.saveAndSyncButton)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 5)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill((!controller.paired && !controller.isDemo) ? macAccent.opacity(0.45) : macAccent)
                        )
                }
                .buttonStyle(.plain)
                .disabled(!controller.paired && !controller.isDemo)
            }
        }
        .padding(16)
        .frame(width: 560)
        .background(CrossDeskTheme.canvas(scheme))
        .tint(macAccent)
        .onAppear {
            controller.refreshLocalHardware()
            if controller.paired && controller.capabilities == nil {
                controller.requestWindowsCapabilities()
            }
        }
    }

    // MARK: - Displays Tab
    private var displaysTab: some View {
        VStack(alignment: .leading, spacing: 10) {
            // Shared Monitor Card
            VStack(alignment: .leading, spacing: 8) {
                sectionHeader(title: l10n.sectionSharedMonitor, color: macAccent)

                formRow(label: l10n.fieldDisplayLabel) {
                    TextField("Studio 27\" QHD", text: $draft.displays.sharedMonitor.label)
                        .textFieldStyle(.roundedBorder)
                }

                formRow(label: l10n.fieldMacDisplayPicker) {
                    Picker("", selection: Binding(
                        get: {
                            controller.detectedMacDisplays.first(where: {
                                !$0.isBuiltIn &&
                                $0.vendorId == draft.displays.sharedMonitor.macVendorId &&
                                $0.modelId == draft.displays.sharedMonitor.macModelId
                            })?.id ?? 0
                        },
                        set: { selectedID in
                            if let info = controller.detectedMacDisplays.first(where: { $0.id == selectedID }) {
                                draft.displays.sharedMonitor.macVendorId = info.vendorId
                                draft.displays.sharedMonitor.macModelId = info.modelId
                                draft.displays.sharedMonitor.macDisplayNameMatch = info.name
                                if draft.displays.sharedMonitor.label == "Shared Monitor" || draft.displays.sharedMonitor.label.isEmpty {
                                    draft.displays.sharedMonitor.label = info.name
                                }
                                if info.logicalHeight > 0 {
                                    draft.displays.sharedMonitor.sharedLogicalHeight = info.logicalHeight
                                }
                            } else {
                                draft.displays.sharedMonitor.macVendorId = 0
                                draft.displays.sharedMonitor.macModelId = 0
                            }
                            if let builtIn = controller.detectedMacDisplays.first(where: { $0.isBuiltIn }), builtIn.logicalHeight > 0 {
                                draft.displays.sharedMonitor.macBuiltInLogicalHeight = builtIn.logicalHeight
                            }
                        }
                    )) {
                        Text(l10n.noneSelected).tag(CGDirectDisplayID(0))
                        ForEach(controller.detectedMacDisplays.filter { !$0.isBuiltIn }) { disp in
                            Text("\(disp.name) · \(disp.resolutionSummary) (\(disp.hardwareTag))")
                                .tag(disp.id)
                        }
                    }
                    .labelsHidden()
                }

                formRow(label: l10n.fieldWinDisplayPicker) {
                    Picker("", selection: Binding(
                        get: {
                            let target = draft.displays.sharedMonitor.windowsHardwareIdMatch
                            guard !target.isEmpty else { return "" }
                            return controller.capabilities?.displays.first(where: {
                                $0.hardwareId.localizedCaseInsensitiveContains(target) ||
                                $0.friendlyName.localizedCaseInsensitiveContains(target)
                            })?.id ?? ""
                        },
                        set: { selectedID in
                            if let info = controller.capabilities?.displays.first(where: { $0.id == selectedID }) {
                                draft.displays.sharedMonitor.windowsHardwareIdMatch = shortHardwareToken(info.hardwareId)
                                draft.displays.sharedMonitor.windowsMonitorNameMatch = info.friendlyName
                            }
                        }
                    )) {
                        Text(l10n.noneSelected).tag("")
                        ForEach(controller.capabilities?.displays ?? []) { disp in
                            Text("\(disp.friendlyName) · \(disp.resolutionSummary)\(disp.ddcSupported ? " · DDC" : "")")
                                .tag(disp.id)
                        }
                    }
                    .labelsHidden()
                }

                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(l10n.fieldDDCMacInput)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(CrossDeskTheme.secondary(scheme))
                        ddcPicker(selection: $draft.displays.sharedMonitor.ddcMacInputCode)
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text(l10n.fieldDDCWinInput)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(CrossDeskTheme.secondary(scheme))
                        ddcPicker(selection: $draft.displays.sharedMonitor.ddcWindowsInputCode)
                    }
                }

                formRow(label: l10n.fieldDualPosition) {
                    Picker("", selection: $draft.displays.sharedMonitor.positionInDualMode) {
                        Text(l10n.positionLeft).tag("left")
                        Text(l10n.positionRight).tag("right")
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .controlSize(.small)
                }
            }
            .crossDeskCard(padding: 12, radius: 10)

            // Windows Primary & Mac Built-in
            VStack(alignment: .leading, spacing: 8) {
                sectionHeader(title: l10n.sectionWindowsPrimary, color: winAccent)

                formRow(label: l10n.fieldDisplayLabel) {
                    TextField("ProDisplay 27\" 4K", text: $draft.displays.windowsPrimary.label)
                        .textFieldStyle(.roundedBorder)
                }

                formRow(label: l10n.fieldWinDisplayPicker) {
                    Picker("", selection: Binding(
                        get: {
                            let target = draft.displays.windowsPrimary.windowsHardwareIdMatch
                            guard !target.isEmpty else { return "" }
                            return controller.capabilities?.displays.first(where: {
                                $0.hardwareId.localizedCaseInsensitiveContains(target) ||
                                $0.friendlyName.localizedCaseInsensitiveContains(target)
                            })?.id ?? ""
                        },
                        set: { selectedID in
                            if let info = controller.capabilities?.displays.first(where: { $0.id == selectedID }) {
                                draft.displays.windowsPrimary.label = info.friendlyName
                                draft.displays.windowsPrimary.windowsHardwareIdMatch = shortHardwareToken(info.hardwareId)
                                draft.displays.windowsPrimary.windowsMonitorNameMatch = info.friendlyName
                            }
                        }
                    )) {
                        Text(l10n.noneSelected).tag("")
                        ForEach(controller.capabilities?.displays ?? []) { disp in
                            Text("\(disp.friendlyName) · \(disp.resolutionSummary)\(disp.isPrimary ? " ★" : "")")
                                .tag(disp.id)
                        }
                    }
                    .labelsHidden()
                }

                formRow(label: l10n.sectionMacBuiltIn) {
                    TextField("MacBook", text: $draft.displays.macBuiltIn.label)
                        .textFieldStyle(.roundedBorder)
                }
            }
            .crossDeskCard(padding: 12, radius: 10)
        }
    }

    // MARK: - Audio Tab
    private var audioTab: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 8) {
                sectionHeader(title: l10n.sectionMacAudio, color: macAccent)

                formRow(label: l10n.fieldMacSharedSpeaker) {
                    Picker("", selection: $draft.audio.macSharedSpeakerMatch) {
                        Text(l10n.noneSelected).tag("")
                        ForEach(controller.detectedMacAudioOutputs.filter { !$0.isBuiltIn }) { dev in
                            Text("\(dev.name) (\(Int(dev.sampleRate)) Hz)").tag(dev.name)
                        }
                        if !draft.audio.macSharedSpeakerMatch.isEmpty,
                           !controller.detectedMacAudioOutputs.contains(where: { $0.name == draft.audio.macSharedSpeakerMatch }) {
                            Text(draft.audio.macSharedSpeakerMatch).tag(draft.audio.macSharedSpeakerMatch)
                        }
                    }
                    .labelsHidden()
                }

                formRow(label: l10n.fieldMacRightName) {
                    TextField("MacBook", text: $draft.audio.macRightSpeakerName)
                        .textFieldStyle(.roundedBorder)
                }

                formRow(label: l10n.fieldDefaultDailyRoute) {
                    Picker("", selection: $draft.audio.defaultDailyRoute) {
                        Text(draft.audio.macRightSpeakerName).tag(0)
                        Text(draft.displays.sharedMonitor.label).tag(1)
                        Text(l10n.splitStereoRoute).tag(2)
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .controlSize(.small)
                }
            }
            .crossDeskCard(padding: 12, radius: 10)

            VStack(alignment: .leading, spacing: 8) {
                sectionHeader(title: l10n.sectionWinAudio, color: winAccent)

                formRow(label: l10n.fieldWinCaptureEndpoint) {
                    windowsAudioEndpointPicker(matchBinding: $draft.audio.windowsCaptureEndpointMatch)
                }

                formRow(label: l10n.fieldWinDirectEndpoint) {
                    windowsAudioEndpointPicker(matchBinding: $draft.audio.windowsDirectEndpointMatch)
                }
            }
            .crossDeskCard(padding: 12, radius: 10)
        }
    }

    // MARK: - Native KVM & Hotkeys Tab
    private var kvmTab: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 9) {
                sectionHeader(title: l10n.sectionNativeKvm, color: macAccent)

                VStack(alignment: .leading, spacing: 6) {
                    Toggle(l10n.enableBuiltinKvmLabel, isOn: $draft.kvm.enabled)
                        .toggleStyle(.checkbox)
                        .controlSize(.small)
                        .font(.system(size: 12))

                    Toggle(l10n.clipboardSyncFullLabel, isOn: $draft.kvm.clipboardSync)
                        .toggleStyle(.checkbox)
                        .controlSize(.small)
                        .font(.system(size: 12))

                    Toggle(l10n.naturalScrollLabel, isOn: $draft.kvm.naturalScroll)
                        .toggleStyle(.checkbox)
                        .controlSize(.small)
                        .font(.system(size: 12))

                    Toggle(l10n.swapCtrlCmdLabel, isOn: $draft.kvm.swapMacCtrlCmd)
                        .toggleStyle(.checkbox)
                        .controlSize(.small)
                        .font(.system(size: 12))
                }

                HStack(spacing: 8) {
                    Text(l10n.mouseSensitivityLabel)
                        .font(.system(size: 12))
                        .foregroundStyle(CrossDeskTheme.secondary(scheme))
                        .frame(width: 118, alignment: .leading)
                    Slider(value: sensitivityBinding, in: 0.5...2.0, step: 0.05)
                    Text(String(format: "%.2fx", sensitivityBinding.wrappedValue))
                        .font(.system(size: 11.5, design: .monospaced))
                        .monospacedDigit()
                        .foregroundStyle(CrossDeskTheme.ink(scheme))
                        .frame(width: 44, alignment: .trailing)
                    Button("1.0x") {
                        draft.kvm.mouseSensitivity = 1.0
                    }
                    .controlSize(.small)
                }

                HStack(spacing: 12) {
                    formRow(label: l10n.fieldSwitchDelay, labelWidth: 138) {
                        TextField("90", value: $draft.kvm.switchDelayMs, format: .number.grouping(.never))
                            .textFieldStyle(.roundedBorder)
                            .monospacedDigit()
                    }
                    formRow(label: l10n.fieldCornerSize, labelWidth: 118) {
                        TextField("48", value: $draft.kvm.switchCornerSize, format: .number.grouping(.never))
                            .textFieldStyle(.roundedBorder)
                            .monospacedDigit()
                    }
                }
            }
            .crossDeskCard(padding: 12, radius: 10)

            VStack(alignment: .leading, spacing: 8) {
                sectionHeader(title: l10n.sectionNetworkPorts, color: winAccent)

                HStack(spacing: 12) {
                    portField(title: l10n.fieldControlPort, value: $draft.network.controlPort)
                    portField(title: l10n.fieldDiscoveryPort, value: $draft.network.discoveryPort)
                }

                Toggle(l10n.fieldPreferWired, isOn: $draft.network.preferWiredLan)
                    .toggleStyle(.checkbox)
                    .controlSize(.small)
                    .font(.system(size: 12))
            }
            .crossDeskCard(padding: 12, radius: 10)
        }
    }

    // MARK: - Pairing & Language Tab
    private var pairingTab: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 9) {
                HStack {
                    sectionHeader(title: l10n.sectionPairingStatus, color: controller.pairingStatus.isReady ? winAccent : amber)
                    Spacer()
                    Text(controller.pairingStatus.isReady ? l10n.pairingReadyLabel : l10n.pairingMissingLabel)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(controller.pairingStatus.isReady ? winAccent : amber)
                }

                HStack(spacing: 14) {
                    certStatusItem(name: l10n.serverCertLabel, present: controller.pairingStatus.serverCertExists)
                    certStatusItem(name: l10n.clientIdentityLabel, present: controller.pairingStatus.clientIdentityExists)
                }

                if let fp = controller.pairingStatus.serverFingerprintSHA256 {
                    Text("SHA-256: \(fp)")
                        .font(.system(size: 10.5, design: .monospaced))
                        .foregroundStyle(CrossDeskTheme.secondary(scheme))
                        .lineLimit(1)
                        .truncationMode(.middle)
                }

                Text(l10n.pairingCommandHint)
                    .font(.system(size: 11.5))
                    .foregroundStyle(CrossDeskTheme.secondary(scheme))

                HStack(spacing: 8) {
                    Text(pairingCommand)
                        .font(.system(size: 10.5, design: .monospaced))
                        .foregroundStyle(CrossDeskTheme.ink(scheme))
                        .lineLimit(2)
                        .padding(7)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(CrossDeskTheme.subtle(scheme), in: RoundedRectangle(cornerRadius: 6, style: .continuous))

                    Button(copiedCommand ? l10n.copiedBadge : l10n.copyCommandButton) {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(pairingCommand, forType: .string)
                        copiedCommand = true
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) { copiedCommand = false }
                    }
                    .controlSize(.small)
                }

                HStack {
                    Button(l10n.openPairingFolder) {
                        controller.openPairingFolder()
                    }
                    .controlSize(.small)
                    Spacer()
                }
            }
            .crossDeskCard(padding: 12, radius: 10)

            VStack(alignment: .leading, spacing: 8) {
                sectionHeader(title: l10n.sectionLanguage, color: macAccent)
                Picker("", selection: Binding(
                    get: { draft.appLanguage },
                    set: { draft.appLanguage = $0 }
                )) {
                    Text(l10n.langAuto).tag(AppLanguage.auto)
                    Text(l10n.langEnglish).tag(AppLanguage.en)
                    Text(l10n.langChinese).tag(AppLanguage.zh)
                }
                .labelsHidden()
                .pickerStyle(.segmented)
            }
            .crossDeskCard(padding: 12, radius: 10)
        }
    }

    // MARK: - Helpers
    private func sectionHeader(title: String, color: Color) -> some View {
        HStack(spacing: 6) {
            Circle().fill(color).frame(width: 6.5, height: 6.5)
            Text(title)
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(CrossDeskTheme.ink(scheme))
        }
    }

    private func formRow<Content: View>(label: String, labelWidth: CGFloat = 158, @ViewBuilder content: () -> Content) -> some View {
        HStack(spacing: 10) {
            Text(label)
                .font(.system(size: 12))
                .foregroundStyle(CrossDeskTheme.secondary(scheme))
                .frame(width: labelWidth, alignment: .leading)
            content()
        }
    }

    @ViewBuilder
    private func ddcPicker(selection: Binding<Int>) -> some View {
        HStack(spacing: 6) {
            Picker("", selection: selection) {
                ForEach(DDCInputPreset.allCases) { preset in
                    Text(preset.displayName).tag(preset.rawValue)
                }
                if DDCInputPreset(rawValue: selection.wrappedValue) == nil {
                    Text(DDCInputPreset.label(for: selection.wrappedValue)).tag(selection.wrappedValue)
                }
            }
            .labelsHidden()

            TextField("18", value: selection, format: .number)
                .textFieldStyle(.roundedBorder)
                .monospacedDigit()
                .frame(width: 44)
                .help(l10n.fieldCustomDDCCode)
        }
    }

    @ViewBuilder
    private func windowsAudioEndpointPicker(matchBinding: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            if let endpoints = controller.capabilities?.audioEndpoints, !endpoints.isEmpty {
                Picker("", selection: Binding(
                    get: {
                        let current = matchBinding.wrappedValue
                        guard !current.isEmpty else { return "" }
                        return endpoints.first(where: {
                            $0.name.localizedCaseInsensitiveContains(current)
                        })?.name ?? ""
                    },
                    set: { chosen in
                        if !chosen.isEmpty { matchBinding.wrappedValue = chosen }
                    }
                )) {
                    Text(l10n.noneSelected).tag("")
                    ForEach(endpoints) { ep in
                        Text("\(ep.name)\(ep.isDefault ? " ★" : "")").tag(ep.name)
                    }
                }
                .labelsHidden()
            }
            TextField("Endpoint name match", text: matchBinding)
                .textFieldStyle(.roundedBorder)
        }
    }

    private func portField(title: String, value: Binding<UInt16>) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.system(size: 10.5))
                .foregroundStyle(CrossDeskTheme.secondary(scheme))
                .lineLimit(1)
            TextField("24801", value: value, format: .number.grouping(.never))
                .textFieldStyle(.roundedBorder)
                .monospacedDigit()
        }
    }

    private func certStatusItem(name: String, present: Bool) -> some View {
        HStack(spacing: 6) {
            Image(systemName: present ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                .foregroundStyle(present ? winAccent : amber)
                .font(.system(size: 12))
            VStack(alignment: .leading, spacing: 1) {
                Text(name)
                    .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                    .foregroundStyle(CrossDeskTheme.ink(scheme))
                Text(present ? l10n.installedTag : l10n.missingTag)
                    .font(.system(size: 10.5))
                    .foregroundStyle(present ? winAccent : amber)
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(CrossDeskTheme.subtle(scheme), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
    }

    private func shortHardwareToken(_ fullHardwareId: String) -> String {
        let parts = fullHardwareId.split(separator: "\\")
        if parts.count >= 2 {
            return String(parts[1])
        }
        return fullHardwareId
    }
}
