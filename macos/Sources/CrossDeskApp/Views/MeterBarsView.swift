import SwiftUI

/// Precision stereo VU level bars with dynamic speaker labels from DeskProfile.
struct MeterBarsView: View {
    @ObservedObject var meter: MeterModel
    let leftLabel: String
    let rightLabel: String
    @Environment(\.colorScheme) private var scheme

    private func levelFraction(for peak: Float) -> CGFloat {
        min(1.0, max(0.0, sqrt(CGFloat(peak) * 2.8)))
    }

    @ViewBuilder
    private func channelMeter(title: String, peak: Float, tint: Color) -> some View {
        let fraction = levelFraction(for: peak)
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                Text(title)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(CrossDeskTheme.secondary(scheme))
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: 4)
                Text(peak > 0.002 ? String(format: "%.0f%%", min(100, Double(fraction) * 100)) : "0%")
                    .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(CrossDeskTheme.secondary(scheme))
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(CrossDeskTheme.subtle(scheme))
                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: [tint.opacity(0.85), tint],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: max(fraction > 0 ? 4 : 0, geo.size.width * fraction))
                        .animation(.easeOut(duration: 0.14), value: peak)
                }
            }
            .frame(height: 5.5)
        }
    }

    var body: some View {
        HStack(spacing: 16) {
            channelMeter(
                title: "L · \(leftLabel)",
                peak: max(meter.values[0], meter.values[1]),
                tint: CrossDeskTheme.winAccent(scheme)
            )
            channelMeter(
                title: "R · \(rightLabel)",
                peak: max(meter.values[2], meter.values[3]),
                tint: CrossDeskTheme.macAccent(scheme)
            )
        }
        .padding(.vertical, 2)
    }
}
