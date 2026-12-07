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
    case lines
    /// The default.
    case cards

    /// The feed's style until the reader picks one, shared by the Settings
    /// picker and the feed so they can't disagree.
    static let `default` = StoryStyle.cards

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
    /// Set by the feed from the Story Style setting. Lines here, whatever the
    /// setting's default, so the other story lists, which don't set it, keep
    /// their lines.
    @Entry var storyStyle = StoryStyle.lines
}
