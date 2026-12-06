//
//  FeedTabLayout.swift
//  Huck
//

import Foundation

/// How the reader has arranged the feed's pills on the Edit Tabs page: their
/// order, and which they've taken off the bar.
///
/// `RawRepresentable` as a string so it can live in `@AppStorage`. A tab it
/// doesn't mention, such as a collection made since, is shown after the rest.
struct FeedTabLayout: Equatable, RawRepresentable {
    static let storageKey = "feed.tabLayout"

    /// Every tab the reader has placed, shown or not, in their order.
    var order: [FeedTab] = []
    /// The tabs taken off the bar, which the Edit Tabs page offers back.
    var hidden: Set<FeedTab> = []

    init() {}

    /// The order, then the hidden tabs, each a comma-separated list of tab
    /// raw values. Tabs that no longer read, a feed since removed, are skipped.
    init?(rawValue: String) {
        let lists = rawValue.split(separator: "|", omittingEmptySubsequences: false).map { list in
            list.split(separator: ",").compactMap { FeedTab(rawValue: String($0)) }
        }
        order = lists.first ?? []
        hidden = Set(lists.dropFirst().first ?? [])
    }

    var rawValue: String {
        order.map(\.rawValue).joined(separator: ",") + "|" + hidden.map(\.rawValue).sorted().joined(separator: ",")
    }

    /// `available` in the reader's order, split into the tabs on the bar and
    /// those taken off it.
    func arrange(_ available: [FeedTab]) -> (shown: [FeedTab], hidden: [FeedTab]) {
        let ordered = order.filter(available.contains) + available.filter { !order.contains($0) }
        return (ordered.filter { !hidden.contains($0) }, ordered.filter { hidden.contains($0) })
    }

    /// Records the arrangement as the edit page leaves it.
    mutating func set(shown: [FeedTab], hidden: [FeedTab]) {
        order = shown + hidden
        self.hidden = Set(hidden)
    }
}
