//
//  TitleTapAction.swift
//  Huck
//

import SwiftUI

/// What tapping a story's title opens, chosen in Settings. Its thumbnail
/// opens the other.
///
/// Raw values are spelled out because they're what gets written to
/// `UserDefaults`, as with `ThumbnailPosition`.
enum TitleTapAction: String, CaseIterable, Identifiable {
    /// The linked page, in the in-app browser. The default.
    case link
    /// The story's comments.
    case post

    /// The `@AppStorage` key, shared by the Settings picker and the root that
    /// applies the choice.
    static let storageKey = "feed.titleTapAction"

    var id: Self { self }

    /// What the thumbnail opens: whichever the title doesn't.
    var other: TitleTapAction {
        switch self {
        case .link: .post
        case .post: .link
        }
    }

    var title: LocalizedStringKey {
        switch self {
        case .link: "Link"
        case .post: "Post"
        }
    }

    var systemImage: String {
        switch self {
        case .link: "safari"
        case .post: "bubble.left.and.bubble.right"
        }
    }
}

extension EnvironmentValues {
    @Entry var titleTapAction = TitleTapAction.link
}
