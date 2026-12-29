import SwiftUI

enum CrossDeskTheme {
    // Light palette
    static let lightCanvas = Color(red: 0xF5 / 255.0, green: 0xF6 / 255.0, blue: 0xF8 / 255.0)
    static let lightSurface = Color.white
    static let lightSubtle = Color(red: 0xEC / 255.0, green: 0xEE / 255.0, blue: 0xF2 / 255.0)
    static let lightBorder = Color(red: 0xDD / 255.0, green: 0xE1 / 255.0, blue: 0xE8 / 255.0)
    static let lightInk = Color(red: 0x11 / 255.0, green: 0x13 / 255.0, blue: 0x18 / 255.0)
    static let lightSecondary = Color(red: 0x52 / 255.0, green: 0x5B / 255.0, blue: 0x6B / 255.0)
    static let lightMacAccent = Color(red: 0x0A / 255.0, green: 0x66 / 255.0, blue: 0xC2 / 255.0)
    static let lightWinAccent = Color(red: 0x0D / 255.0, green: 0x8A / 255.0, blue: 0x6A / 255.0)
    static let lightAmber = Color(red: 0xD9 / 255.0, green: 0x77 / 255.0, blue: 0x06 / 255.0)

    // Dark palette
    static let darkCanvas = Color(red: 0x11 / 255.0, green: 0x13 / 255.0, blue: 0x17 / 255.0)
    static let darkSurface = Color(red: 0x18 / 255.0, green: 0x1B / 255.0, blue: 0x22 / 255.0)
    static let darkSubtle = Color(red: 0x21 / 255.0, green: 0x25 / 255.0, blue: 0x2F / 255.0)
    static let darkBorder = Color(red: 0x2B / 255.0, green: 0x31 / 255.0, blue: 0x3E / 255.0)
    static let darkInk = Color(red: 0xF2 / 255.0, green: 0xF4 / 255.0, blue: 0xF8 / 255.0)
    static let darkSecondary = Color(red: 0x9A / 255.0, green: 0xA3 / 255.0, blue: 0xB2 / 255.0)
    static let darkMacAccent = Color(red: 0x4D / 255.0, green: 0xA3 / 255.0, blue: 0xFF / 255.0)
    static let darkWinAccent = Color(red: 0x2D / 255.0, green: 0xD4 / 255.0, blue: 0xA8 / 255.0)
    static let darkAmber = Color(red: 0xFB / 255.0, green: 0xBF / 255.0, blue: 0x24 / 255.0)

    static func canvas(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? darkCanvas : lightCanvas
    }

    static func surface(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? darkSurface : lightSurface
    }

    static func subtle(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? darkSubtle : lightSubtle
    }

    static func border(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? darkBorder : lightBorder
    }

    static func ink(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? darkInk : lightInk
    }

    static func secondary(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? darkSecondary : lightSecondary
    }

    static func macAccent(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? darkMacAccent : lightMacAccent
    }

    static func winAccent(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? darkWinAccent : lightWinAccent
    }

    static func amber(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? darkAmber : lightAmber
    }
}

struct SurfaceCardModifier: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    var padding: CGFloat = 13
    var radius: CGFloat = 11

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(CrossDeskTheme.surface(scheme))
            )
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(CrossDeskTheme.border(scheme), lineWidth: 1)
            )
    }
}

extension View {
    func crossDeskCard(padding: CGFloat = 13, radius: CGFloat = 11) -> some View {
        modifier(SurfaceCardModifier(padding: padding, radius: radius))
    }
}

/// Crisp architectural geometric mark representing a Mac + Windows dual-host bridge.
struct CrossDeskMark: View {
    @Environment(\.colorScheme) private var scheme
    var size: CGFloat = 24

    var body: some View {
        let mac = CrossDeskTheme.macAccent(scheme)
        let win = CrossDeskTheme.winAccent(scheme)
        let bg = CrossDeskTheme.subtle(scheme)

        ZStack {
            RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
                .fill(bg)
                .overlay(
                    RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
                        .strokeBorder(CrossDeskTheme.border(scheme), lineWidth: 1)
                )

            HStack(spacing: size * 0.08) {
                RoundedRectangle(cornerRadius: size * 0.09, style: .continuous)
                    .fill(mac)
                    .frame(width: size * 0.30, height: size * 0.44)

                RoundedRectangle(cornerRadius: size * 0.09, style: .continuous)
                    .fill(win)
                    .frame(width: size * 0.30, height: size * 0.54)
            }

            Capsule()
                .fill(CrossDeskTheme.surface(scheme))
                .frame(width: size * 0.42, height: max(2, size * 0.09))
        }
        .frame(width: size, height: size)
    }
}
