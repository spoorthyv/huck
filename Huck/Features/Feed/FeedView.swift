//
//  FeedView.swift
//  Huck
//
//  Created by James Asbury on 12/23/25.
//

import SwiftUI

/// The app's front: the feed, and the pages beside it. With the feed's tabs
/// along the bottom, Search and the account sit at the top right, and New
/// Post and Settings in a ••• menu at the top left, each opening as a
/// sheet. With its tabs on top, the top bar is empty, and the feed, the
/// account, Search and Settings are pages switched between from a small
/// glass tab bar along the bottom.
struct FeedView: View {
    @State private var path = NavigationPath()

    /// The feed or collection on screen, picked from the pills under the title.
    /// Kept in scene storage so the app reopens on the one it was left on.
    @SceneStorage("feed.kind") private var feedTab = FeedTab.topStories

    /// The page open over the feed, if any.
    @State private var sheet: FeedSheet?

    /// The page showing, with the tabs on top.
    @State private var page: FeedSheet?

    /// The search sheet's query, kept between visits.
    @State private var searchText = ""

    /// Whether the keyboard is up, which the tab bar goes behind, as the
    /// system's does, rather than riding up over Search's field.
    @State private var isKeyboardShown = false

    /// The space kept clear along the bottom of the screen, for the home
    /// indicator: none on an iPhone with a Home button.
    @State private var bottomSafeArea: CGFloat = 0

    /// Links opened from outside the app, which open in the feed.
    @Environment(LinkRouter.self) private var linkRouter

    /// Where the feed's tabs are, which decides where its buttons go.
    @AppStorage(FeedTabsPosition.storageKey) private var tabsPosition: FeedTabsPosition = .top

    var body: some View {
        Group {
            if tabsPosition == .top {
                pages
            } else {
                feed
            }
        }
        .sheet(item: $sheet) { sheet in
            pageView(sheet)
        }
        // A link from outside opens in the feed, so the page over it, or
        // showing in its place, gets out of the way.
        .onChange(of: linkRouter.pending) { _, pending in
            if pending != nil {
                sheet = nil
                page = nil
            }
        }
    }

    private var feed: some View {
        // Side by side when there's room: the feed on the left, the comments of
        // the story opened from it on the right. Restored under a new ID, as
        // paths saved by the old home page could start with a pushed feed.
        ThreadSplitNavigation(restorationID: "feedRoot", path: $path, opensRoutedLinks: true) {
            StoryFeedView(selection: $feedTab, path: $path)
                .toolbar {
                    if tabsPosition == .bottom {
                        topBarButtons
                    }
                }
                .navigationDestination(for: ItemNavigation.self) { navigation in
                    StoryDetailsView(from: navigation, path: $path)
                }
        }
        .storyActionsEnabled()
    }

    /// The feed and the pages switched between from the tab bar. The feed
    /// stays put while another page shows, so it's where it was left.
    private var pages: some View {
        ZStack {
            feed
                .opacity(page == nil ? 1 : 0)
                .allowsHitTesting(page == nil)
                .accessibilityHidden(page != nil)
            if let page {
                pageView(page)
                    // A page in its tab, not a sheet, has nothing to close.
                    .environment(\.closesAsSheet, false)
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.bottom } action: {
            bottomSafeArea = $0
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if !isKeyboardShown {
                FeedTabBar(page: $page)
                    .padding(.bottom, -FeedTabBar.lowering(below: bottomSafeArea))
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
            isKeyboardShown = true
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            isKeyboardShown = false
        }
    }

    private func pageView(_ page: FeedSheet) -> some View {
        Group {
            switch page {
            case .search: SearchView(searchText: $searchText, feedTab: feedTab)
            case .account: AccountView()
            case .settings: SettingsView()
            case .debug: DebugView()
            }
        }
        .tint(.primary)
    }
}

extension FeedView {
    /// The ••• menu at the top left, and Search and the account at the
    /// top right.
    @ToolbarContentBuilder
    private var topBarButtons: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Menu("More", systemImage: "ellipsis") {
                FeedMenu(path: $path, sheet: $sheet)
                    // Icons match their text, not the app's orange tint.
                    .tint(.primary)
            }
            .accessibilityIdentifier("More")
        }
        // Separate items, which still share one glass capsule.
        ToolbarItem(placement: .topBarTrailing) {
            Button("Search", systemImage: "magnifyingglass") { sheet = .search }
                .accessibilityIdentifier("Search")
        }
        ToolbarItem(placement: .topBarTrailing) {
            Button("Account", systemImage: "person.crop.circle") { sheet = .account }
                .accessibilityIdentifier("Account")
        }
    }
}

/// The tab bar along the bottom, with the feed's tabs on top: icons alone,
/// in a small Liquid Glass capsule the pages scroll beneath, for the News
/// Feed, the account and Settings, and Debug when it's on. The page showing
/// sits on a wider pill that slides between tabs. Search is split off into
/// its own glass circle beside it.
private struct FeedTabBar: View {
    /// The page showing; `nil` for the feed.
    @Binding var page: FeedSheet?

    /// Debug mode, switched on in Settings. Re-checked against the build, so a
    /// setting left on while developing never shows in a release build.
    @AppStorage(DebugMode.enabledKey) private var isDebugModeEnabled = false

    @Namespace private var selection

    @Environment(\.colorScheme) private var colorScheme

    /// In dark mode the glass is tinted toward black, so the bar reads as a
    /// dark, see-through strip rather than grey; light mode keeps plain glass.
    private var glass: Glass {
        colorScheme == .dark ? .regular.tint(.black.opacity(0.4)).interactive() : .regular.interactive()
    }

    /// The pill behind the page showing: a lighter tint of the bar.
    private var selectionFill: Color {
        colorScheme == .dark ? .white.opacity(0.12) : .primary.opacity(0.12)
    }

    /// Icons of the tabs not showing: a little softer than the selected one,
    /// but well short of the system's grey secondary.
    private static let unselectedStyle = Color.primary.opacity(0.8)

    /// A tab's size, and its selected pill's.
    private static let tabSize = CGSize(width: 64, height: 44)

    /// The bar's height, which the Search circle matches.
    private static let height: CGFloat = 58

    /// How far the bar sits down into the space kept clear for the home
    /// indicator: 13pt, so it's lower on the screen, as the system's floating
    /// bars are, while staying 8pt above the indicator, which runs about
    /// 13pt up from the screen's edge. Less where that space is shallower,
    /// and none without one, on an iPhone with a Home button.
    static func lowering(below bottomSafeArea: CGFloat) -> CGFloat {
        min(13, max(bottomSafeArea - 21, 0))
    }

    var body: some View {
        HStack(spacing: 8) {
            HStack(spacing: 0) {
                tab("News Feed", systemImage: "newspaper", for: nil)
                tab("Account", systemImage: "person", for: .account)
                tab("Settings", systemImage: "gearshape", for: .settings)
                if isDebugModeEnabled, DebugMode.isAvailable {
                    tab("Debug", systemImage: "ladybug", for: .debug)
                }
            }
            .padding(.horizontal, 5)
            .frame(height: Self.height)
            .glassEffect(glass, in: .capsule)

            searchButton
        }
    }

    /// One of the bar's tabs: its icon alone, its title read by VoiceOver.
    private func tab(_ title: String, systemImage: String, for target: FeedSheet?) -> some View {
        let isSelected = page == target
        return Button {
            withAnimation(.snappy(duration: 0.25)) { page = target }
        } label: {
            Image(systemName: systemImage)
                .symbolVariant(isSelected ? .fill : .none)
                .font(.system(size: 20, weight: .medium))
                .foregroundStyle(isSelected ? Color.primary : Self.unselectedStyle)
                .frame(width: Self.tabSize.width, height: Self.tabSize.height)
                .background {
                    if isSelected {
                        Capsule()
                            .fill(selectionFill)
                            .matchedGeometryEffect(id: "selection", in: selection)
                    }
                }
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(LocalizedStringKey(title))
        .accessibilityIdentifier(title)
        .accessibilityAddTraits(isSelected ? [.isSelected, .isButton] : .isButton)
    }

    /// Search, in its own glass circle at the end of the bar.
    private var searchButton: some View {
        let isSelected = page == .search
        return Button {
            withAnimation(.snappy(duration: 0.25)) { page = .search }
        } label: {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 20, weight: isSelected ? .bold : .medium))
                .foregroundStyle(isSelected ? Color.primary : Self.unselectedStyle)
                .frame(width: Self.height, height: Self.height)
                .background {
                    if isSelected {
                        Circle().fill(selectionFill)
                            .padding((Self.height - Self.tabSize.height) / 2)
                    }
                }
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .glassEffect(glass, in: .circle)
        .accessibilityLabel("Search")
        .accessibilityIdentifier("Search")
        .accessibilityAddTraits(isSelected ? [.isSelected, .isButton] : .isButton)
    }
}

/// The pages the feed's buttons open: as sheets with the feed's tabs along
/// the bottom, in its place with them on top.
private enum FeedSheet: String, Identifiable {
    case search
    case account
    case settings
    case debug

    var id: Self { self }
}

/// The feed's ••• menu: New Post, Hide Read, Settings, and Debug when it's
/// on. Its own view so it can read `composeNewPost`, which
/// `storyActionsEnabled()` supplies only to the views inside the navigation
/// stack.
private struct FeedMenu: View {
    @Binding var path: NavigationPath
    @Binding var sheet: FeedSheet?
    @Environment(\.composeNewPost) private var composeNewPost
    @Environment(\.openThread) private var openThread

    /// Debug mode, switched on in Settings. Re-checked against the build, so a
    /// setting left on while developing never shows in a release build.
    @AppStorage(DebugMode.enabledKey) private var isDebugModeEnabled = false

    /// The feeds' filters, of which Hide Read is switched here as well as in
    /// Settings.
    @AppStorage(FeedSettings.filtersKey) private var feedFilters = FeedFilters()

    private var hidesRead: Binding<Bool> {
        Binding {
            feedFilters.contains(.hideRead)
        } set: { isOn in
            feedFilters.set(.hideRead, isOn: isOn)
        }
    }

    var body: some View {
        Button("New Post", systemImage: "square.and.pencil") {
            composeNewPost { openThread(.textStory(id: $0), from: $path) }
        }
        // A checkmark when on. The feed reacts to the shared filters, so it
        // updates as the menu closes.
        Section {
            Toggle("Hide Read", systemImage: "eye.slash", isOn: hidesRead)
        }
        Section {
            Button("Settings", systemImage: "gearshape") { sheet = .settings }
            if isDebugModeEnabled, DebugMode.isAvailable {
                Button("Debug", systemImage: "ladybug") { sheet = .debug }
            }
        }
    }
}

/// A close button for a page shown as a sheet. Put it on the root of the
/// page's navigation stack. Shown in a tab instead, the page has none.
private struct SheetCloseButton: ViewModifier {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.closesAsSheet) private var closesAsSheet

    func body(content: Content) -> some View {
        content.toolbar {
            if closesAsSheet {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) { dismiss() }
                }
            }
        }
    }
}

extension EnvironmentValues {
    /// Whether a page is shown as a sheet, with a button to close it, rather
    /// than in a tab.
    @Entry var closesAsSheet = true
}

extension View {
    /// Adds a close button, for the root of a page shown as a sheet.
    func closesSheet() -> some View {
        modifier(SheetCloseButton())
    }
}
