//
//  PillPalette.swift
//  Huck
//

import SwiftUI

/// The colors a category pill can take when it's selected, à la the Mail
/// app's category tabs. Each is a fill under the pill's white title; a pill
/// names one by its hue, and looks the same in every theme.
///
/// The values match Figma's Pills collection (`selected/orange` and the
/// rest), so a color changed here should change there too. They began as
/// Mail's tabs, measured: each hue at about 0.13 OKLCH chroma, at the
/// lightness between 3.0:1 and 4.3:1 against white where it can be most
/// colorful, so a warm hue sits lighter and a blue-violet darker. To add a
/// hue, add a case and its fill.
///
/// A pill that isn't selected takes its colors from the theme instead, as
/// they're set just off the theme's background: see `ThemeStyle.Role.pillFill`.
nonisolated enum PillColor: CaseIterable, Sendable {
    case orange
    case indigo
    case teal
    case green
    case blue
    case purple
    case pink
    case mint
    case cyan
    case red
    /// Mail's selected Promotions tab, as is: brighter than `pink`, which
    /// reads too close to `orange` beside it.
    case promotionsPink

    /// The selected pill's fill.
    var selectedFill: Color {
        switch self {
        case .orange: Color(hex: 0xD3813E)
        case .indigo: Color(hex: 0x6674C8)
        case .teal: Color(hex: 0x00A5B0)
        case .green: Color(hex: 0x54A660)
        case .blue: Color(hex: 0x4C91DA)
        case .purple: Color(hex: 0xAE6DB8)
        case .pink: Color(hex: 0xC8626B)
        case .mint: Color(hex: 0x00A795)
        case .cyan: Color(hex: 0x00A2C7)
        case .red: Color(hex: 0xC6615B)
        case .promotionsPink: Color(hex: 0xD74F84)
        }
    }
}

nonisolated extension Color {
    /// An sRGB color written as hex, `0xRRGGBB`, as design tools give it.
    init(hex: UInt32) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }

    /// A color that's `light` in light mode and `dark` in dark mode.
    init(light: Color, dark: Color) {
        self.init(UIColor { traits in
            UIColor(traits.userInterfaceStyle == .dark ? dark : light)
        })
    }
}
