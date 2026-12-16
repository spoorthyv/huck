//
//  SearchView.swift
//  Huck
//
//  Created by James Asbury on 12/23/25.
//

import SwiftUI

/// The app's one search: the feed tab it was opened from, matched by title
/// among that tab's stories, then all of Hacker News, one Algolia category
/// per pill, refined by the filters sheet in the toolbar.
///
/// The query text is kept by the feed, so it's still there the next time the
/// sheet opens. Everything downstream of it for Hacker News (when to actually
/// send a request, and what to do with the results) is `SearchModel`'s.
struct SearchView: View {
    @Binding var searchText: String
    /// The feed tab selected under the title, whose stories the first pill
    /// searches.
    let feedTab: FeedTab

    @Environment(\.hackerNews) private var api
    @Environment(CollectionsStore.self) private var collectionsStore
    @Environment(InteractionStore.self) private var interactionStore
    @Environment(RecentlyViewedStore.self) private var recentlyViewedStore
    @Environment(BlockedUsersStore.self) private var blockedUsers
    @Environment(UserSession.self) private var session
    @AppStorage(FeedTabLayout.storageKey) private var tabLayout = FeedTabLayout()

    /// What's being searched: the feed tab, until another pill is chosen.
    /// Unlike the profile and likes screens, the categories aren't a
    /// swipeable pager: each is a separate query, and paging between seven
    /// of them would run seven searches to show one.
    @State private var chosenScope: SearchScope?

    /// The feed tab's stories, loaded once the sheet opens and narrowed by
    /// title as the reader types.
    @State private var tabFeed: StoryFeed?

    @State private var filters = SearchFilters()
    @State private var isShowingFilters = false

    /// Whether the search field is active. Set on selecting this tab, which
    /// `tabViewSearchActivation(.searchTabSelection)` stops doing on its own
    /// once the tab view has a selection binding.
    @State private var isSearchPresented = false

    /// Runs the queries and keeps their results. Owned here so results survive
    /// tab switches and trips into a story and back.
    @State private var model = SearchModel()

    /// This tab's own navigation, so opening a result pushes within search
    /// rather than reaching into the feed tab's stack.
    @State private var path = NavigationPath()

    private var trimmedQuery: String {
        searchText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// The feed tab as the first pill, as it looks under the title.
    private var feedPill: FeedPill {
        FeedPill.onScreen(for: feedTab, layout: tabLayout, collections: collectionsStore.collections)
    }

    private var scopes: [SearchScope] {
        [.feed(feedPill)] + SearchTab.allCases.map(SearchScope.hackerNews)
    }

    private var scope: SearchScope { chosenScope ?? .feed(feedPill) }

    private var scopeSelection: Binding<SearchScope> {
        Binding { scope } set: { chosenScope = $0 }
    }

    /// The Hacker News category being searched, or `nil` on the feed tab.
    private var currentTab: SearchTab? {
        if case let .hackerNews(tab) = scope { tab } else { nil }
    }

    /// What the feed tab's search looks in: "Top Stories", a collection's name.
    private var feedName: String {
        feedPill.tab.searchName(collections: collectionsStore.collections)
    }

    /// The filters to show as tokens. Not the same as `filters.isActive`: a
    /// minimum-comment count is set but inapplicable on the Comments tab, and
    /// the strip shouldn't appear empty because of it. None on the feed tab,
    /// which they don't apply to.
    private var activeFilters: [SearchFilters.ActiveFilter] {
        currentTab.map { filters.activeFilters(for: $0) } ?? []
    }

    /// Whether this is a sheet over the feed, rather than a page in its tab.
    @Environment(\.closesAsSheet) private var closesAsSheet

    var body: some View {
        NavigationStack(path: $path) {
            searchContent
                .searchable(
                    text: $searchText,
                    isPresented: $isSearchPresented,
                    // In a tab, the field sits at the top, clear of the tab
                    // bar along the bottom.
                    placement: closesAsSheet ? .automatic : .navigationBarDrawer(displayMode: .always),
                    prompt: Text(currentTab == nil ? "Search \(feedName)" : "Search Hacker News")
                )
                // Nothing searched here wants a capital: Hacker News usernames
                // are lowercase, and titles match regardless. Left on, the
                // automatic capital on the first letter is a wrong username
                // every time — which is how it was found.
                .textInputAutocapitalization(.never)
                // Search activates the moment this tab is selected, and by
                // default that collapses the navigation bar to focus on the
                // field — taking the title and the filter button with it. Keep
                // them on screen instead.
                .searchPresentationToolbarBehavior(.avoidHidingContent)
                .navigationTitle("Search")
                // Inline, not large: a large title would be a second "Search"
                // under the one in the bar, and the field below already
                // dominates the screen.
                .toolbarTitleDisplayMode(.inline)
                .toolbar { filterButton }
                .closesSheet()
                .sheet(isPresented: $isShowingFilters) {
                    SearchFiltersView(filters: $filters, tab: currentTab ?? .stories)
                }
                .navigationDestination(for: ItemNavigation.self) { navigation in
                    StoryDetailsView(from: navigation, path: $path)
                }
        }
        // Results are story cells and profiles, so this stack needs the same
        // link handling and upvote/favorite gating as the feed's.
        .inAppBrowser(path: $path)
        .storyActionsEnabled()
        // On the stack, not its root, so returning from a result doesn't
        // reopen the field — only selecting the tab does.
        .onAppear { isSearchPresented = true }
    }

    private var searchContent: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                PillTabBar(tabs: scopes, selection: scopeSelection)
                    .padding(.top, 8)
                if !activeFilters.isEmpty {
                    activeFilterSummary
                }
            }
            .background(.themeBackground)
            Divider()
            results
        }
        // One funnel for every way a search can change — the text, the
        // category, the refinements — since the model treats them as one value
        // and only spends a request when that value is new.
        .task { runSearch() }
        .onChange(of: trimmedQuery) { runSearch() }
        .onChange(of: scope) { runSearch() }
        .onChange(of: filters) { runSearch() }
        // The feed tab's stories, loaded once: a search of them matches
        // titles locally, so typing costs nothing after the first.
        .task {
            guard tabFeed == nil else { return }
            let feed = StoryFeed.forTab(
                feedPill.tab,
                collections: collectionsStore,
                interactions: interactionStore,
                username: session.username
            )
            // Read stories are found too, unlike in the feed with Hide Read
            // on; hidden stories and blocked authors stay out.
            feed.applyFilters(FeedFilters(), context: FeedFilterContext(
                recentlyViewed: recentlyViewedStore,
                interactions: interactionStore,
                blockedUsers: blockedUsers
            ))
            tabFeed = feed
            await feed.loadMore(using: api)
            await feed.search(trimmedQuery, using: api)
            await feed.prepareSearch(using: api)
        }
    }

    private func runSearch() {
        if let currentTab {
            model.search(text: trimmedQuery, tab: currentTab, filters: filters)
        } else if let tabFeed {
            let query = trimmedQuery
            Task { await tabFeed.search(query, using: api) }
        }
    }

    @ToolbarContentBuilder
    private var filterButton: some ToolbarContent {
        // Pinned so the filter button stays in the bar while the search field
        // is active, rather than collapsing into the overflow menu exactly when
        // it's most likely to be wanted. Absent entirely on the Users tab,
        // where a username lookup has nothing to narrow, and on the feed tab,
        // which Hacker News's filters don't reach.
        if currentTab?.supportsFilters == true {
            ToolbarItem(placement: .topBarPinnedTrailing) {
                Button {
                    isShowingFilters = true
                } label: {
                    // Filled from the tokens rather than from `filters.isActive`
                    // so the button and the strip can't disagree: a minimum
                    // comment count that doesn't apply to this tab is still
                    // remembered, but it isn't narrowing anything here.
                    Label(
                        "Filters",
                        systemImage: activeFilters.isEmpty
                            ? "line.3.horizontal.decrease.circle"
                            : "line.3.horizontal.decrease.circle.fill"
                    )
                }
            }
        }
    }

    /// A quiet strip under the tabs, one token per active filter, since the
    /// toolbar button alone doesn't say *which* filters are on. Tapping a token
    /// reopens the sheet; its x drops that one filter and leaves the rest.
    ///
    /// Scrolls only when the tokens don't fit, like the tab strip above it.
    private var activeFilterSummary: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(activeFilters) { filter in
                    filterToken(filter)
                }
            }
            .padding(.horizontal)
            .padding(.bottom, 8)
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
    }

    /// One filter as a removable token: a neutral capsule, deliberately quieter
    /// than the colored tab pills above it, since this reports state rather than
    /// offering a choice.
    private func filterToken(_ filter: SearchFilters.ActiveFilter) -> some View {
        HStack(spacing: 6) {
            Button {
                isShowingFilters = true
            } label: {
                Text(filter.label)
                    .lineLimit(1)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityHint("Edit filters")

            Button {
                withAnimation(.snappy(duration: 0.2)) { filters.clear(filter.kind) }
            } label: {
                Image(systemName: "xmark")
                    .font(.caption2.weight(.bold))
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Remove filter: \(filter.label)")
        }
        .font(.footnote)
        .foregroundStyle(.secondary)
        .padding(.vertical, 6)
        .padding(.horizontal, 11)
        .background {
            Capsule(style: .continuous)
                .fill(Color(.secondarySystemFill))
        }
        // Removing one token should slide the others over rather than snap.
        .transition(.opacity.combined(with: .scale(scale: 0.9)))
    }

    /// The results, or the prompt when there's nothing to show yet. Each
    /// category renders through the same list types as the rest of the app —
    /// story cells, the profile's comment row — so a result looks the same
    /// wherever it's found.
    private var results: some View {
        ScrollView {
            if currentTab == nil {
                feedResults
            } else {
                hackerNewsResults
            }
        }
        .themedScreenBackground()
        .scrollDismissesKeyboard(.immediately)
        // A scroll view per category, rather than one whose contents swap.
        // Sharing one means sharing its offset, so switching tabs used to land
        // you partway down a list you'd never scrolled. Each category now opens
        // at the top, which is where a different set of results should start.
        //
        // Resuming each tab where it was left would be nicer still, but a
        // remembered offset can't be restored reliably into a lazy list: at the
        // moment the new scroll view appears only the first screen of rows
        // exists, so a deep offset clamps to the bottom of what's realised.
        .id(scope)
    }

    /// The feed tab's stories whose titles match, or what to do instead.
    private var feedResults: some View {
        feedResultsContent
            // A spinner alone would otherwise leave the scroll view as narrow
            // as it is.
            .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private var feedResultsContent: some View {
        if trimmedQuery.isEmpty {
            EmptyFeedView(
                title: "Search \(feedName)",
                systemImage: feedPill.systemImage,
                description: "Find a story here by its title, or choose a pill to search all of Hacker News."
            )
        } else if let tabFeed {
            if tabFeed.isSearchEmpty || tabFeed.isEmpty {
                VStack(spacing: 16) {
                    EmptyFeedView(
                        title: "No Results",
                        systemImage: "magnifyingglass",
                        description: "No stories in \(feedName) match “\(trimmedQuery)”."
                    )
                    Button("Search All of Hacker News") {
                        chosenScope = .hackerNews(.stories)
                    }
                    .themeTint()
                }
            } else if tabFeed.visibleStories.isEmpty {
                // Before the first match, while the tab's titles are gathered.
                ProgressView()
                    .padding(.top, 40)
            } else {
                // The matches only, so not `StoryList`, which shows every
                // story the feed has loaded.
                LazyVStack(spacing: 0) {
                    ForEach(tabFeed.visibleStories) { story in
                        VStack(spacing: 0) {
                            StoryCellView(model: story, path: $path)
                                .padding(StoryCellView.rowInsets)
                            Divider()
                        }
                    }
                }
            }
        } else {
            ProgressView()
                .padding(.top, 40)
        }
    }

    @ViewBuilder
    private var hackerNewsResults: some View {
        switch model.results {
        case nil:
            prompt
        case let .stories(feed):
            StoryList(feed: feed, path: $path, emptyState: noResults, failureTitle: "Couldn't Search")
        case let .comments(feed):
            PaginatedList(feed: feed, emptyState: noResults, failureTitle: "Couldn't Search") { comment in
                UserCommentRow(comment: comment, path: $path)
            }
        case let .users(feed):
            PaginatedList(feed: feed, emptyState: noResults, failureTitle: "Couldn't Search") { user in
                UserResultRow(user: user, path: $path)
            }
        }
    }

    private var prompt: EmptyFeedView {
        EmptyFeedView(
            title: "Search Hacker News",
            systemImage: "magnifyingglass",
            description: "Find stories, comments, polls, Show and Ask HN posts, and users."
        )
    }

    private var noResults: EmptyFeedView {
        let currentTab = currentTab ?? .stories
        return EmptyFeedView(
            title: "No Results",
            systemImage: currentTab.systemImage,
            description: currentTab == .users
                // A name, not a phrase: the Users tab resolves one username
                // rather than searching an index, so "no match" means no such
                // person — not that the words didn't rank.
                ? "No user named “\(trimmedQuery)”."
                : "No \(currentTab.resultNoun) match “\(trimmedQuery)”."
        )
    }
}

#Preview {
    @Previewable @State var searchText = ""
    let session = UserSession()
    SearchView(searchText: $searchText, feedTab: .topStories)
        .environment(session)
        .environment(InteractionStore(session: session))
        .environment(BlockedUsersStore())
        .environment(RecentlyViewedStore(session: session))
        .environment(CollectionsStore())
}

/// A pill of the Search sheet: the feed tab it was opened from, or one of
/// Hacker News's categories.
enum SearchScope: Hashable {
    case feed(FeedPill)
    case hackerNews(SearchTab)
}

extension SearchScope: @MainActor PillTab {
    var title: LocalizedStringKey {
        switch self {
        case let .feed(pill): pill.title
        case let .hackerNews(tab): tab.title
        }
    }

    var systemImage: String {
        switch self {
        case let .feed(pill): pill.systemImage
        case let .hackerNews(tab): tab.systemImage
        }
    }

    var color: Color {
        switch self {
        case let .feed(pill): pill.color
        case let .hackerNews(tab): tab.color
        }
    }

    var selectedFill: Color? {
        switch self {
        case let .feed(pill): pill.selectedFill
        case .hackerNews: nil
        }
    }
}
