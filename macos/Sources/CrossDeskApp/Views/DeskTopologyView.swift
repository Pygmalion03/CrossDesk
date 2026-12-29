import SwiftUI
import CrossDeskCore

/// Interactive architectural 3-display desk topology canvas with live ownership accents,
/// DDC/CI input indicators, directional cursor-flow arrows, and integrated one-click mode switch.
struct DeskTopologyView: View {
    @ObservedObject var controller: Controller
    @Environment(\.colorScheme) private var scheme

    private var macAccent: Color { CrossDeskTheme.macAccent(scheme) }
    private var winAccent: Color { CrossDeskTheme.winAccent(scheme) }
    private var amber: Color { CrossDeskTheme.amber(scheme) }
    private var l10n: L10n { controller.l10n }

    private var sharedIsWindows: Bool { controller.dual }
    private var sharedAccent: Color { sharedIsWindows ? winAccent : macAccent }
    private var sharedDDC: String { sharedIsWindows ? controller.winDDCShortLabel : controller.macDDCShortLabel }
    private var sharedCarriesAudio: Bool {
        if controller.dual {
            return controller.direct
        }
        return controller.wantSound && (controller.mode == 1 || controller.mode == 2)
    }
    private var macCarriesAudio: Bool {
        if controller.dual {
            return controller.wantSound && !controller.direct
        }
        return controller.wantSound && (controller.mode == 0 || controller.mode == 2)
    }

    var body: some View {
        VStack(spacing: 12) {
            // Section header
            HStack(alignment: .center, spacing: 8) {
                Text(l10n.deskModeHeading)
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(CrossDeskTheme.ink(scheme))
                Spacer()
                if controller.busy {
                    ProgressView().controlSize(.small)
                }
                Text(controller.layout)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(controller.layoutError.isEmpty ? CrossDeskTheme.secondary(scheme) : amber)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }

            // Architectural 3-display visual stage
            ZStack(alignment: .bottom) {
                // Desk horizon plane
                Rectangle()
                    .fill(CrossDeskTheme.border(scheme))
                    .frame(height: 1)
                    .padding(.horizontal, 6)
                    .offset(y: -1)

                HStack(alignment: .bottom, spacing: 0) {
                    // 1. Shared Left Monitor
                    monitorDisplay(
                        title: controller.sharedDisplayLabel,
                        osTag: sharedIsWindows ? l10n.winTag : l10n.macTag,
                        bottomMeta: sharedDDC,
                        accent: sharedAccent,
                        width: 128,
                        height: 80,
                        showAudioWave: sharedCarriesAudio,
                        isPrimary: false
                    )

                    // Edge Flow 1: Shared <-> Windows Primary
                    edgeBridge(
                        isCrossOS: !sharedIsWindows,
                        isLocked: controller.cursorLocked && !sharedIsWindows,
                        isKvmPaused: !controller.wantKeys && !sharedIsWindows,
                        leftColor: sharedAccent,
                        rightColor: winAccent
                    )
                    .padding(.bottom, 38)

                    // 2. Windows Primary Monitor
                    monitorDisplay(
                        title: controller.windowsPrimaryLabel,
                        osTag: l10n.winTag,
                        bottomMeta: l10n.primaryBadge,
                        accent: winAccent,
                        width: 144,
                        height: 90,
                        showAudioWave: false,
                        isPrimary: true
                    )

                    // Edge Flow 2: Windows Primary <-> MacBook
                    edgeBridge(
                        isCrossOS: true,
                        isLocked: controller.cursorLocked,
                        isKvmPaused: !controller.wantKeys,
                        leftColor: winAccent,
                        rightColor: macAccent
                    )
                    .padding(.bottom, 30)

                    // 3. MacBook Built-in Display
                    macBookDisplay(
                        title: controller.macBuiltInLabel,
                        osTag: l10n.macTag,
                        accent: macAccent,
                        showAudioWave: macCarriesAudio
                    )
                }
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 2)
                .padding(.top, 4)
                .padding(.bottom, 2)
            }
            .padding(.vertical, 10)
            .padding(.horizontal, 8)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(CrossDeskTheme.subtle(scheme).opacity(scheme == .dark ? 0.65 : 0.72))
            )

            // Integrated one-click mode switch
            HStack(spacing: 10) {
                modeSwitchButton(
                    isDual: false,
                    title: l10n.dailyModeTitle,
                    subtitle: l10n.dailyModeSubtitle(shared: controller.sharedDisplayLabel, ddcInput: controller.macDDCShortLabel),
                    accent: macAccent
                )
                modeSwitchButton(
                    isDual: true,
                    title: l10n.dualModeTitle,
                    subtitle: l10n.dualModeSubtitle(shared: controller.sharedDisplayLabel, ddcInput: controller.winDDCShortLabel),
                    accent: winAccent
                )
            }
            .disabled(!controller.paired || controller.busy)
        }
        .crossDeskCard(padding: 13, radius: 11)
    }

    @ViewBuilder
    private func monitorDisplay(
        title: String,
        osTag: String,
        bottomMeta: String,
        accent: Color,
        width: CGFloat,
        height: CGFloat,
        showAudioWave: Bool,
        isPrimary: Bool
    ) -> some View {
        VStack(spacing: 0) {
            // Monitor bezel + screen canvas
            ZStack {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                accent.opacity(scheme == .dark ? 0.24 : 0.14),
                                accent.opacity(scheme == .dark ? 0.10 : 0.05)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .strokeBorder(accent.opacity(scheme == .dark ? 0.85 : 0.78), lineWidth: isPrimary ? 1.8 : 1.5)

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 4) {
                        Circle()
                            .fill(accent)
                            .frame(width: 5.5, height: 5.5)
                        Text(osTag)
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(accent)
                        Spacer(minLength: 2)
                        if showAudioWave {
                            Image(systemName: "speaker.wave.2.fill")
                                .font(.system(size: 8.5, weight: .semibold))
                                .foregroundStyle(accent.opacity(0.9))
                        }
                    }

                    Spacer(minLength: 2)

                    Text(title)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(CrossDeskTheme.ink(scheme))
                        .lineLimit(1)
                        .truncationMode(.tail)

                    HStack(spacing: 4) {
                        Text(bottomMeta)
                            .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                            .foregroundStyle(CrossDeskTheme.secondary(scheme))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(
                                RoundedRectangle(cornerRadius: 4, style: .continuous)
                                    .fill(CrossDeskTheme.surface(scheme).opacity(scheme == .dark ? 0.85 : 0.92))
                            )
                        Spacer(minLength: 0)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 7)
            }
            .frame(width: width, height: height)

            // Stand neck
            Rectangle()
                .fill(CrossDeskTheme.border(scheme))
                .frame(width: 14, height: 10)

            // Stand base
            RoundedRectangle(cornerRadius: 2, style: .continuous)
                .fill(CrossDeskTheme.secondary(scheme).opacity(0.42))
                .frame(width: 44, height: 3.5)
        }
        .animation(.easeInOut(duration: 0.22), value: sharedIsWindows)
    }

    @ViewBuilder
    private func macBookDisplay(
        title: String,
        osTag: String,
        accent: Color,
        showAudioWave: Bool
    ) -> some View {
        VStack(spacing: 0) {
            ZStack(alignment: .top) {
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                accent.opacity(scheme == .dark ? 0.24 : 0.14),
                                accent.opacity(scheme == .dark ? 0.10 : 0.05)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .strokeBorder(accent.opacity(scheme == .dark ? 0.85 : 0.78), lineWidth: 1.5)

                // Subtle camera notch
                UnevenRoundedRectangle(
                    topLeadingRadius: 0,
                    bottomLeadingRadius: 3,
                    bottomTrailingRadius: 3,
                    topTrailingRadius: 0
                )
                .fill(CrossDeskTheme.border(scheme))
                .frame(width: 18, height: 3.5)

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 3) {
                        Circle()
                            .fill(accent)
                            .frame(width: 5, height: 5)
                        Text(osTag)
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(accent)
                        Spacer(minLength: 2)
                        if showAudioWave {
                            Image(systemName: "speaker.wave.2.fill")
                                .font(.system(size: 8, weight: .semibold))
                                .foregroundStyle(accent.opacity(0.9))
                        }
                    }

                    Spacer(minLength: 2)

                    Text(title)
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(CrossDeskTheme.ink(scheme))
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
                .padding(.horizontal, 7)
                .padding(.top, 7)
                .padding(.bottom, 6)
            }
            .frame(width: 96, height: 62)

            // Laptop deck / keyboard base
            UnevenRoundedRectangle(
                topLeadingRadius: 1,
                bottomLeadingRadius: 4,
                bottomTrailingRadius: 4,
                topTrailingRadius: 1
            )
            .fill(CrossDeskTheme.secondary(scheme).opacity(0.45))
            .frame(width: 108, height: 4.5)
            .padding(.top, 1)
        }
    }

    @ViewBuilder
    private func edgeBridge(
        isCrossOS: Bool,
        isLocked: Bool,
        isKvmPaused: Bool = false,
        leftColor: Color,
        rightColor: Color
    ) -> some View {
        VStack(spacing: 2) {
            if isLocked {
                Image(systemName: "lock.fill")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(amber)
            } else {
                Image(systemName: isCrossOS ? "arrow.left.and.right" : "link")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(
                        LinearGradient(
                            colors: [leftColor, rightColor],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .opacity(isKvmPaused ? 0.35 : 1.0)
            }
            RoundedRectangle(cornerRadius: 1)
                .fill(
                    isLocked
                        ? amber.opacity(0.55)
                        : (isCrossOS ? CrossDeskTheme.border(scheme) : rightColor.opacity(0.5))
                )
                .frame(width: 16, height: 1.5)
                .opacity(isKvmPaused ? 0.45 : 1.0)
        }
        .frame(width: 22)
    }

    @ViewBuilder
    private func modeSwitchButton(
        isDual: Bool,
        title: String,
        subtitle: String,
        accent: Color
    ) -> some View {
        let isActive = controller.dual == isDual && controller.paired && controller.layoutError.isEmpty
        Button {
            controller.changeMode(toDual: isDual)
        } label: {
            HStack(spacing: 8) {
                Circle()
                    .fill(isActive ? accent : CrossDeskTheme.border(scheme))
                    .frame(width: 7.5, height: 7.5)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(isActive ? CrossDeskTheme.ink(scheme) : CrossDeskTheme.secondary(scheme))
                    Text(subtitle)
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(isActive ? accent : CrossDeskTheme.secondary(scheme))
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(isActive ? accent.opacity(scheme == .dark ? 0.16 : 0.10) : CrossDeskTheme.subtle(scheme).opacity(0.55))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(isActive ? accent.opacity(0.85) : CrossDeskTheme.border(scheme), lineWidth: isActive ? 1.4 : 1)
            )
        }
        .buttonStyle(.plain)
    }
}
