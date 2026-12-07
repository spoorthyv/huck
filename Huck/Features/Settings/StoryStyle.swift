//
//  StoryStyle.swift
//  Huck
//

import SwiftUI

/// How the feed lays out its stories, chosen in Settings: rows divided by
/// lines, or each story on its own card over the grouped background, the
/// colors of the Save To sheet.
///
/// Raw values are spelled out because they're what gets written to
/// `UserDefaults`, as with `ThumbnailPosition`.
enum StoryStyle: String, CaseIterable, Identifiable {
    /// The default.
    case lines
    case cards

    /// The `@AppStorage` key, shared by the Settings picker and the feed.
    static let storageKey = "feed.storyStyle"

    var id: Self { self }

    var title: LocalizedStringKey {
        switch self {
        case .lines: "Lines"
        case .cards: "Cards"
        }
    }

    var systemImage: String {
        switch self {
        case .lines: "list.bullet"
        case .cards: "rectangle.grid.1x2"
        }
    }
}

extension EnvironmentValues {
    /// Set by the feed from the Story Style setting; other story lists keep
    /// the default, lines.
    @Entry var storyStyle = StoryStyle.lines
}
