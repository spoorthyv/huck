//
//  PillTabColors.swift
//  Huck
//

import SwiftUI
import Synchronization

/// The category pills' colors, worked out to give the same contrast as the
/// Mail app's category tabs rather than fixed per theme, so the pills read
/// the same against any theme's background.
///
/// The figures are measured from Mail's tabs:
/// - a selected tab is a fill of moderate colorfulness (OKLCH chroma about
///   0.13) under a white title at 3.0–4.3:1 WCAG contrast. Where in that range
///   depends on the hue: each sits at the lightness where it's most colorful,
///   so a warm hue like orange is lighter and a blue-violet darker. Held to
///   one ratio instead, orange turns brown and indigo pastel. A muted color
///   like brown is a darker, richer shade instead, so it doesn't fade;
/// - a tab not selected is a fill barely set off its background, about
///   1.21:1, under a grey symbol at about 4.1:1 against that fill.
nonisolated enum PillTabColors {
    static let selectedTitleContrast: ClosedRange<Float> = 3.0...4.3
    static let selectedChroma: Float = 0.13
    /// Below this, a color is muted (brown, say) and becomes a shade.
    static let mutedChroma: Float = 0.1
    static let unselectedFillContrast: Float = 1.21
    static let unselectedSymbolContrast: Float = 4.1

    /// Mail's selected Promotions tab, measured: a white title on it is 3.9:1.
    static let mailPromotionsPink = Color(.sRGB, red: 215 / 255, green: 79 / 255, blue: 132 / 255)

    /// A selected pill's fill: `color`'s hue at Mail's colorfulness, at the
    /// lightness in Mail's contrast range where that hue can be most colorful.
    /// A muted `color` is a shade instead (see `selectedShade(of:)`).
    static func selectedFill(for color: Color.Resolved) -> Color.Resolved {
        // Searched for once per color: every redraw of the bar asks again.
        if let fill = selectedFills.withLock({ $0[color] }) { return fill }
        let fill = searchSelectedFill(for: color)
        selectedFills.withLock { $0[color] = fill }
        return fill
    }

    /// Selected fills already found, by the color they were found for.
    private static let selectedFills = Mutex<[Color.Resolved: Color.Resolved]>([:])

    private static func searchSelectedFill(for color: Color.Resolved) -> Color.Resolved {
        let source = OKLCH(color)
        guard source.chroma >= mutedChroma else { return selectedShade(of: source) }
        // The title's contrast, in steps across Mail's range, paired with the
        // most chroma the hue can have at the luminance it gives the fill.
        let steps = 13
        let candidates = (0...steps).map { step in
            let ratio = selectedTitleContrast.lowerBound
                + (selectedTitleContrast.upperBound - selectedTitleContrast.lowerBound) * Float(step) / Float(steps)
            let fillLuminance = luminance(forContrastWithWhite: ratio)
            return (fillLuminance, maximumChroma(hue: source.hue, luminance: fillLuminance))
        }
        let (fillLuminance, available) = candidates.max { $0.1 < $1.1 }!
        return fill(hue: source.hue, chroma: min(selectedChroma, available), luminance: fillLuminance)
    }

    /// The fill for a muted color, such as brown, which is a dark shade of its
    /// hue (brown's is orange's): placed at the dark end of Mail's range, where
    /// it reads as rich rather than faded and stays apart from the brighter
    /// hue it shares, with its colorfulness lifted halfway to Mail's. A grey
    /// stays grey.
    private static func selectedShade(of source: OKLCH) -> Color.Resolved {
        let fillLuminance = luminance(forContrastWithWhite: selectedTitleContrast.upperBound)
        let chroma = source.chroma < 0.02
            ? 0
            : min((source.chroma + selectedChroma) / 2, maximumChroma(hue: source.hue, luminance: fillLuminance))
        return fill(hue: source.hue, chroma: chroma, luminance: fillLuminance)
    }

    private static func fill(hue: Float, chroma: Float, luminance: Float) -> Color.Resolved {
        OKLCH(lightness: lightness(chroma: chroma, hue: hue, luminance: luminance), chroma: chroma, hue: hue)
            .resolved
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

    /// The luminance a fill needs for a white title on it to have `ratio`.
    private static func luminance(forContrastWithWhite ratio: Float) -> Float {
        1.05 / ratio - 0.05
    }

    /// The largest value in `range` for which `holds` is true, given that it's
    /// true below some point and false above it; the lower bound if it never
    /// holds.
    private static func bisect(in range: ClosedRange<Float> = 0...1, _ holds: (Float) -> Bool) -> Float {
        var (low, high) = (range.lowerBound, range.upperBound)
        if holds(high) { return high }
        for _ in 0..<24 {
            let middle = (low + high) / 2
            if holds(middle) { low = middle } else { high = middle }
        }
        return low
    }

    /// A component clamped to sRGB, as a wide-gamut color can fall outside it.
    private static func channel(_ value: Float) -> Float { min(max(value, 0), 1) }

    // MARK: - OKLCH

    /// The OKLCH lightness that gives `chroma` and `hue` the WCAG `luminance`.
    private static func lightness(chroma: Float, hue: Float, luminance target: Float) -> Float {
        bisect { OKLCH(lightness: $0, chroma: chroma, hue: hue).linear.luminance <= target }
    }

    /// The most chroma `hue` can have at `luminance` and stay within sRGB.
    private static func maximumChroma(hue: Float, luminance: Float) -> Float {
        bisect(in: 0...0.4) { chroma in
            OKLCH(lightness: lightness(chroma: chroma, hue: hue, luminance: luminance), chroma: chroma, hue: hue)
                .linear.isInGamut
        }
    }

    /// A color in Björn Ottosson's OKLCH, whose chroma tracks how colorful a
    /// color looks evenly across hues, as HSB saturation doesn't.
    private struct OKLCH {
        var lightness: Float
        var chroma: Float
        /// In radians.
        var hue: Float

        init(lightness: Float, chroma: Float, hue: Float) {
            (self.lightness, self.chroma, self.hue) = (lightness, chroma, hue)
        }

        init(_ color: Color.Resolved) {
            let (r, g, b) = (channel(color.linearRed), channel(color.linearGreen), channel(color.linearBlue))
            let l = cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b)
            let m = cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b)
            let s = cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b)
            let a = 1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s
            let bb = 0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s
            lightness = 0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s
            chroma = (a * a + bb * bb).squareRoot()
            hue = atan2(bb, a)
        }

        /// Linear sRGB, unclamped, so out-of-gamut colors can be told apart.
        var linear: LinearRGB {
            let (a, b) = (chroma * cos(hue), chroma * sin(hue))
            let l = pow(lightness + 0.3963377774 * a + 0.2158037573 * b, 3)
            let m = pow(lightness - 0.1055613458 * a - 0.0638541728 * b, 3)
            let s = pow(lightness - 0.0894841775 * a - 1.2914855480 * b, 3)
            return LinearRGB(
                red: 4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
                green: -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
                blue: -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s
            )
        }

        var resolved: Color.Resolved {
            let rgb = linear
            var color = Color.Resolved(red: 0, green: 0, blue: 0)
            color.linearRed = channel(rgb.red)
            color.linearGreen = channel(rgb.green)
            color.linearBlue = channel(rgb.blue)
            return color
        }
    }

    /// Linear sRGB components, possibly outside 0...1.
    private struct LinearRGB {
        var red: Float
        var green: Float
        var blue: Float

        /// WCAG relative luminance.
        var luminance: Float { 0.2126 * red + 0.7152 * green + 0.0722 * blue }

        /// Within sRGB, give or take rounding.
        var isInGamut: Bool {
            [red, green, blue].allSatisfy { (-0.0001...1.0001).contains($0) }
        }
    }
}
