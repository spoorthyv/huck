//
//  StoryFeedView.swift
//  Huck
//
//  Created by James Asbury on 12/24/25.
//

import LinkPresentation
import SwiftUI
import UniformTypeIdentifiers

struct StoryFeedView: View {
    @Environment(\.hackerNews) private var api
    /// The feed or collection chosen from the pills under the title. May name
    /// a collection since deleted; `tab` is what's actually shown.
    @Binding var selection: FeedTab
    @State private var feed: StoryFeed

    /// The reader's own collections, shown as pills after the feeds.
    @Environment(CollectionsStore.self) private var collectionsStore

    @State private var isNamingNewCollection = false
    @State private var newCollectionName = ""
    /// The collection awaiting confirmation of its deletion.
    @State private var collectionToDelete: StoryCollection?

    /// Whether the first page has been loaded. Guards the load `.task`, which
    /// SwiftUI also re-runs when the view reappears after navigating back — a
    /// reappear must leave the feed (and its scroll position) untouched. Filter
    /// changes are handled separately by `.onChange`, which doesn't fire on reappear.
    @State private var hasLoaded = false

    /// Backing text for the search field revealed by pulling the feed down.
    @State private var searchText = ""

    @Environment(\.markTabReselectStop) private var markTabReselectStop

    /// The filters turned on from the options menu, shared by every feed.
    @AppStorage(FeedSettings.filtersKey) private var filters = FeedFilters()

    /// Per-user recently-viewed record. "Mark Read" records a story here so its
    /// title greys in the feed, the same treatment an opened story gets.
    @Environment(RecentlyViewedStore.self) private var recentlyViewedStore

    /// Reconciles upvote/favorite state on pull-to-refresh.
    @Environment(InteractionSync.self) private var interactionSync

    /// Keeps the reader's hidden stories, which the feed's filters leave out.
    /// Hiding is kept on the device, so it needs no account.
    @Environment(InteractionStore.self) private var interactionStore

    /// The users the reader has blocked, whose stories the feed leaves out.
    @Environment(BlockedUsersStore.self) private var blockedUsers

    /// What the banner over the bottom of the feed is reporting: a story just
    /// hidden, offered back for a few seconds — hiding is a swipe away, and
    /// there's nowhere else to undo it — or a refresh that didn't go through.
    @State private var banner: StatusBannerItem?

    @Binding var path: NavigationPath

    init(selection: Binding<FeedTab>, path: Binding<NavigationPath>) {
        _selection = selection
        _path = path
        // A collection's feed needs the store from the environment, so it's
        // swapped in by the first load.
        let kind = if case let .feed(kind) = selection.wrappedValue { kind } else { FeedKind.topStories }
        _feed = State(initialValue: .topStories(kind: kind))
    }

    /// The front-page feeds, then the reader's collections.
    private var pills: [FeedPill] {
        FeedKind.pillOrder.map(FeedPill.init(kind:))
            + collectionsStore.collections.enumerated().map { FeedPill(collection: $1, index: $0) }
    }

    /// What's on screen: the selection, or Top if it names a collection that's gone.
    private var tab: FeedTab {
        pills.contains { $0.tab == selection } ? selection : .topStories
    }

    /// The collection on screen, if it's one.
    private var selectedCollection: StoryCollection? {
        guard case let .collection(id) = tab else { return nil }
        return collectionsStore.collections.first { $0.id == id }
    }

    private var pillSelection: Binding<FeedPill> {
        Binding {
            pills.first { $0.tab == tab } ?? pills[0]
        } set: { pill in
            selection = pill.tab
        }
    }

    private var searchPrompt: String {
        switch tab {
        case let .feed(kind): String(localized: "Search \(kind.searchName)")
        case .collection: String(localized: "Search \(selectedCollection?.name ?? "")")
        }
    }

    /// The pill row's id, which a re-tap of the tab scrolls back to.
    private static let pillsRowID = "feedPills"

    var body: some View {
        List {
            // Rows leave the theme's background showing through.
            Group {
                // The feeds, as Mail's category pills, scrolling with the list
                // under the large title.
                PillTabBar(tabs: pills, selection: pillSelection)
                    .listRowInsets(EdgeInsets())
                    .listRowSeparator(.hidden)
                    .id(Self.pillsRowID)
                ForEach(feed.visibleStories) { story in
                    FeedStoryRow(
                        story: story,
                        path: $path,
                        removeFromCollection: selectedCollection.map { collection in
                            { collectionsStore.removeStory(story.id, from: collection.id) }
                        }
                    ) {
                        hide(story)
                    } onAppear: {
                        // As each row appears, warm the details and thumbnails of the
                        // rows just below it so they are ready before they scroll in.
                        Task { await feed.prefetchAhead(after: story.id, using: api) }
                    } onAuthorKnown: { author in
                        feed.noteAuthor(author, of: story.id)
                    }
                }
            }
            .themedRowBackground(grouped: false)
        }
        .listStyle(.plain)
        .themedScreenBackground()
        // Re-taps of the tab come back to this feed, never past it, and then
        // scroll it to its first story.
        .scrollsToTopOnRequest(Self.pillsRowID)
        .onAppear { markTabReselectStop(depth: path.count) }
        // The reader's filters have hidden everything loaded. Said plainly, with
        // the way back, rather than left as a blank screen.
        .overlay {
            if let error = feed.firstPageError {
                LoadFailureView(title: "Couldn't Load Stories", error: error) {
                    await feed.reload(using: api)
                    applyFilters()
                }
            } else if feed.isLoadingFirstPage {
                ProgressView()
            } else if feed.isFilteredEmpty {
                VStack(spacing: 16) {
                    EmptyFeedView(
                        title: "All Caught Up",
                        systemImage: "checkmark.circle",
                        description: "Your filters are hiding every story here."
                    )
                    Button("Show All Stories") {
                        filters = FeedFilters()
                    }
                    .themeTint()
                }
                .frame(maxHeight: .infinity, alignment: .top)
            } else if selectedCollection != nil, feed.isEmpty {
                EmptyFeedView(
                    title: "No Stories",
                    systemImage: "folder",
                    description: "Add stories from a story's “More” menu to see them here."
                )
            } else if feed.isSearchEmpty {
                ContentUnavailableView.search(text: feed.searchText)
            } else if feed.isSearching, feed.visibleStories.isEmpty {
                // First search of this feed, while its titles are gathered.
                ProgressView()
            }
        }
        .statusBanner($banner)
        // Coming back to a feed between threads is the natural pause to ask.
        .requestsReviewWhenDue()
        // The one route by which hiding reaches the list — a swipe, an undo, or
        // switching accounts — so they can't disagree.
        .onChange(of: interactionStore.hiddenIDs) { _, hiddenIDs in
            withAnimation { feed.updateHiddenIDs(hiddenIDs) }
        }
        // Likewise for blocking, from a story's menu or Settings.
        .onChange(of: blockedUsers.usernames) { _, usernames in
            withAnimation { feed.updateBlockedUsernames(usernames) }
        }
        // A small pull-down reveals the search field (it stays hidden while
        // scrolled, per the drawer's automatic display mode); pulling further
        // triggers the refresh below.
        .searchable(
            text: $searchText,
            placement: .navigationBarDrawer(displayMode: .automatic),
            prompt: Text(searchPrompt)
        )
        // Matches titles among the feed's own stories — a quick filter, not
        // the Search tab's query of all of Hacker News. Re-run per keystroke;
        // after the first, matching is local and instant.
        .task(id: searchText) {
            await feed.search(searchText, using: api)
        }
        // Pull-to-refresh re-fetches the current feed kind's story ids, and takes the
        // opportunity to reconcile upvote/favorite state so the arrows and hearts
        // on the refreshed rows reflect anything done outside the app.
        .refreshable {
            async let reload: Void = refreshFeed()
            async let interactions: Void = interactionSync.refresh()
            _ = await (reload, interactions)
        }
        .task {
            // First-page load only. `.task` also re-runs when the view reappears
            // after navigating back, so the guard keeps that from reloading — the
            // feed and its scroll position survive the round trip.
            guard !hasLoaded else { return }
            hasLoaded = true
            if case .collection = tab {
                await showSelectedFeed()
            } else {
                applyFilters()
                await feed.loadMore(using: api)
            }
        }
        .onChange(of: tab) {
            // A real change swaps in a fresh feed (a different id source) and
            // pages it in. Unlike `.task`, `.onChange` never fires on reappear.
            Task { await showSelectedFeed() }
        }
        // The collection on screen gained or lost a story, here or synced in
        // from another device. Not on switching collections: that's a new feed.
        .onChange(of: selectedCollection) { old, new in
            guard let old, let new, old.id == new.id, old.storyIDs != new.storyIDs else { return }
            Task { await feed.reload(using: api) }
        }
        .onChange(of: filters) {
            withAnimation { applyFilters() }
        }
        .toolbarOverflowMenu {
            Group {
                // Collections show every story saved to them, so the filters
                // are offered only on the feeds.
                if selectedCollection == nil {
                    ForEach(FeedFilter.toggleable) { filter in
                        Toggle(isOn: isOn(filter)) {
                            Label(filter.title, systemImage: filter.systemImage)
                        }
                    }
                }
                Section {
                    if collectionsStore.canCreateCollection {
                        Button("New Collection", systemImage: "folder.badge.plus") {
                            isNamingNewCollection = true
                        }
                    }
                }
            }
            // Icons match their text, not the app's orange tint.
            .tint(.primary)
            if let selectedCollection {
                // A menu icon takes the tint even on a destructive row, so
                // Delete is tinted red to keep its icon matching its text.
                Button(role: .destructive) {
                    collectionToDelete = selectedCollection
                } label: {
                    Label("Delete Collection", systemImage: "trash")
                }
                .tint(.red)
            }
        }
        // Deleting the collection on screen falls back to Top on its own, as
        // `tab` no longer finds it.
        .confirmsCollectionDeletion(of: $collectionToDelete)
        .alert("New Collection", isPresented: $isNamingNewCollection) {
            TextField("Name", text: $newCollectionName)
            Button("Cancel", role: .cancel) { newCollectionName = "" }
            Button("Create") {
                if let collection = collectionsStore.createCollection(named: newCollectionName) {
                    selection = .collection(collection.id)
                }
                newCollectionName = ""
            }
        } message: {
            Text("Choose a name for your collection.")
        }
        .navigationTitle("Hacker News")
        // Says when filters are narrowing the feed, so missing stories are
        // never a mystery.
        .navigationSubtitle(subtitle)
        .navigationBarTitleDisplayMode(.large)
    }

    /// The filters narrowing the feed, if any. Collections aren't filtered.
    private var subtitle: Text {
        guard selectedCollection == nil, let description = filters.activeDescription else {
            return Text(verbatim: "")
        }
        return Text(description)
    }

    /// Swaps in the feed for the selected pill and loads it, carrying an
    /// in-progress search over to its stories.
    private func showSelectedFeed() async {
        switch tab {
        case let .feed(kind): feed = .topStories(kind: kind)
        case let .collection(id): feed = .collection(id, in: collectionsStore)
        }
        applyFilters()
        await feed.search(searchText, using: api)
        await feed.loadMore(using: api)
    }

    /// Pull-to-refresh. The feed's id list is cached for a couple of minutes
    /// so opening it is instant; a pull is an explicit ask for the current
    /// ranking, so it fetches a fresh list first, which the reload then reads.
    private func refreshFeed() async {
        // With stories on screen they stay, and the banner says they weren't
        // refreshed. With none, the feed's own read below fails too, and the
        // feed shows the failure in their place.
        guard case let .feed(kind) = tab else {
            // A collection is read from the device, so there's nothing to fetch.
            await feed.reload(using: api)
            return
        }
        do {
            _ = try await api.refreshStoryIds(kind: kind)
            try await feed.refresh(using: api)
        } catch {
            if feed.stories.isEmpty {
                await feed.reload(using: api)
            } else if !error.isCancellation {
                banner = .refreshFailed(error)
            }
        }
        // A refresh is when stories read since the last one drop out.
        withAnimation { applyFilters() }
    }

    /// Hands the feed the reader's filters, with a fresh snapshot of which
    /// stories they've read and hidden, and whom they've blocked.
    private func applyFilters() {
        feed.applyFilters(
            selectedCollection == nil ? filters : FeedFilters(),
            context: FeedFilterContext(
                recentlyViewed: recentlyViewedStore,
                interactions: interactionStore,
                blockedUsers: blockedUsers
            )
        )
    }

    /// Hides a story from the reader's feeds, offering it back for a moment.
    private func hide(_ story: StoryModel) {
        interactionStore.setHidden(true, for: story.id)
        banner = StatusBannerItem(
            title: String(localized: "Story Hidden"),
            systemImage: "eye.slash",
            actionTitle: "Undo"
        ) {
            interactionStore.setHidden(false, for: story.id)
        }
    }

    /// A menu toggle's binding for one filter.
    private func isOn(_ filter: FeedFilter) -> Binding<Bool> {
        Binding {
            filters.contains(filter)
        } set: { isOn in
            filters.set(filter, isOn: isOn)
        }
    }
}

/// One story in a feed, with its swipe actions and long-press menu.
///
/// Always exactly one row: a row that could be nothing makes the list evaluate
/// every row, on screen or not, to count them. So a blocked author's story is
/// left out by the feed instead. The row reports the author once the story's
/// details arrive (`onAuthorKnown`), and the feed changes only if they're
/// blocked. A story loading therefore redraws its own row, not the feed.
private struct FeedStoryRow: View {
    let story: StoryModel
    @Binding var path: NavigationPath
    /// Set when the row is in a collection: its trailing swipe then removes
    /// it from the collection rather than hiding it.
    var removeFromCollection: (() -> Void)?
    let hide: () -> Void
    let onAppear: () -> Void
    let onAuthorKnown: (String) -> Void

    @Environment(\.upvote) private var upvote
    @Environment(\.favorite) private var favorite
    @Environment(RecentlyViewedStore.self) private var recentlyViewedStore

    var body: some View {
        StoryCellView(model: story, path: $path)
            .onAppear(perform: onAppear)
            // An author not yet known can't be blocked; the row shows until
            // they arrive.
            .onChange(of: story.by, initial: true) { _, author in
                if !author.isEmpty { onAuthorKnown(author) }
            }
            // Trailing swipe hides or marks the story read; a full swipe
            // hides it. Hide is listed first so it's the full-swipe
            // action.
            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                if let removeFromCollection {
                    Button(role: .destructive, action: removeFromCollection) {
                        Label("Remove", systemImage: "trash")
                    }
                    // Explicit, or the inherited tint wins over the
                    // destructive role's red.
                    .tint(.red)
                } else {
                    Button(action: hide) {
                        Label("Hide", systemImage: "eye.slash")
                    }
                    .tint(.gray)
                }
                Button {
                    // Toggle read state: recording greys the title (as an
                    // opened story does); removing it marks the story unread.
                    if recentlyViewedStore.hasViewed(story.id) {
                        recentlyViewedStore.removeView(story.id)
                    } else {
                        recentlyViewedStore.recordView(story.id)
                    }
                } label: {
                    let isRead = recentlyViewedStore.hasViewed(story.id)
                    Label(
                        isRead ? "Mark Unread" : "Mark Read",
                        systemImage: isRead ? "circle" : "checkmark.circle"
                    )
                }
                .tint(.indigo)
            }
            // Leading swipe exposes Upvote and Favorite, matching the
            // comment rows' leading Upvote. Upvote is listed first so a
            // full swipe triggers it.
            .swipeActions(edge: .leading, allowsFullSwipe: true) {
                Button {
                    upvote(story)
                } label: {
                    Label("Upvote", systemImage: "arrow.up")
                }
                .tint(.orange)
                Button {
                    favorite(story)
                } label: {
                    Label("Favorite", systemImage: "bookmark")
                }
                .tint(.red)
            }
            // Long-press shows the same options as the story's toolbar
            // ellipsis, plus Hide — the swipe's action, for anyone who
            // reaches for the menu instead. Hide is the feed's own, so
            // it's added here rather than to the shared options.
            .contextMenu {
                Group {
                    StoryOptions(story: story)
                    Section {
                        Button("Hide", systemImage: "eye.slash", action: hide)
                    }
                }
                // Icons match their text, not the app's orange tint.
                .tint(.primary)
            }
    }
}
