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
        case .jobStories: .pink
        }
    }

    /// A selected pill's exact fill, in place of the one worked out from
    /// `color`. Jobs takes Mail's Promotions pink as is: worked out, it comes
    /// out softer, and reads too close to Top's orange.
    var selectedFill: Color? {
        switch self {
        case .jobStories: PillTabColors.mailPromotionsPink
        default: nil
        }
    }
}

/// What the feed's pills can show: one of the front-page feeds, or one of the
/// reader's own collections.
nonisolated enum FeedTab: Hashable {
    case feed(FeedKind)
    case collection(StoryCollection.ID)

    static let topStories = FeedTab.feed(.topStories)
}

/// Stored in scene storage as a string. A feed keeps its kind's raw value, so
/// a feed saved before collections joined the pills still restores.
extension FeedTab: RawRepresentable {
    private static let collectionPrefix = "collection:"

    init?(rawValue: String) {
        if let kind = FeedKind(rawValue: rawValue) {
            self = .feed(kind)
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
        selectedFill = kind.selectedFill
    }

    init(collection: StoryCollection, index: Int) {
        tab = .collection(collection.id)
        title = "\(collection.name)"
        systemImage = "folder.fill"
        color = Self.collectionColors[index % Self.collectionColors.count]
    }

    /// Colours the front-page feeds don't use, one per collection.
    private static let collectionColors: [Color] = [.purple, .mint, .cyan, .red]

    /// Every pill there could be: the front-page feeds, then the reader's
    /// collections.
    static func all(collections: [StoryCollection]) -> [FeedPill] {
        FeedKind.pillOrder.map(FeedPill.init(kind:))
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
