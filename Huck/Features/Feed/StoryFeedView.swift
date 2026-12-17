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
    /// The feed or collection chosen from the pills under the title. May name
    /// a collection since deleted; `tab` is what's actually shown.
    @Binding var selection: FeedTab

    /// The reader's own collections, shown as pills after the feeds.
    @Environment(CollectionsStore.self) private var collectionsStore

    /// The reader's order of the pills, and those taken off the bar.
    @AppStorage(FeedTabLayout.storageKey) private var tabLayout = FeedTabLayout()
    /// Whether the pager shows the tabs' editor, its last page, rather than
    /// a tab.
    @State private var isOnEditPage = false
    /// The page a tapped pill sent the pager to, until the pager comes to
    /// rest. The pages it slides past on the way are reported as it goes,
    /// and would otherwise stop it at the first. It's also the page the
    /// pager is asked for meanwhile: the selection, kept by the screen
    /// above, comes through a moment after the rest, and in between would
    /// send the pager back to the tab left behind.
    @State private var pagerTarget: PagerPage?

    @Environment(\.markTabReselectStop) private var markTabReselectStop
    @Environment(\.colorScheme) private var colorScheme

    /// The filters turned on in Settings, which the large title describes.
    @AppStorage(FeedSettings.filtersKey) private var filters = FeedFilters()
    @AppStorage(StoryStyle.storageKey) private var storyStyle: StoryStyle = .default
    /// Whether the tabs are pages swiped between, each its own list under a
    /// shared title and pills, or one list whose pills swap its stories.
    @AppStorage(FeedSettings.swipesBetweenTabsKey) private var swipesBetweenTabs = false
    /// Whether the pills are at the top, under the title or, without one,
    /// in their glass bar, or in the same bar along the bottom.
    @AppStorage(FeedTabsPosition.storageKey) private var tabsPosition: FeedTabsPosition = .top

    /// Whether the large title shows, switched off in Settings to give the
    /// stories its room. The filters' note under it stays.
    @AppStorage(FeedSettings.showsTitleKey) private var showsTitle = false

    /// Keeps the reader's hidden stories, which the feed's filters leave out.
    /// Hiding is kept on the device, so it needs no account.
    @Environment(InteractionStore.self) private var interactionStore

    /// What the banner over the bottom of the feed is reporting: a story just
    /// hidden, offered back for a few seconds — hiding is a swipe away, and
    /// there's nowhere else to undo it — or a refresh that didn't go through.
    @State private var banner: StatusBannerItem?

    /// How far each page has scrolled, which the title and pills over the
    /// pages follow. Kept out of this view's state so a scroll redraws only
    /// them, not every page.
    @State private var scrollOffsets = FeedScrollOffsets()
    /// The height of the title and pills over the pages, which each page
    /// leaves clear at its top.
    @State private var headerHeight: CGFloat = 0
    /// The bars' insets, above and below the feed, which the pages run
    /// under and are handed back.
    @State private var barInsets = EdgeInsets()

    @Binding var path: NavigationPath

    init(selection: Binding<FeedTab>, path: Binding<NavigationPath>) {
        _selection = selection
        _path = path
    }

    /// The feeds and collections on the bar, in the reader's order.
    private var pills: [FeedPill] {
        FeedPill.arranged(by: tabLayout, collections: collectionsStore.collections).shown
    }

    /// What's on screen: the selection, or the first tab if it names a
    /// collection that's gone or a tab taken off the bar.
    private var tab: FeedTab {
        FeedPill.onScreen(for: selection, layout: tabLayout, collections: collectionsStore.collections).tab
    }

    private var pillSelection: Binding<FeedPill> {
        Binding {
            pills.first { $0.tab == tab } ?? pills[0]
        } set: { pill in
            // Pages slide across to the tapped one; a single list swaps at once.
            if swipesBetweenTabs, pill.tab != tab || isOnEditPage { pagerTarget = .tab(pill.tab) }
            withAnimation(swipesBetweenTabs ? .default : nil) {
                selection = pill.tab
                isOnEditPage = false
            }
        }
    }

    /// The page shown, as the pager reads and sets it.
    private var pagePosition: Binding<PagerPage?> {
        Binding {
            pagerTarget ?? (isOnEditPage ? .editTabs : .tab(tab))
        } set: { page in
            // Held to a tapped pill's page until the pager comes to rest.
            if let target = pagerTarget, page != target { return }
            switch page {
            case let .tab(tab):
                selection = tab
                isOnEditPage = false
            case .editTabs:
                isOnEditPage = true
            case nil:
                break
            }
        }
    }

    /// The selection, as the editor page sets it on making a collection:
    /// the pager leaves the editor for the new collection's page.
    private var editorSelection: Binding<FeedTab> {
        Binding { selection } set: { tab in
            if swipesBetweenTabs, tab != selection { pagerTarget = .tab(tab) }
            withAnimation(swipesBetweenTabs ? .default : nil) {
                selection = tab
                isOnEditPage = false
            }
        }
    }

    /// Opens the tabs' editor: slides to its page, or a single list swaps
    /// to it at once.
    private func editTabs() {
        if swipesBetweenTabs, !isOnEditPage { pagerTarget = .editTabs }
        withAnimation(swipesBetweenTabs ? .default : nil) { isOnEditPage = true }
    }

    var body: some View {
        Group {
            if swipesBetweenTabs {
                pager
            } else if isOnEditPage {
                // In place of the stories, with the title and pills as its
                // first rows when they scroll with the list.
                FeedTabsEditor(selection: editorSelection, showsTitle: showsTitle && barEdge != nil) {
                    if barEdge == nil {
                        largeTitle("Huck", for: tab)
                            .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16))
                            .listRowSeparator(.hidden)
                        pillBar
                            .listRowInsets(EdgeInsets())
                            .listRowSeparator(.hidden)
                    }
                }
            } else {
                // One list, its title and pills its first rows, so they
                // scroll with the stories.
                FeedPage(
                    tab: tab,
                    path: $path,
                    allowsSwipeActions: true,
                    contentTopInset: 0,
                    onScroll: { noteScroll(to: $0, of: tab) },
                    hide: hide
                ) {
                    largeTitle(barEdge == nil ? "Huck" : pillSelection.wrappedValue.title, for: tab)
                        .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16))
                        .listRowSeparator(.hidden)
                        .id(FeedPage<EmptyView>.topRowID)
                    // The feeds, as Mail's category pills, scrolling with the
                    // list under the large title.
                    if barEdge == nil {
                        pillBar
                            .listRowInsets(EdgeInsets())
                            .listRowSeparator(.hidden)
                    }
                }
            }
        }
        // In their glass bar, the pills stay put at the top or along the
        // bottom, and the stories scroll under it. At the top, it's 2pt into
        // the status bar's height (about 9pt below the Dynamic Island), and
        // 11pt above the first story.
        .safeAreaBar(edge: .top, spacing: 0) {
            if barEdge == .top {
                glassPillBar
                    .padding(.top, -2)
                    .padding(.bottom, 6)
            }
        }
        // Stories scrolling under the pinned tabs blur away progressively,
        // from the tabs' lower edge to the top of the screen. Without them,
        // the top bar is only its buttons, with no edge behind them.
        .scrollEdgeEffectHidden(barEdge != .top, for: .top)
        .scrollEdgeEffectStyle(.soft, for: .top)
        // Inside the bottom bar's inset, so it floats above the bar.
        .statusBanner($banner)
        // Along the bottom, it sits where the pages' tab bar does with the
        // pills on top.
        .safeAreaBar(edge: .bottom, spacing: 0) {
            if barEdge == .bottom {
                glassPillBar
                    .lowersIntoHomeIndicator()
            }
        }
        // Cards sit on the grouped background, as the Save To sheet's rows do.
        .themedScreenBackground(grouped: storyStyle == .cards)
        .environment(\.storyStyle, storyStyle)
        .onAppear { markTabReselectStop(depth: path.count) }
        // Coming back to a feed between threads is the natural pause to ask.
        .requestsReviewWhenDue()
        // Names the screen for the back button and VoiceOver; the large title
        // is the list's first row, so it can sit lower than the system's.
        .navigationTitle("Huck")
        .navigationBarTitleDisplayMode(.inline)
        // With the tabs on top the bar has no buttons, so with no title
        // either, it goes, and the pills move up under the status bar.
        .toolbarVisibility(barEdge == .top ? .hidden : .automatic, for: .navigationBar)
        // The bar is only its buttons: no title, even once the large one
        // has scrolled away.
        .toolbar {
            // Takes the centered title's place, and shows nothing.
            ToolbarItem(placement: .principal) {
                Color.clear.frame(width: 1, height: 1)
                    .accessibilityHidden(true)
            }
        }
    }

    /// The tabs as pages side by side, swiped between, and the tabs' editor
    /// the last page. With the pills under the title, the title and pills
    /// are drawn once, over the pages, so they stay put as the pages slide;
    /// each page leaves room for them at its top and they scroll away with
    /// whichever page is showing. With the pills in their glass bar, top or
    /// bottom, the bar stays put and each page has its own title.
    private var pager: some View {
        ZStack(alignment: .top) {
            ScrollView(.horizontal) {
                LazyHStack(spacing: 0) {
                    ForEach(pills, id: \.tab) { pill in
                        // Skips the page while none of what it shows has
                        // changed, so turning to another page doesn't re-run
                        // every page's list.
                        UnchangedPage(inputs: PageInputs(
                            tab: pill.tab, title: pill.title, floatsHeader: floatsHeader,
                            showsTitle: showsTitle, headerHeight: headerHeight, filters: filters
                        )) {
                            FeedPage(
                                tab: pill.tab,
                                path: $path,
                                allowsSwipeActions: false,
                                contentTopInset: floatsHeader ? headerHeight : 0,
                                onScroll: { noteScroll(to: $0, of: pill.tab) },
                                hide: hide
                            ) {
                                if floatsHeader {
                                    Color.clear
                                        .frame(height: headerHeight)
                                        .listRowInsets(EdgeInsets())
                                        .listRowSeparator(.hidden)
                                        .accessibilityHidden(true)
                                        .id(FeedPage<EmptyView>.topRowID)
                                } else {
                                    // Each page's own title, naming it, which
                                    // slides with the page.
                                    largeTitle(pill.title, for: pill.tab)
                                        .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16))
                                        .listRowSeparator(.hidden)
                                        .id(FeedPage<EmptyView>.topRowID)
                                }
                            }
                            // The pager runs under the bars, which takes their insets
                            // from the pages; each list is handed them back, so its
                            // rows start clear of the bars and scroll beneath them.
                        }
                        .equatable()
                        .safeAreaPadding(.top, barInsets.top)
                        .safeAreaPadding(.bottom, barInsets.bottom)
                        .containerRelativeFrame([.horizontal, .vertical])
                        .id(PagerPage.tab(pill.tab))
                    }
                    // Under a floating title and pills, it starts below
                    // them, and they move with its scroll as they do with
                    // the feed's pages. The title they carry is the feed's,
                    // so the page drops its own.
                    FeedTabsEditor(
                        selection: editorSelection,
                        showsTitle: showsTitle && !floatsHeader,
                        topInset: floatsHeader ? headerHeight : 0,
                        onScroll: { scrollOffsets.editor = $0 }
                    )
                    .safeAreaPadding(.top, barInsets.top)
                    .safeAreaPadding(.bottom, barInsets.bottom)
                    .containerRelativeFrame([.horizontal, .vertical])
                    .id(PagerPage.editTabs)
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.paging)
            .scrollPosition(id: pagePosition)
            // A slide that's stopped short of its page, or taken over by a
            // drag, no longer holds the pager to it.
            .onScrollPhaseChange { _, phase in
                if phase == .idle || phase == .interacting { pagerTarget = nil }
            }
            .scrollIndicators(.hidden)
            .ignoresSafeArea()

            // With the pills in their glass bar, each page has its own title
            // instead.
            if floatsHeader {
                FloatingFeedHeader(
                    offsets: scrollOffsets,
                    page: isOnEditPage ? .editTabs : .tab(tab),
                    topInset: barInsets.top
                ) {
                    VStack(spacing: 0) {
                        largeTitle("Huck", for: tab)
                            .padding(.horizontal, 16)
                            // Drags on the title scroll the page beneath it.
                            .allowsHitTesting(false)
                        pillBar
                    }
                    // Its own height, not whatever's left of the screen.
                    .fixedSize(horizontal: false, vertical: true)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: {
                        headerHeight = $0
                    }
                }
            }
        }
        .onGeometryChange(for: EdgeInsets.self) { $0.safeAreaInsets } action: {
            barInsets = $0
        }
    }

    private var pillBar: some View {
        PillTabBar(tabs: pills, selection: pillSelection, isEditSelected: isOnEditPage) {
            editTabs()
        }
        .padding(.bottom, 4)
    }

    /// The pills in a Liquid Glass capsule the stories scroll under, the same
    /// bar at the top or along the bottom, 8pt in from each side of the
    /// screen. The glass is their only fill: they sit side by side as bare
    /// symbols, and in dark mode the glass is tinted toward black to match
    /// the pages' tab bar. Pills scrolled past its ends are clipped to its
    /// rounded sides.
    private var glassPillBar: some View {
        PillTabBar(
            tabs: pills,
            selection: pillSelection,
            insets: EdgeInsets(top: 6, leading: 6, bottom: 6, trailing: 6),
            spacing: 0,
            isEditSelected: isOnEditPage,
            showsUnselectedFill: false
        ) {
            editTabs()
        }
        .clipShape(.capsule)
        .glassEffect(colorScheme == .dark ? .regular.tint(.black.opacity(0.4)) : .regular, in: .capsule)
        // Along the bottom, as wide as the cards above it.
        .padding(.horizontal, barEdge == .bottom ? StoryCellView.cardRowInsets.leading : 8)
    }

    /// Where the pills' glass bar is, if they're in one: along the bottom,
    /// or at the top when there's no title over them to scroll away with.
    /// `nil` when they sit under the title, as its last row.
    private var barEdge: VerticalEdge? {
        switch tabsPosition {
        case .bottom: .bottom
        case .top: showsTitle ? nil : .top
        }
    }

    /// Whether the pager's title and pills float over its pages, scrolling
    /// away with whichever is showing. In their glass bar, the pills stay
    /// put instead, and each page has its own title.
    private var floatsHeader: Bool { barEdge == nil }

    /// The large title, which scrolls with the feed and sits a little below
    /// the bar. Under it, when filters are narrowing the feed, it says how,
    /// so missing stories are never a mystery. Saves aren't filtered.
    private func largeTitle(_ title: LocalizedStringKey, for pageTab: FeedTab) -> some View {
        let showsSaves = if case .feed = pageTab { false } else { true }
        return VStack(alignment: .leading, spacing: 2) {
            if showsTitle {
                Text(title)
                    .pageTitleFont()
                    .accessibilityAddTraits(.isHeader)
            }
            if !showsSaves, let description = filters.activeDescription {
                Text(description)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        // 4 points lower than the system's large title, which this replaces,
        // with the same space down to the pills.
        .padding(.top, showsTitle ? 8 : 0)
        .padding(.bottom, showsTitle ? 9 : 0)
    }

    /// Notes how far a page has scrolled, for the title and pills floating
    /// over the pages to move with it.
    private func noteScroll(to offset: CGFloat, of pageTab: FeedTab) {
        if swipesBetweenTabs {
            scrollOffsets.byTab[pageTab] = offset
        }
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
}

/// A page of the feed's pager: a tab, or the tabs' editor after them.
private enum PagerPage: Hashable {
    case tab(FeedTab)
    case editTabs
}

/// How far each of the feed's pages has scrolled.
@Observable
private final class FeedScrollOffsets {
    var byTab: [FeedTab: CGFloat] = [:]
    /// The tabs' editor, as a page after them.
    var editor: CGFloat = 0
}

/// The feed's title and pills, drawn over its pages. They sit at the top of
/// the page showing and move up with it as it scrolls, under the bar's
/// buttons, as the list's own rows do.
private struct FloatingFeedHeader<Content: View>: View {
    let offsets: FeedScrollOffsets
    let page: PagerPage
    /// The height of the bars above, which the header starts below.
    let topInset: CGFloat
    @ViewBuilder let content: Content

    /// How far the page showing has scrolled.
    private var offset: CGFloat {
        switch page {
        case let .tab(tab): offsets.byTab[tab] ?? 0
        case .editTabs: offsets.editor
        }
    }

    var body: some View {
        content
            .padding(.top, topInset)
            .offset(y: -offset)
            // Arriving at a page scrolled differently, the header eases to
            // where that page has it.
            .animation(.smooth(duration: 0.3), value: page)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .ignoresSafeArea(edges: .top)
    }
}

/// One feed or collection as a list of its stories, below whatever rows the
/// screen puts at its top. Owns the feed: loads it, keeps it filtered, and
/// refreshes it on a pull. Changing `tab` swaps in that tab's feed.
/// A page that SwiftUI leaves alone while `inputs` stay the same, whatever
/// else its parent changed. Its callbacks write through state, so an older
/// copy of them does the same as a newer one.
private struct UnchangedPage<Inputs: Equatable, Content: View>: View, Equatable {
    let inputs: Inputs
    @ViewBuilder let content: Content

    static func == (lhs: Self, rhs: Self) -> Bool { lhs.inputs == rhs.inputs }

    var body: some View { content }
}

/// What a pager page shows that can change: its pill, and the header it
/// leaves room for.
private struct PageInputs: Equatable {
    let tab: FeedTab
    let title: LocalizedStringKey
    let floatsHeader: Bool
    let showsTitle: Bool
    let headerHeight: CGFloat
    let filters: FeedFilters
}

private struct FeedPage<Header: View>: View {
    @Environment(\.hackerNews) private var api
    let tab: FeedTab
    @Binding var path: NavigationPath
    /// Whether stories swipe for their actions. Off while swiping turns the
    /// page, when the actions move to the long-press menu.
    let allowsSwipeActions: Bool
    /// How far down the empty and failure states sit, below the header.
    let contentTopInset: CGFloat
    /// Reports how far the list has scrolled from its top.
    let onScroll: (CGFloat) -> Void
    let hide: (StoryModel) -> Void
    @ViewBuilder let header: Header

    /// The first row's id, which a re-tap of the tab scrolls back to.
    static var topRowID: String { "feedTitle" }

    @State private var feed: StoryFeed

    /// Whether the first page has been loaded. Guards the load `.task`, which
    /// SwiftUI also re-runs when the view reappears after navigating back — a
    /// reappear must leave the feed (and its scroll position) untouched. Filter
    /// changes are handled separately by `.onChange`, which doesn't fire on reappear.
    @State private var hasLoaded = false

    /// The reader's own collections, which a collection's feed reads.
    @Environment(CollectionsStore.self) private var collectionsStore

    /// The filters turned on in Settings, shared by every feed.
    @AppStorage(FeedSettings.filtersKey) private var filters = FeedFilters()

    /// Per-user recently-viewed record. "Mark Read" records a story here so its
    /// title greys in the feed, the same treatment an opened story gets.
    @Environment(RecentlyViewedStore.self) private var recentlyViewedStore

    /// Reconciles upvote/favorite state on pull-to-refresh.
    @Environment(InteractionSync.self) private var interactionSync

    /// Keeps the reader's hidden stories, which the feed's filters leave out.
    @Environment(InteractionStore.self) private var interactionStore

    /// The users the reader has blocked, whose stories the feed leaves out.
    @Environment(BlockedUsersStore.self) private var blockedUsers

    /// Whose favorites the Favorites tab shows, and whether there's anyone.
    @Environment(UserSession.self) private var session
    @Environment(\.requireLogin) private var requireLogin

    /// Reports a refresh that didn't go through.
    @State private var banner: StatusBannerItem?

    init(
        tab: FeedTab,
        path: Binding<NavigationPath>,
        allowsSwipeActions: Bool,
        contentTopInset: CGFloat,
        onScroll: @escaping (CGFloat) -> Void,
        hide: @escaping (StoryModel) -> Void,
        @ViewBuilder header: () -> Header
    ) {
        self.tab = tab
        _path = path
        self.allowsSwipeActions = allowsSwipeActions
        self.contentTopInset = contentTopInset
        self.onScroll = onScroll
        self.hide = hide
        self.header = header()
        // A collection's feed needs the store from the environment, so it's
        // swapped in by the first load.
        let kind = if case let .feed(kind) = tab { kind } else { FeedKind.topStories }
        _feed = State(initialValue: .topStories(kind: kind))
    }

    /// The collection shown, if it's one.
    private var selectedCollection: StoryCollection? {
        guard case let .collection(id) = tab else { return nil }
        return collectionsStore.collections.first { $0.id == id }
    }

    /// Whether this is one of the reader's saves, Favorites or a collection,
    /// which the feed's filters leave whole.
    private var showsSaves: Bool {
        if case .feed = tab { false } else { true }
    }

    var body: some View {
        List {
            // Rows leave the theme's background showing through.
            Group {
                header
                ForEach(feed.visibleStories) { story in
                    FeedStoryRow(
                        story: story,
                        path: $path,
                        allowsSwipeActions: allowsSwipeActions,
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
        // Lets the title row be as short as its text.
        .environment(\.defaultMinListRowHeight, 0)
        .onScrollGeometryChange(for: CGFloat.self) { geometry in
            geometry.contentOffset.y + geometry.contentInsets.top
        } action: { _, offset in
            onScroll(offset)
        }
        // Re-taps of the tab come back to this feed, never past it, and then
        // scroll it to its first story.
        .scrollsToTopOnRequest(Self.topRowID)
        // The reader's filters have hidden everything loaded. Said plainly, with
        // the way back, rather than left as a blank screen.
        .overlay {
            Group {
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
                } else if tab == .favorites, !session.isSignedIn {
                    VStack(spacing: 16) {
                        EmptyFeedView(
                            title: "Sign In for Favorites",
                            systemImage: "heart",
                            description: "Favorites are kept with your Hacker News account."
                        )
                        Button("Sign In") {
                            requireLogin {}
                        }
                        .themeTint()
                    }
                    .frame(maxHeight: .infinity, alignment: .top)
                } else if tab == .favorites, feed.isEmpty {
                    EmptyFeedView(
                        title: "No Favorites",
                        systemImage: "heart",
                        description: "Tap a story's bookmark and choose Favorites to see it here."
                    )
                } else if selectedCollection != nil, feed.isEmpty {
                    EmptyFeedView(
                        title: "No Stories",
                        systemImage: "folder",
                        description: "Tap a story's bookmark and choose this collection to see it here."
                    )
                }
            }
            .padding(.top, contentTopInset)
        }
        .statusBanner($banner)
        // The one route by which hiding reaches the list — a swipe, an undo, or
        // switching accounts — so they can't disagree.
        .onChange(of: interactionStore.hiddenIDs) { _, hiddenIDs in
            withAnimation { feed.updateHiddenIDs(hiddenIDs) }
        }
        // Likewise for blocking, from a story's menu or Settings.
        .onChange(of: blockedUsers.usernames) { _, usernames in
            withAnimation { feed.updateBlockedUsernames(usernames) }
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
            // The feed made at init is the tab's if it's a feed; a collection
            // or Favorites is swapped in.
            if case .feed = tab {
                applyFilters()
                await feed.loadMore(using: api)
            } else {
                await showFeed()
            }
        }
        .onChange(of: tab) {
            // A real change swaps in a fresh feed (a different id source) and
            // pages it in. Unlike `.task`, `.onChange` never fires on reappear.
            Task { await showFeed() }
        }
        // The collection shown gained or lost a story, here or synced in
        // from another device. Not on switching collections: that's a new feed.
        .onChange(of: selectedCollection) { old, new in
            guard let old, let new, old.id == new.id, old.storyIDs != new.storyIDs else { return }
            Task { await feed.reload(using: api) }
        }
        // Signing in or out changes whose favorites there are.
        .onChange(of: session.username) {
            guard tab == .favorites else { return }
            Task { await showFeed() }
        }
        .onChange(of: filters) {
            withAnimation { applyFilters() }
        }
    }

    /// Swaps in the feed for the tab and loads it.
    private func showFeed() async {
        feed = .forTab(
            tab,
            collections: collectionsStore,
            interactions: interactionStore,
            username: session.username
        )
        applyFilters()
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
            // A collection is read from the device, and Favorites fetches its
            // pages as it reads them, so there's nothing to fetch first.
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
            showsSaves ? FeedFilters() : filters,
            context: FeedFilterContext(
                recentlyViewed: recentlyViewedStore,
                interactions: interactionStore,
                blockedUsers: blockedUsers
            )
        )
    }
}

/// One story in a feed, with its swipe actions and long-press menu.
///
/// Always exactly one row: a row that could be nothing makes the list evaluate
/// every row, on screen or not, to count them. So a blocked author's story is
/// left out by the feed instead. The row reports the author once the story's
/// details arrive (`onAuthorKnown`), and the feed changes only if they're
/// blocked. A story loading therefore redraws its own row, not the feed.
private struct FeedStoryRow: View, Equatable {
    let story: StoryModel
    @Binding var path: NavigationPath
    /// Whether the row swipes for its actions. When it doesn't, a swipe turns
    /// the feed's page, and the actions are in the long-press menu instead.
    let allowsSwipeActions: Bool
    /// Set when the row is in a collection: its trailing swipe then removes
    /// it from the collection rather than hiding it.
    var removeFromCollection: (() -> Void)?
    let hide: () -> Void
    let onAppear: () -> Void
    let onAuthorKnown: (String) -> Void

    @Environment(\.upvote) private var upvote
    @Environment(\.addToCollection) private var save
    @Environment(\.favorite) private var favorite
    @Environment(InteractionStore.self) private var interactionStore
    @AppStorage(FeedSettings.showsFavoriteButtonKey) private var showsFavoriteButton = false
    @Environment(RecentlyViewedStore.self) private var recentlyViewedStore

    /// Rows are handed fresh closures whenever the feed above redraws, as
    /// it does on each turn of the page or tap of a pill, and closures
    /// can't be compared, so without this every row of every page loaded
    /// redraws with it. The closures do the same each time, and the story
    /// and settings it reads still redraw it as they change. SwiftUI goes
    /// by this on its own; `.equatable()` isn't used, since its wrapper
    /// keeps the card's list-row settings, its hidden divider among them,
    /// from reaching the list.
    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.story === rhs.story
            && lhs.allowsSwipeActions == rhs.allowsSwipeActions
            && (lhs.removeFromCollection == nil) == (rhs.removeFromCollection == nil)
    }

    var body: some View {
        withSwipeActions(
            StoryCellView(model: story, path: $path)
                .onAppear(perform: onAppear)
                // An author not yet known can't be blocked; the row shows until
                // they arrive.
                .onChange(of: story.by, initial: true) { _, author in
                    if !author.isEmpty { onAuthorKnown(author) }
                }
        )
        .modifier(LongPress(story: story, opensSaveSheet: showsFavoriteButton) {
            // Long-press shows the same options as the story's toolbar
            // ellipsis, plus Hide — the swipe's action, for anyone who
            // reaches for the menu instead. Hide is the feed's own, so
            // it's added here rather than to the shared options. Without
            // swipes, the rest of their actions join it.
            Group {
                if !allowsSwipeActions {
                    Section {
                        Button("Upvote", systemImage: "arrow.up") { upvote(story) }
                        toggleReadButton
                    }
                }
                StoryOptions(story: story)
                Section {
                    if !allowsSwipeActions, let removeFromCollection {
                        Button("Remove", systemImage: "trash", role: .destructive, action: removeFromCollection)
                    }
                    Button("Hide", systemImage: "eye.slash", action: hide)
                }
            }
            // Icons match their text, not the app's orange tint.
            .tint(.primary)
        })
    }

    @ViewBuilder
    private func withSwipeActions(_ cell: some View) -> some View {
        if allowsSwipeActions {
            cell
                // Trailing swipe hides the story, or takes it out of the
                // collection it's in.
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
                }
                // Leading swipe offers whichever of Save and Favorite the
                // card doesn't carry.
                .swipeActions(edge: .leading, allowsFullSwipe: true) {
                    if showsFavoriteButton {
                        Button {
                            save(story)
                        } label: {
                            Label("Save", systemImage: "bookmark")
                        }
                        .tint(.orange)
                    } else {
                        let isFavorited = interactionStore.interaction(for: story.id).isFavorited
                        Button {
                            favorite(story)
                        } label: {
                            Label(
                                isFavorited ? "Unfavorite" : "Favorite",
                                systemImage: isFavorited ? "heart.slash" : "heart"
                            )
                        }
                        .tint(.pink)
                    }
                }
        } else {
            cell
        }
    }

    /// Toggles read state: recording greys the title (as an opened story
    /// does); removing it marks the story unread.
    private var toggleReadButton: some View {
        let isRead = recentlyViewedStore.hasViewed(story.id)
        return Button {
            if isRead {
                recentlyViewedStore.removeView(story.id)
            } else {
                recentlyViewedStore.recordView(story.id)
            }
        } label: {
            Label(
                isRead ? "Mark Unread" : "Mark Read",
                systemImage: isRead ? "circle" : "checkmark.circle"
            )
        }
    }
}

/// A feed row's long press: the story's menu, or, while the card carries a
/// heart in place of the bookmark, the save sheet the bookmark would open.
private struct LongPress<Menu: View>: ViewModifier {
    let story: StoryModel
    let opensSaveSheet: Bool
    @ViewBuilder let menu: () -> Menu

    @Environment(\.addToCollection) private var save
    @State private var saveCount = 0

    func body(content: Content) -> some View {
        if opensSaveSheet {
            content
                // Ahead of the title's, thumbnail's and actions' taps, so a
                // long press on one of them saves rather than opens; a
                // shorter touch still reaches them.
                .highPriorityGesture(
                    LongPressGesture(minimumDuration: 0.4).onEnded { _ in
                        saveCount += 1
                        save(story)
                    }
                )
                .sensoryFeedback(.impact, trigger: saveCount)
                .accessibilityAction(named: Text("Save To…")) { save(story) }
        } else {
            content.contextMenu(menuItems: menu)
        }
    }
}
