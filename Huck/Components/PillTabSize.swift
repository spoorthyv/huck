//
//  PillTabSize.swift
//  Huck
//

import SwiftUI

/// How large the app's category pills draw (see `PillTabBar`), chosen in
/// Settings.
///
/// Raw values are spelled out rather than left implicit because they're what
/// gets written to `UserDefaults`, as with `ThumbnailSize`.
enum PillTabSize: String, CaseIterable, Identifiable {
    /// Compact pills with a subheadline label.
    case small
    /// The default. Sized after the Mail app's category tabs: a body-size
    /// label in a 38-point pill, with fixed-width pills for the tabs not
    /// selected.
    case medium

    /// The size until the reader picks one, shared by every reader of the
    /// setting so they can't disagree.
    nonisolated static let `default` = PillTabSize.medium

    /// The `@AppStorage` key, shared by the Settings picker and the root that
    /// applies the choice.
    nonisolated static let storageKey = "appearance.pillTabSize"

    var id: Self { self }

    var title: LocalizedStringKey {
        switch self {
        case .small: "Small"
        case .medium: "Medium"
        }
    }

    var systemImage: String {
        switch self {
        case .small: "s.square"
        case .medium: "m.square"
        }
    }

    /// The pill's label and symbol font.
    var font: Font {
        switch self {
        case .small: .subheadline
        case .medium: .body
        }
    }

    /// Between the symbol and the title of a selected pill.
    var iconSpacing: CGFloat {
        switch self {
        case .small: 6
        case .medium: 8
        }
    }

    /// Above and below a pill's content. The medium size's height is mostly
    /// set by `minHeight`, so this only matters at larger text sizes.
    var verticalPadding: CGFloat {
        switch self {
        case .small: 8
        case .medium: 6
        }
    }

    /// Either side of a pill's content, selected or not.
    func horizontalPadding(selected: Bool) -> CGFloat {
        switch self {
        case .small: selected ? 14 : 11
        case .medium: 16
        }
    }

    // The measurements below are Mail's, at the default text size; the pill
    // bar scales them with Dynamic Type.

    /// The pill's least height, or `nil` to let its content set it.
    var minHeight: CGFloat? {
        switch self {
        case .small: nil
        case .medium: 38
        }
    }

    /// A pill's least width, or `nil` to let its content set it. Mail gives the
    /// selected tab a wide pill even for a short title, and every other tab
    /// the same width whatever its symbol.
    func minWidth(selected: Bool) -> CGFloat? {
        switch self {
        case .small: nil
        case .medium: selected ? 116 : 60
        }
    }
}

extension EnvironmentValues {
    @Entry var pillTabSize = PillTabSize.default
}
