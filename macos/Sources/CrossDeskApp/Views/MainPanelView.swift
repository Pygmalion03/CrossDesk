import SwiftUI
import AppKit
import CrossDeskCore

struct MainPanelView: View {
    @ObservedObject var controller: Controller
    var onOpenSetup: () -> Void
    var onHide: () -> Void
    var onQuit: () -> Void

    @Environment(\.colorScheme) private var scheme

    private var l10n: L10n { controller.l10n }
    private var macAccent: Color { CrossDeskTheme.macAccent(scheme) }
    private var winAccent: Color { CrossDeskTheme.winAccent(scheme) }
    private var amber: Color { CrossDeskTheme.amber(scheme) }

    private var masterVolumeBinding: Binding<Double> {
        Binding(
            get: { controller.masterVolume },
            set: { v in controller.applyMaster(pct: Int(round(v)), muted: false) }
        )
    }

    private var gainBinding: Binding<Double> {
        Binding(get: { controller.volume }, set: { controller.volume = round($0) })
    }

    private var panBinding: Binding<Double> {
        Binding(get: { controller.pan }, set: { controller.pan = round($0 * 50) / 50 })
    }

    private var boostBinding: Binding<Double> {
        Binding(get: { controller.boost }, set: { controller.boost = round($0) })
    }

    private var peerStatusColor: Color {
        if controller.paired { return winAccent }
        return CrossDeskTheme.secondary(scheme)
    }

    private var peerStatusText: String {
        if controller.isDemo {
            return "\(l10n.demoBadge) · \(l10n.statusConnected)"
        }
        return controller.paired ? l10n.statusConnected : controller.link
    }

    private var kvmBadgeColor: Color {
        if controller.link == l10n.statusConnected { return winAccent }
        if controller.link == l10n.statusNeedsAccessibility { return amber }
        return CrossDeskTheme.secondary(scheme)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            topBar

            if !controller.axTrusted && !controller.isDemo {
                accessibilityBanner
            }

            DeskTopologyView(controller: controller)

            unifiedVolumeSection

            windowsAudioSection

            kvmRadarSection

            footerSection
        }
        .padding(16)
        .frame(width: 520)
        .background(CrossDeskTheme.canvas(scheme))
        .tint(macAccent)
    }

    // MARK: - Top Bar
    private var topBar: some View {
        HStack(spacing: 10) {
            CrossDeskMark(size: 26)

            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    Text(l10n.appName)
                        .font(.system(size: 15.5, weight: .semibold))
                        .foregroundStyle(CrossDeskTheme.ink(scheme))
                    if l10n.isChinese {
                        Text(l10n.appTitleChinese)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(CrossDeskTheme.secondary(scheme))
                    }
                }
                HStack(spacing: 5) {
                    Circle()
                        .fill(peerStatusColor)
                        .frame(width: 6.5, height: 6.5)
                    Text(peerStatusText)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(CrossDeskTheme.secondary(scheme))
                }
            }

            Spacer()

            if !controller.statusToast.isEmpty {
                Text(controller.statusToast)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(winAccent)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(winAccent.opacity(0.12), in: Capsule())
            }

            Button {
                controller.toggleLanguage()
            } label: {
                Text(l10n.languageBadge)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(CrossDeskTheme.ink(scheme))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(CrossDeskTheme.surface(scheme), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .strokeBorder(CrossDeskTheme.border(scheme), lineWidth: 1)
                    )
            }
            .buttonStyle(.plain)

            Button {
                onOpenSetup()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "slider.horizontal.3")
                        .font(.system(size: 11.5, weight: .semibold))
                    Text(l10n.setupButton)
                        .font(.system(size: 11.5, weight: .semibold))
                }
                .foregroundStyle(CrossDeskTheme.ink(scheme))
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(CrossDeskTheme.surface(scheme), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .strokeBorder(CrossDeskTheme.border(scheme), lineWidth: 1)
                )
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: - Accessibility Banner
    private var accessibilityBanner: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.shield.fill")
                .font(.system(size: 17))
                .foregroundStyle(amber)
                .padding(.top, 2)
            VStack(alignment: .leading, spacing: 6) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(l10n.axTitle)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(CrossDeskTheme.ink(scheme))
                    Text(l10n.axBody)
                        .font(.system(size: 11))
                        .foregroundStyle(CrossDeskTheme.secondary(scheme))
                        .fixedSize(horizontal: false, vertical: true)
                }

                HStack(spacing: 8) {
                    Button(l10n.axButton) {
                        controller.requestAccessibility()
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(amber)
                    .controlSize(.small)

                    Button(l10n.restartShortButton) {
                        controller.relaunchApp()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(10)
        .background(amber.opacity(scheme == .dark ? 0.16 : 0.10), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .strokeBorder(amber.opacity(0.35), lineWidth: 1)
        )
    }

    // MARK: - Unified Master Volume
    private var unifiedVolumeSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: controller.masterMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(macAccent)
                    .frame(width: 18)
                Text(l10n.volumeHeading)
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(CrossDeskTheme.ink(scheme))
                Spacer()
                Toggle(l10n.volumeSyncToggle, isOn: $controller.syncVolume)
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    .font(.system(size: 11.5))
                    .foregroundStyle(CrossDeskTheme.secondary(scheme))
            }

            HStack(spacing: 10) {
                Button {
                    controller.toggleMute()
                } label: {
                    Image(systemName: controller.masterMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                        .font(.system(size: 12.5))
                        .frame(width: 22, height: 18)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .help(controller.masterMuted ? l10n.unmuteTooltip : l10n.muteTooltip)

                Slider(value: masterVolumeBinding, in: 0...100)
                    .disabled(controller.busy)

                Text(controller.masterMuted ? l10n.mutedLabel : "\(Int(round(controller.masterVolume)))%")
                    .font(.system(size: 12.5, weight: .semibold, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(controller.masterMuted ? amber : CrossDeskTheme.ink(scheme))
                    .frame(width: 48, alignment: .trailing)
            }

            Text(controller.volumeHint)
                .font(.system(size: 11))
                .foregroundStyle(CrossDeskTheme.secondary(scheme))
                .fixedSize(horizontal: false, vertical: true)
        }
        .crossDeskCard(padding: 13, radius: 11)
    }

    // MARK: - Windows Audio & Split Stereo
    private var windowsAudioSection: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                Image(systemName: "hifispeaker.2.fill")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(winAccent)
                    .frame(width: 18)
                Text(l10n.audioHeading)
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(CrossDeskTheme.ink(scheme))
                Spacer()
                Button(controller.wantSound ? l10n.pauseForwarding : l10n.resumeForwarding) {
                    controller.toggleAudio()
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(controller.dual && controller.direct)
            }

            Picker(
                "",
                selection: Binding(
                    get: { controller.direct ? 1 : controller.mode },
                    set: { controller.chooseAudioRoute($0) }
                )
            ) {
                ForEach(0..<(controller.dual ? 2 : 3), id: \.self) { index in
                    let title: String = {
                        if index == 1 && controller.dual {
                            return "\(controller.sharedDisplayLabel) \(l10n.directSuffix)"
                        }
                        return controller.routeNames[index]
                    }()
                    Text(title).tag(index)
                }
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            .controlSize(.regular)
            .disabled(controller.busy)

            Text(controller.audioRouteDescription)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(CrossDeskTheme.ink(scheme))
                .fixedSize(horizontal: false, vertical: true)

            HStack {
                statusBadge(
                    color: (controller.connected || controller.direct) ? winAccent : CrossDeskTheme.secondary(scheme),
                    text: controller.label
                )
                Spacer()
                Button(controller.testing ? l10n.testingStereoButton : l10n.testStereoButton) {
                    controller.playStereoTest()
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(!controller.connected || controller.testing)
            }

            DisclosureGroup(isExpanded: $controller.advancedExpanded) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        Text(l10n.relativeGainLabel)
                            .font(.system(size: 11.5))
                            .foregroundStyle(CrossDeskTheme.secondary(scheme))
                            .frame(width: 128, alignment: .leading)
                        Slider(value: gainBinding, in: 0...100)
                        Text("\(Int(controller.volume))%")
                            .font(.system(size: 11.5, design: .monospaced))
                            .monospacedDigit()
                            .frame(width: 40, alignment: .trailing)
                    }

                    HStack(spacing: 8) {
                        Text(l10n.panLeftLabel)
                            .font(.system(size: 11.5))
                            .foregroundStyle(CrossDeskTheme.secondary(scheme))
                        Slider(value: panBinding, in: -1...1)
                        Text(l10n.panRightLabel)
                            .font(.system(size: 11.5))
                            .foregroundStyle(CrossDeskTheme.secondary(scheme))
                        Button(l10n.centerButton) { controller.pan = 0 }
                            .controlSize(.small)
                    }
                    .disabled(controller.mode != 2)

                    HStack(spacing: 8) {
                        Text(l10n.rightBoostLabel)
                            .font(.system(size: 11.5))
                            .foregroundStyle(CrossDeskTheme.secondary(scheme))
                            .frame(width: 114, alignment: .leading)
                        Slider(value: boostBinding, in: 0...12)
                        Text("+\(Int(controller.boost)) dB")
                            .font(.system(size: 11.5, design: .monospaced))
                            .monospacedDigit()
                            .frame(width: 44, alignment: .trailing)
                        Button(l10n.resetZeroButton) { controller.boost = 0 }
                            .controlSize(.small)
                    }
                    .disabled(controller.mode != 2)

                    MeterBarsView(
                        meter: controller.meterModel,
                        leftLabel: controller.sharedDisplayLabel,
                        rightLabel: controller.macRightSpeakerLabel
                    )

                    HStack(spacing: 8) {
                        Text(l10n.bufferLabel)
                            .font(.system(size: 11.5))
                            .foregroundStyle(CrossDeskTheme.secondary(scheme))
                        Picker("", selection: $controller.buffer) {
                            Text(l10n.latencyLow).tag(24)
                            Text(l10n.latencyBalanced).tag(48)
                            Text(l10n.latencyStable).tag(96)
                        }
                        .labelsHidden()
                        .pickerStyle(.segmented)
                        .controlSize(.small)
                    }
                }
                .padding(.top, 8)
                .disabled(controller.direct || controller.busy)
            } label: {
                Text(l10n.advancedCalibrationTitle)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(CrossDeskTheme.secondary(scheme))
            }
        }
        .crossDeskCard(padding: 13, radius: 11)
    }

    // MARK: - Built-in KVM, Clipboard & Cursor Radar
    private var kvmRadarSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "cursorarrow.motionlines")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(macAccent)
                    .frame(width: 18)
                Text(l10n.kvmHeading)
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(CrossDeskTheme.ink(scheme))
                    .layoutPriority(1)
                statusBadge(color: kvmBadgeColor, text: controller.link)
                Spacer(minLength: 4)
                Button(l10n.findCursorButton) {
                    controller.findCursor(centerPrimary: false)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)

                Button(controller.wantKeys ? l10n.disconnectKeys : l10n.connectKeys) {
                    controller.toggleKeys()
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }

            if controller.cursorLocked {
                HStack(spacing: 6) {
                    Image(systemName: "lock.fill")
                        .font(.system(size: 11, weight: .semibold))
                    Text(l10n.cursorLockedBanner)
                        .font(.system(size: 11.5, weight: .semibold))
                }
                .foregroundStyle(amber)
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(amber.opacity(scheme == .dark ? 0.16 : 0.10), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            }

            HStack(spacing: 14) {
                Toggle(l10n.clipboardSyncLabel, isOn: $controller.clipboardSync)
                    .toggleStyle(.checkbox)
                    .controlSize(.small)
                    .font(.system(size: 11.5))

                Toggle(l10n.swapCtrlCmdShortLabel, isOn: $controller.swapMacCmd)
                    .toggleStyle(.checkbox)
                    .controlSize(.small)
                    .font(.system(size: 11.5))

                Spacer()

                Button(l10n.centerPrimaryButton) {
                    controller.findCursor(centerPrimary: true)
                }
                .buttonStyle(.link)
                .font(.system(size: 11.5, weight: .medium))
                .disabled(!controller.paired)
            }

            Text(l10n.shortcutLegend)
                .font(.system(size: 10.5))
                .foregroundStyle(CrossDeskTheme.secondary(scheme))
                .lineLimit(1)
                .minimumScaleFactor(0.85)
        }
        .crossDeskCard(padding: 13, radius: 11)
    }

    // MARK: - Footer
    private var footerSection: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 8) {
                Toggle(
                    l10n.launchAtLogin,
                    isOn: Binding(get: { controller.login }, set: { controller.setLogin($0) })
                )
                .toggleStyle(.checkbox)
                .controlSize(.small)
                .font(.system(size: 11.5))

                Spacer()

                Button(l10n.setupButton) {
                    onOpenSetup()
                }
                .controlSize(.small)

                Button(l10n.hideButton) {
                    onHide()
                }
                .keyboardShortcut(.cancelAction)
                .controlSize(.small)

                Button(l10n.quitButton) {
                    onQuit()
                }
                .controlSize(.small)
            }

            Text(
                controller.loginNote.isEmpty
                    ? (controller.axTrusted && controller.wantKeys ? l10n.footerNativeActive : l10n.footerStandardNote)
                    : controller.loginNote
            )
            .font(.system(size: 10.5))
            .foregroundStyle(CrossDeskTheme.secondary(scheme))
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 2)
    }

    private func statusBadge(color: Color, text: String) -> some View {
        HStack(spacing: 5) {
            Circle()
                .fill(color)
                .frame(width: 6.5, height: 6.5)
            Text(text)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(CrossDeskTheme.secondary(scheme))
                .lineLimit(1)
                .truncationMode(.tail)
        }
    }
}
