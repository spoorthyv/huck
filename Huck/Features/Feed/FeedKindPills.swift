//
//  FeedKindPills.swift
//  Huck
//

import SwiftUI

/// The front-page feeds as the pills under the feed's title, in the order the
/// old home page listed them.
extension FeedKind {
    static let pillOrder: [FeedKind] = [
        .topStories, .bestStories, .newStories, .askStories, .showStories, .jobStories,
    ]

    var title: LocalizedStringKey {
        switch self {
        case .topStories: "Top"
        case .bestStories: "Best"
        case .newStories: "New"
        case .askStories: "Ask"
        case .showStories: "Show"
        case .jobStories: "Jobs"
        }
    }

    /// The symbols the old home page's rows used.
    var systemImage: String {
        switch self {
        case .topStories: "book.pages.fill"
        case .bestStories: "trophy.fill"
        case .newStories: "clock.fill"
        case .askStories: "questionmark.message.fill"
        case .showStories: "eye.fill"
        case .jobStories: "briefcase.fill"
        }
    }

    /// The pill's fill when selected, à la the Mail app's category tabs.
    var color: Color {
        switch self {
        case .topStories: .orange
        case .bestStories: .indigo
        case .newStories: .teal
        case .askStories: .green
        case .showStories: .blue
        case .jobStories: .purple
        }
    }
}

/// What the feed's pills can show: one of the front-page feeds, the reader's
/// favorites, or one of their own collections.
nonisolated enum FeedTab: Hashable {
    case feed(FeedKind)
    /// The stories the reader has favorited on Hacker News, which the save
    /// sheet treats as a collection of its own.
    case favorites
    case collection(StoryCollection.ID)

    static let topStories = FeedTab.feed(.topStories)
}

/// Stored in scene storage as a string. A feed keeps its kind's raw value, so
/// a feed saved before collections joined the pills still restores.
extension FeedTab: RawRepresentable {
    private static let collectionPrefix = "collection:"
    private static let favoritesValue = "favorites"

    init?(rawValue: String) {
        if let kind = FeedKind(rawValue: rawValue) {
            self = .feed(kind)
        } else if rawValue == Self.favoritesValue {
            self = .favorites
        } else if rawValue.hasPrefix(Self.collectionPrefix),
                  let id = UUID(uuidString: String(rawValue.dropFirst(Self.collectionPrefix.count))) {
            self = .collection(id)
        } else {
            return nil
        }
    }

    var rawValue: String {
        switch self {
        case let .feed(kind): kind.rawValue
        case .favorites: Self.favoritesValue
        case let .collection(id): Self.collectionPrefix + id.uuidString
        }
    }
}

/// One pill in the feed's tab bar.
struct FeedPill: @MainActor PillTab {
    let tab: FeedTab
    let title: LocalizedStringKey
    let systemImage: String
    let color: Color
    var selectedFill: Color?

    init(kind: FeedKind) {
        tab = .feed(kind)
        title = kind.title
        systemImage = kind.systemImage
        color = kind.color
    }

    init(collection: StoryCollection, index: Int) {
        tab = .collection(collection.id)
        title = "\(collection.name)"
        systemImage = "folder.fill"
        color = Self.color(forCollectionAt: index)
    }

    /// Favorites, in Mail's Promotions pink as is: worked out from `.pink`,
    /// it comes out softer, and reads too close to Top's orange.
    static let favorites = FeedPill(
        tab: .favorites,
        title: "Favorites",
        systemImage: "heart.fill",
        color: .pink,
        selectedFill: PillTabColors.mailPromotionsPink
    )

    private init(tab: FeedTab, title: LocalizedStringKey, systemImage: String, color: Color, selectedFill: Color?) {
        self.tab = tab
        self.title = title
        self.systemImage = systemImage
        self.color = color
        self.selectedFill = selectedFill
    }

    /// The color of the collection at `index` among the reader's collections,
    /// from those the other tabs don't use. Shared with the save sheet, so a
    /// collection looks the same in both.
    static func color(forCollectionAt index: Int) -> Color {
        collectionColors[index % collectionColors.count]
    }

    private static let collectionColors: [Color] = [.mint, .cyan, .red]

    /// Every pill there could be: the front-page feeds, Favorites, then the
    /// reader's collections, the order the save sheet lists them in.
    static func all(collections: [StoryCollection]) -> [FeedPill] {
        FeedKind.pillOrder.map(FeedPill.init(kind:))
            + [.favorites]
            + collections.enumerated().map { FeedPill(collection: $1, index: $0) }
    }

    /// The pills arranged by `layout`: those on the bar, in the reader's
    /// order, and those taken off it. Top stays on the bar if every other
    /// tab is off it, so the bar is never empty.
    static func arranged(
        by layout: FeedTabLayout,
        collections: [StoryCollection]
    ) -> (shown: [FeedPill], hidden: [FeedPill]) {
        let everyPill = all(collections: collections)
        let arrangement = layout.arrange(everyPill.map(\.tab))
        func pills(for tabs: [FeedTab]) -> [FeedPill] {
            tabs.compactMap { tab in everyPill.first { $0.tab == tab } }
        }
        let shown = pills(for: arrangement.shown)
        guard !shown.isEmpty else {
            return ([FeedPill(kind: .topStories)], pills(for: arrangement.hidden.filter { $0 != .topStories }))
        }
        return (shown, pills(for: arrangement.hidden))
    }

    /// A pill is its tab: the binding hands back whichever pill matches.
    nonisolated static func == (lhs: FeedPill, rhs: FeedPill) -> Bool { lhs.tab == rhs.tab }
    nonisolated func hash(into hasher: inout Hasher) { hasher.combine(tab) }
}

extension FeedPill {
    /// The pill the feed shows for `selection`: its own, or the first on the
    /// bar if `selection` names a collection that's gone or a tab taken off
    /// the bar. Shared by the feed and the Search sheet, so the sheet offers
    /// to search the tab that's actually on screen.
    static func onScreen(
        for selection: FeedTab,
        layout: FeedTabLayout,
        collections: [StoryCollection]
    ) -> FeedPill {
        let shown = arranged(by: layout, collections: collections).shown
        return shown.first { $0.tab == selection } ?? shown[0]
    }
}

extension FeedTab {
    /// What a search of this tab looks in, for its field's prompt and its
    /// empty states: "Top Stories", "Favorites", a collection's name.
    func searchName(collections: [StoryCollection]) -> String {
        switch self {
        case let .feed(kind): kind.searchName
        case .favorites: String(localized: "Favorites")
        case let .collection(id): collections.first { $0.id == id }?.name ?? ""
        }
    }
}

extension StoryFeed {
    /// A fresh feed of a tab's stories: a front-page feed, the reader's
    /// favorites (none while signed out), or a collection.
    static func forTab(
        _ tab: FeedTab,
        collections: CollectionsStore,
        interactions: InteractionStore,
        username: String?
    ) -> StoryFeed {
        switch tab {
        case let .feed(kind): .topStories(kind: kind)
        case .favorites: username.map { .favorites(username: $0, in: interactions) } ?? .fixed([])
        case let .collection(id): .collection(id, in: collections)
        }
    }
}
