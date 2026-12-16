//
//  FeedView.swift
//  Huck
//
//  Created by James Asbury on 12/23/25.
//

import SwiftUI

/// The app's one screen: the feed, with Search and the account at the top
/// right, and New Post and Settings in a ••• menu at the top left. Each
/// opens as a sheet.
struct FeedView: View {
    @State private var path = NavigationPath()

    /// The feed or collection on screen, picked from the pills under the title.
    /// Kept in scene storage so the app reopens on the one it was left on.
    @SceneStorage("feed.kind") private var feedTab = FeedTab.topStories

    /// The page open over the feed, if any.
    @State private var sheet: FeedSheet?

    /// The search sheet's query, kept between visits.
    @State private var searchText = ""

    /// Links opened from outside the app, which open in the feed.
    @Environment(LinkRouter.self) private var linkRouter

    var body: some View {
        // Side by side when there's room: the feed on the left, the comments of
        // the story opened from it on the right. Restored under a new ID, as
        // paths saved by the old home page could start with a pushed feed.
        ThreadSplitNavigation(restorationID: "feedRoot", path: $path, opensRoutedLinks: true) {
            StoryFeedView(selection: $feedTab, path: $path)
                .toolbar {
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
                .navigationDestination(for: ItemNavigation.self) { navigation in
                    StoryDetailsView(from: navigation, path: $path)
                }
        }
        .storyActionsEnabled()
        .sheet(item: $sheet) { sheet in
            Group {
                switch sheet {
                case .search: SearchView(searchText: $searchText, feedTab: feedTab)
                case .account: AccountView()
                case .settings: SettingsView()
                case .debug: DebugView()
                }
            }
            .tint(.primary)
        }
        // A link from outside opens in the feed, so the page over it gets out
        // of the way.
        .onChange(of: linkRouter.pending) { _, pending in
            if pending != nil { sheet = nil }
        }
    }
}

/// The pages the feed's toolbar opens as sheets.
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
/// page's navigation stack.
private struct SheetCloseButton: ViewModifier {
    @Environment(\.dismiss) private var dismiss

    func body(content: Content) -> some View {
        content.toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(role: .close) { dismiss() }
            }
        }
    }
}

extension View {
    /// Adds a close button, for the root of a page shown as a sheet.
    func closesSheet() -> some View {
        modifier(SheetCloseButton())
    }
}
