//
//  ContentView.swift
//  Huck
//
//  Created by James Asbury on 12/22/25.
//

import SwiftUI

struct ContentView: View {
    /// The Hacker News the app talks to, chosen at launch by `HuckApp`.
    private let api: any HackerNewsService

    /// Who is signed in — the root of the per-user object graph, since the
    /// interaction and recently-viewed stores below key their state off it.
    @State private var session: UserSession

    /// App-wide source of truth for per-story interaction state (upvotes, and
    /// later saved/hidden), observed by story views via the environment.
    @State private var interactionStore: InteractionStore

    /// Reconciles that state against the server — at launch, on returning to the
    /// foreground, on sign-in, and on pull-to-refresh. Throttled and coalesced
    /// internally, so call sites can ask freely.
    @State private var interactionSync: InteractionSync

    /// App-wide, per-user record of recently-viewed stories, observed by story
    /// views to grey seen titles and to build the account's "Recently viewed" list.
    @State private var recentlyViewedStore: RecentlyViewedStore

    /// App-wide store of the "Your Collections" lists — kept per device and
    /// synced through iCloud, independent of the HN account — observed by the
    /// home feed's collections section and the story options menu's picker.
    @State private var collectionsStore: CollectionsStore

    /// App-wide store of the users the reader has blocked — kept per device,
    /// independent of the HN account — observed by the feeds and threads that
    /// leave their posts out, and by Settings, where they're unblocked.
    @State private var blockedUsersStore = BlockedUsersStore()

    @Environment(\.scenePhase) private var scenePhase

    /// Links opened from outside the app, which the feed opens.
    @State private var linkRouter = LinkRouter.shared

    /// The theme, chosen in Settings. Applied here at the root of the window's
    /// content so it reaches every tab, and every sheet and popover presented
    /// from them — those follow the window's scheme, not the view they were
    /// presented from.
    @AppStorage(AppTheme.storageKey) private var appTheme = AppTheme.default

    /// Which side story thumbnails sit on, and how large they are, chosen in
    /// Settings.
    @AppStorage(ThumbnailPosition.storageKey) private var thumbnailPosition: ThumbnailPosition = .right
    @AppStorage(TitleTapAction.storageKey) private var titleTapAction: TitleTapAction = .link
    @AppStorage(ThumbnailSize.storageKey) private var thumbnailSize: ThumbnailSize = .large

    /// How large the category pills draw, chosen in Settings.
    @AppStorage(PillTabSize.storageKey) private var pillTabSize: PillTabSize = .default

    init(api: any HackerNewsService) {
        self.api = api
        // Built here as one graph rather than defaulting independently: each of
        // these depends on the session, and the sync also writes into the store.
        let session = UserSession(api: api)
        let interactionStore = InteractionStore(session: session, api: api)
        _session = State(initialValue: session)
        _interactionStore = State(initialValue: interactionStore)
        _interactionSync = State(initialValue: InteractionSync(store: interactionStore, session: session))
        _recentlyViewedStore = State(initialValue: RecentlyViewedStore(session: session))
        _collectionsStore = State(initialValue: CollectionsStore())
    }

    var body: some View {
        // One screen, the feed: Search, the account and Settings open from
        // its toolbar. Its content is tinted primary, as that's what its
        // navigation chrome follows: toolbar buttons, and the buttons of any
        // alert shown inside it. Alerts read the tint at their navigation
        // stack, not where they're declared, so this is the only level a
        // neutral Cancel can be set from, and it matches iOS's monochrome
        // Liquid Glass bars. Content that should take the accent (links,
        // toggles) is tinted where it's drawn.
        FeedView()
            .tint(.primary)
            .preferredColorScheme(appTheme.theme.colorScheme)
            .environment(\.theme, appTheme.theme)
            // Read once here rather than in every story row, and applied at the
            // root, as split view columns take their environment from above the
            // split view rather than from their stacks.
            .environment(\.thumbnailPosition, thumbnailPosition)
            .environment(\.thumbnailSize, thumbnailSize)
            .environment(\.titleTapAction, titleTapAction)
            .environment(\.pillTabSize, pillTabSize)
            .environment(\.hackerNews, api)
            .environment(session)
            .environment(interactionStore)
            .environment(interactionSync)
            .environment(recentlyViewedStore)
            .environment(collectionsStore)
            .environment(blockedUsersStore)
            .environment(linkRouter)
            // `huck://` links. Any that isn't a Hacker News page is ignored, as
            // there's nothing in Huck to show for it.
            .onOpenURL { url in
                linkRouter.open(url)
            }
            // Launch.
            .task {
                await interactionSync.refresh()
            }
            // Warm the main feeds, so the first visit to each is already
            // populated instead of loading on appear.
            .task(priority: .medium) {
                await api.warmLaunchFeeds(includingThumbnails: thumbnailSize != .hidden)
            }
            // Collections changed on the user's other devices, for the app's lifetime.
            .task {
                await collectionsStore.observeCloudChanges()
            }
            // MetricKit's crash and performance reports, for the app's lifetime.
            .task {
                await DiagnosticsStore.shared.observe()
            }
            // Returning to the foreground, where the drift most likely happened —
            // the user may have been on the HN site in between. Re-derive the session
            // first, since the auth cookie may have expired or changed while away.
            // Collections re-merge too, in case iCloud changed them while suspended.
            // `onChange` doesn't fire for the initial phase, so this doesn't double
            // up with `.task` or the stores' launch work.
            .onChange(of: scenePhase) { _, phase in
                guard phase == .active else { return }
                session.refresh()
                Task { await interactionSync.refresh() }
                collectionsStore.syncWithCloud()
            }
            // The single reaction to the account changing, however it changed — the
            // gate's login sheet, the Account tab, an expiry noticed on foreground.
            // Every per-user store is re-pointed here, so no login path can leave one
            // behind. Order matters: the stores key their persistence off the session,
            // so reconciling before they reload would write the new account's state
            // into the old account's file.
            .onChange(of: session.account) {
                interactionStore.loadForCurrentUser()
                recentlyViewedStore.adoptGuestHistory()
                Task { await interactionSync.refresh() }
            }
    }
}

#Preview {
    ContentView(api: HackerNewsAPI.live)
}
