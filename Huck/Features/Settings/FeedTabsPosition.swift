//
//  FeedTabsPosition.swift
//  Huck
//

import SwiftUI

/// Where the feed's tab pills sit, chosen in Settings: under the large
/// title, or along the bottom of the screen in a Liquid Glass bar.
///
/// Raw values are spelled out because they're what gets written to
/// `UserDefaults`, as with `ThumbnailPosition`.
enum FeedTabsPosition: String, CaseIterable, Identifiable {
    /// The default.
    case top
    case bottom

    /// The `@AppStorage` key, shared by the Settings picker and the feed.
    static let storageKey = "feed.tabsPosition"

    var id: Self { self }

    var title: LocalizedStringKey {
        switch self {
        case .top: "Top"
        case .bottom: "Bottom"
        }
    }

    var systemImage: String {
        switch self {
        case .top: "rectangle.topthird.inset.filled"
        case .bottom: "rectangle.bottomthird.inset.filled"
        }
    }
}
