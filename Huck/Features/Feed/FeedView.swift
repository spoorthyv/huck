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

    /// The pages kept once opened, so going back to them is instant rather
    /// than building them afresh, which held up the tab bar's animations.
    @State private var keptPages: Set<FeedSheet> = []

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
            ForEach(FeedSheet.kept.filter { keptPages.contains($0) || page == $0 }) { kept in
                tabPage(kept)
                    .opacity(page == kept ? 1 : 0)
                    .allowsHitTesting(page == kept)
                    .accessibilityHidden(page != kept)
            }
            if let page, !FeedSheet.kept.contains(page) {
                tabPage(page)
            }
        }
        .onChange(of: page) { _, page in
            if let page, FeedSheet.kept.contains(page) { keptPages.insert(page) }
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

    /// A page in its tab, which, not being a sheet, has nothing to close.
    private func tabPage(_ page: FeedSheet) -> some View {
        pageView(page)
            .environment(\.closesAsSheet, false)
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

    /// Where the clear glass lens stands along the tabs while a finger's on
    /// them, as on the system's tab bar: it shows the moment the finger comes
    /// down, follows it, and the tab under it is chosen on letting go. `nil`
    /// with no finger down.
    @State private var lensX: CGFloat?

    /// Whether the bar's glass, and the lens with it, have swollen for a
    /// finger on the tabs: set alongside the lens, but grown more gently.
    @State private var isSwollen = false

    /// The finger on the tabs, if any: where and when it came down.
    @State private var touch: (startX: CGFloat, start: ContinuousClock.Instant, x: CGFloat)?

    /// A touch let go sooner than this, and moved less than `tapDistance`, is
    /// a tap: the lens goes at once and the selection slides over, rather
    /// than the lens settling onto the tab.
    private static let tapDuration: Duration = .milliseconds(200)
    private static let tapDistance: CGFloat = 3

    /// How long a finger on a tab other than the selected one waits before
    /// the lens shows, so a tap to switch tabs only slides the selection.
    /// On the selected tab, where a tap changes nothing, it shows at once.
    private static let switchDelay: Duration = .milliseconds(100)

    /// One of the bar's tabs: what it's called, its icon, and the page it shows.
    private struct BarTab {
        let title: String
        let systemImage: String
        let target: FeedSheet?
    }

    private var tabs: [BarTab] {
        var tabs = [
            BarTab(title: "News Feed", systemImage: "newspaper", target: nil),
            BarTab(title: "Account", systemImage: "person", target: .account),
            BarTab(title: "Settings", systemImage: "gearshape", target: .settings),
        ]
        if isDebugModeEnabled, DebugMode.isAvailable {
            tabs.append(BarTab(title: "Debug", systemImage: "ladybug", target: .debug))
        }
        return tabs
    }

    /// The space at either end of the row of tabs, inside the bar's glass.
    private static let inset: CGFloat = 5

    /// How far the bar's glass swells on every side while the lens is up.
    private static let swell: CGFloat = 5

    /// How the bar and lens swell: gentler than the lens's showing, so the
    /// glass is seen to grow.
    private static let swelling: Animation = .smooth(duration: 0.15)

    /// The lens's size as it shows, a little wider than a tab and as tall as
    /// the bar, and once swollen, as tall as the swollen bar, which it fills.
    private static let lensSize = CGSize(width: 72, height: height)
    private static let swollenLensSize = CGSize(width: 82, height: height + 2 * swell)

    /// In dark mode the glass is tinted toward black, so the bar reads as a
    /// dark, see-through strip rather than grey; light mode keeps plain glass.
    private var glass: Glass {
        colorScheme == .dark ? .regular.tint(.black.opacity(0.4)).interactive() : .regular.interactive()
    }

    /// The lens's glass: clear, but in dark mode tinted as the bar is, to
    /// take out the milky wash clear glass lays over a dark bar, so only its
    /// edge shows.
    private var lensGlass: Glass {
        colorScheme == .dark ? .clear.tint(.black.opacity(0.4)) : .clear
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
        let tabs = tabs
        HStack(spacing: 8) {
            HStack(spacing: 0) {
                ForEach(tabs.indices, id: \.self) { index in
                    tab(tabs[index], isUnderLens: lensX.map { self.index(at: $0, of: tabs.count) } == index)
                }
            }
            .padding(.horizontal, Self.inset)
            .frame(height: Self.height)
            // The glass swells while the lens is up, the tabs staying put.
            .padding(isSwollen ? Self.swell : 0)
            // Not interactive, unlike Search's: the lens answers a touch here,
            // and the glass swelling under it as well would only add a bounce.
            .glassEffect(glass.interactive(false), in: .capsule)
            .padding(isSwollen ? -Self.swell : 0)
            .overlay(alignment: .leading) {
                if let lensX {
                    lens(at: lensX, count: tabs.count)
                }
            }
            // Touching down shows the lens, which follows the finger; letting
            // go chooses the tab under it.
            // A UIKit recognizer, not a `DragGesture`: that reached the bar some
            // 80ms after the finger came down, which showed as a lag.
            .gesture(
                BarTouch { touchMoved(to: $0, tabs: tabs) } onEnded: {
                    touchEnded(at: $0, tabs: tabs)
                } onCancelled: {
                    touchCancelled()
                }
            )

            searchButton
        }
    }

    /// One of the bar's tabs: its icon alone, its title read by VoiceOver.
    /// Chosen by the bar's touch, so VoiceOver activates it here instead.
    private func tab(_ tab: BarTab, isUnderLens: Bool) -> some View {
        let isSelected = page == tab.target
        return Image(systemName: tab.systemImage)
            .symbolVariant(isSelected ? .fill : .none)
            .font(.system(size: 20, weight: .medium))
            .foregroundStyle(isSelected || isUnderLens ? Color.primary : Self.unselectedStyle)
            // Grown under the lens, as though seen through it.
            .scaleEffect(isUnderLens ? 1.15 : 1)
            .frame(width: Self.tabSize.width, height: Self.tabSize.height)
            .background {
                if isSelected {
                    Capsule()
                        .fill(selectionFill)
                        .matchedGeometryEffect(id: "selection", in: selection)
                        // The lens stands in for it while a finger's down.
                        .opacity(lensX == nil ? 1 : 0)
                }
            }
            .contentShape(.capsule)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(LocalizedStringKey(tab.title))
            .accessibilityIdentifier(tab.title)
            .accessibilityAddTraits(isSelected ? [.isSelected, .isButton] : .isButton)
            .accessibilityAction {
                withAnimation(.snappy(duration: 0.25)) { page = tab.target }
            }
    }

    /// Shows the lens under a finger on the tabs, then keeps it under the
    /// finger. On the selected tab it shows the moment the finger comes down;
    /// on another, once the finger's been held a moment or has moved, so a
    /// tap only slides the selection over.
    private func touchMoved(to x: CGFloat, tabs: [BarTab]) {
        guard let current = touch else {
            let start = ContinuousClock.now
            touch = (x, start, x)
            if tabs[index(at: x, of: tabs.count)].target == page {
                showLens(at: x)
            } else {
                Task { @MainActor in
                    try? await Task.sleep(for: Self.switchDelay)
                    guard let touch, touch.start == start, lensX == nil else { return }
                    showLens(at: touch.x)
                }
            }
            return
        }
        touch = (current.startX, current.start, x)
        if lensX != nil {
            withAnimation(.interactiveSpring(duration: 0.1)) { lensX = x }
        } else if abs(x - current.startX) >= Self.tapDistance {
            showLens(at: x)
        }
    }

    private func showLens(at x: CGFloat) {
        withAnimation(.snappy(duration: 0.08)) { lensX = x }
        withAnimation(Self.swelling) { isSwollen = true }
    }

    /// Chooses the tab under a finger let go. After a hold or a drag, the
    /// page changes at once, under the lens, and the lens settles onto its
    /// tab as it clears; after a tap, the lens goes and the selection slides
    /// over.
    private func touchEnded(at x: CGFloat, tabs: [BarTab]) {
        let isTap = lensX == nil || touch.map {
            ContinuousClock.now - $0.start < Self.tapDuration && abs(x - $0.startX) < Self.tapDistance
        } ?? true
        touch = nil
        let index = index(at: x, of: tabs.count)
        guard !isTap else {
            withAnimation(.snappy(duration: 0.25)) { page = tabs[index].target }
            withAnimation(.easeOut(duration: 0.1)) { lensX = nil }
            withAnimation(Self.swelling) { isSwollen = false }
            return
        }
        // The selection moves unanimated, hidden under the lens, so the new
        // page's layout isn't swept into the lens's animation.
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) { page = tabs[index].target }
        withAnimation(.snappy(duration: 0.18)) { lensX = center(of: index) }
        // Cleared partway through settling, not after it, so letting go
        // shows the selection without a wait.
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(90))
            guard touch == nil else { return }
            withAnimation(.easeOut(duration: 0.15)) { lensX = nil }
            withAnimation(Self.swelling) { isSwollen = false }
        }
    }

    /// Clears the lens when the system takes the touch, choosing nothing.
    private func touchCancelled() {
        touch = nil
        withAnimation(.easeOut(duration: 0.12)) { lensX = nil }
        withAnimation(Self.swelling) { isSwollen = false }
    }

    /// The clear glass lens, centred on the finger but held over the tabs.
    private func lens(at x: CGFloat, count: Int) -> some View {
        let centre = min(max(x, center(of: 0)), center(of: count - 1))
        let size = isSwollen ? Self.swollenLensSize : Self.lensSize
        return Color.clear
            .frame(width: size.width, height: size.height)
            .glassEffect(lensGlass, in: .capsule)
            .offset(x: centre - size.width / 2)
            .transition(.scale(scale: 0.9).combined(with: .opacity))
            .allowsHitTesting(false)
    }

    /// The middle of a tab, along the row of tabs.
    private func center(of index: Int) -> CGFloat {
        Self.inset + Self.tabSize.width * (CGFloat(index) + 0.5)
    }

    /// The tab nearest a point along the row of tabs.
    private func index(at x: CGFloat, of count: Int) -> Int {
        min(max(Int((x - Self.inset) / Self.tabSize.width), 0), count - 1)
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

/// A finger on the tab bar, from the moment it comes down: where it is along
/// the bar as it moves, where it's let go, and whether the system took it.
private struct BarTouch: UIGestureRecognizerRepresentable {
    let onChanged: (CGFloat) -> Void
    let onEnded: (CGFloat) -> Void
    let onCancelled: () -> Void

    func makeUIGestureRecognizer(context: Context) -> UILongPressGestureRecognizer {
        // A press that begins at once and may move anywhere: a drag that
        // starts on touching down.
        let recognizer = UILongPressGestureRecognizer()
        recognizer.minimumPressDuration = 0
        recognizer.allowableMovement = .greatestFiniteMagnitude
        return recognizer
    }

    func handleUIGestureRecognizerAction(_ recognizer: UILongPressGestureRecognizer, context: Context) {
        let x = context.converter.localLocation.x
        switch recognizer.state {
        case .began, .changed: onChanged(x)
        case .ended: onEnded(x)
        case .cancelled, .failed: onCancelled()
        default: break
        }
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

    /// The pages kept once opened in their tabs. Not Search, which brings up
    /// its field each time it's opened, nor Debug, seldom opened.
    static let kept: [FeedSheet] = [.account, .settings]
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
