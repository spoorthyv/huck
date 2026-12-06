//
//  PillTabColors.swift
//  Huck
//

import SwiftUI

/// The category pills' colors, worked out to give the same contrast as the
/// Mail app's category tabs rather than fixed per theme, so the pills read
/// the same against any theme's background.
///
/// The ratios are WCAG contrast ratios measured from Mail's tabs:
/// - a selected tab is a soft, mid-tone fill (saturation 0.35–0.6) under a
///   white title at about 3.0–4.3:1, so the title is pinned to the middle
///   of that range and each tab's own color only gives the hue;
/// - a tab not selected is a fill barely set off its background, about
///   1.21:1, under a grey symbol at about 4.1:1 against that fill.
nonisolated enum PillTabColors {
    static let selectedTitleContrast: Float = 3.6
    static let selectedMaxSaturation: Float = 0.6
    static let selectedMaxBrightness: Float = 0.88
    static let unselectedFillContrast: Float = 1.21
    static let unselectedSymbolContrast: Float = 4.1

    /// A selected pill's fill: `color`'s hue, within Mail's saturation and
    /// brightness, as light as a white title on it allows.
    static func selectedFill(for color: Color.Resolved) -> Color.Resolved {
        let (hue, original, _) = hsb(of: color)
        let maxSaturation = min(original, selectedMaxSaturation)
        let white = Color.Resolved(red: 1, green: 1, blue: 1)
        func titleContrast(saturation: Float, brightness: Float) -> Float {
            contrast(white, Self.color(hue: hue, saturation: saturation, brightness: brightness))
        }
        // A white title loses contrast as the fill brightens: find the
        // brightest fill that still keeps it.
        let brightness = min(
            bisect { titleContrast(saturation: maxSaturation, brightness: $0) >= selectedTitleContrast },
            selectedMaxBrightness
        )
        // Blues and purples are dark enough to keep more contrast even at the
        // brightest Mail goes, so they're softened instead, as Mail's are:
        // the least saturation that still keeps the title's contrast down to
        // Mail's.
        let softening = bisect {
            titleContrast(saturation: maxSaturation * (1 - $0), brightness: brightness) >= selectedTitleContrast
        }
        return Self.color(hue: hue, saturation: maxSaturation * (1 - softening), brightness: brightness)
    }

    /// A pill's fill when it isn't selected, set just off `background`.
    static func unselectedFill(on background: Color.Resolved) -> Color.Resolved {
        mixed(background, awayToContrast: unselectedFillContrast)
    }

    /// The symbol of a pill that isn't selected, on its `fill`.
    static func unselectedSymbol(on fill: Color.Resolved) -> Color.Resolved {
        mixed(fill, awayToContrast: unselectedSymbolContrast)
    }

    // MARK: - Contrast

    /// `base` moved toward white on a dark color, or black on a light one, just
    /// far enough to reach `ratio` against `base`.
    private static func mixed(_ base: Color.Resolved, awayToContrast ratio: Float) -> Color.Resolved {
        let target: Float = luminance(base) < 0.18 ? 1 : 0
        func mix(_ amount: Float) -> Color.Resolved {
            Color.Resolved(
                red: channel(base.red) + (target - channel(base.red)) * amount,
                green: channel(base.green) + (target - channel(base.green)) * amount,
                blue: channel(base.blue) + (target - channel(base.blue)) * amount
            )
        }
        // Contrast grows with the amount mixed in: find the least that's enough.
        let amount = 1 - bisect { contrast(mix(1 - $0), base) >= ratio }
        return mix(amount)
    }

    /// The WCAG contrast ratio between two colors, from 1 to 21.
    static func contrast(_ a: Color.Resolved, _ b: Color.Resolved) -> Float {
        let (la, lb) = (luminance(a), luminance(b))
        return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)
    }

    /// WCAG relative luminance, from the color's linear sRGB components.
    static func luminance(_ color: Color.Resolved) -> Float {
        0.2126 * channel(color.linearRed)
            + 0.7152 * channel(color.linearGreen)
            + 0.0722 * channel(color.linearBlue)
    }

    /// The largest value in 0...1 for which `holds` is true, given that it's
    /// true below some point and false above it; 0 if it never holds.
    private static func bisect(_ holds: (Float) -> Bool) -> Float {
        var (low, high): (Float, Float) = (0, 1)
        if holds(high) { return high }
        for _ in 0 ..< 24 {
            let middle = (low + high) / 2
            if holds(middle) { low = middle } else { high = middle }
        }
        return low
    }

    // MARK: - Hue, saturation, brightness

    /// A component clamped to sRGB, as a wide-gamut color can fall outside it.
    private static func channel(_ value: Float) -> Float { min(max(value, 0), 1) }

    private static func hsb(of color: Color.Resolved) -> (hue: Float, saturation: Float, brightness: Float) {
        let (r, g, b) = (channel(color.red), channel(color.green), channel(color.blue))
        let maximum = max(r, g, b)
        let delta = maximum - min(r, g, b)
        guard delta > 0 else { return (0, 0, maximum) }
        let hue: Float = switch maximum {
        case r: ((g - b) / delta).truncatingRemainder(dividingBy: 6)
        case g: (b - r) / delta + 2
        default: (r - g) / delta + 4
        }
        return ((hue < 0 ? hue + 6 : hue) / 6, delta / maximum, maximum)
    }

    private static func color(hue: Float, saturation: Float, brightness: Float) -> Color.Resolved {
        let sector = hue * 6
        let chroma = brightness * saturation
        let x = chroma * (1 - abs(sector.truncatingRemainder(dividingBy: 2) - 1))
        let (r, g, b): (Float, Float, Float) = switch Int(sector) % 6 {
        case 0: (chroma, x, 0)
        case 1: (x, chroma, 0)
        case 2: (0, chroma, x)
        case 3: (0, x, chroma)
        case 4: (x, 0, chroma)
        default: (chroma, 0, x)
        }
        let m = brightness - chroma
        return Color.Resolved(red: r + m, green: g + m, blue: b + m)
    }
}
