//
//  SettingsView.swift
//  Huck
//
//  Created by James Asbury on 12/23/25.
//

import SwiftUI

/// Shared `@AppStorage` keys for feed-appearance preferences, so the Settings
/// toggle and the views that read a preference stay in sync on one identifier.
enum FeedSettings {
    static let displayStoryDomainKey = "feed.displayStoryDomain"
    /// The `FeedFilters` turned on in Settings.
    static let filtersKey = "feed.filters"
    /// Whether the feed's tabs are pages swiped between, rather than tapped
    /// to with stories that swipe for their actions. Off by default.
    static let swipesBetweenTabsKey = "feed.swipesBetweenTabs"
    /// Whether a story's card carries a heart that favorites it, in place of
    /// the bookmark that opens the save sheet. Off by default.
    static let showsFavoriteButtonKey = "feed.showsFavoriteButton"
    /// Whether the feed shows its large title over the stories. Off by
    /// default, with the tabs on top pinned in a glass bar instead.
    static let showsTitleKey = "feed.showsTitle"
}

/// Shared `@AppStorage` keys for how comments and posts are read.
enum ReadingSettings {
    /// Whether code is drawn as code — monospaced, in a block of its own — or
    /// as ordinary text. Defaults on.
    static let formatsCodeKey = "reading.formatsCode"
    /// Whether paragraphs quoted with `>` are set apart in an outlined box,
    /// or left as written. Defaults on.
    static let formatsQuotesKey = "reading.formatsQuotes"
    /// Whether new accounts' names are tinted green in threads, as on Hacker
    /// News. Defaults on. Off also skips the page read that finds them.
    static let highlightsNewUsersKey = "reading.highlightsNewUsers"
}

/// The app's preferences, opened from the feed's toolbar. It brings its own
/// `NavigationStack`; stories opened from Hidden Stories are pushed onto it.
struct SettingsView: View {
    @Environment(RecentlyViewedStore.self) private var recentlyViewedStore
    /// Counts the hidden stories for their row.
    @Environment(InteractionStore.self) private var interactionStore
    /// Counts the blocked users for their row.
    @Environment(BlockedUsersStore.self) private var blockedUsers

    /// Whether story cells show the link's domain after the title. Defaults on.
    @AppStorage(FeedSettings.displayStoryDomainKey) private var displayStoryDomain = true
    /// The feeds' filters, of which Hide Read is switched here.
    @AppStorage(FeedSettings.filtersKey) private var feedFilters = FeedFilters()
    @AppStorage(ThumbnailSize.storageKey) private var thumbnailSize: ThumbnailSize = .large
    @AppStorage(PillTabSize.storageKey) private var pillTabSize: PillTabSize = .default
    @AppStorage(ThumbnailPosition.storageKey) private var thumbnailPosition: ThumbnailPosition = .left
    @AppStorage(TitleTapAction.storageKey) private var titleTapAction: TitleTapAction = .link
    @AppStorage(FeedTabsPosition.storageKey) private var feedTabsPosition: FeedTabsPosition = .top
    @AppStorage(StoryStyle.storageKey) private var storyStyle: StoryStyle = .default
    @AppStorage(FeedSettings.swipesBetweenTabsKey) private var swipesBetweenTabs = false
    @AppStorage(FeedSettings.showsFavoriteButtonKey) private var showsFavoriteButton = false
    @AppStorage(FeedSettings.showsTitleKey) private var showsFeedTitle = false

    @AppStorage(ReadingSettings.formatsCodeKey) private var formatsCode = true
    @AppStorage(ReadingSettings.formatsQuotesKey) private var formatsQuotes = true
    @AppStorage(ReadingSettings.highlightsNewUsersKey) private var highlightsNewUsers = true

    /// The app's theme. Applied at the app's root, not here — this is only
    /// where it's chosen.
    @AppStorage(AppTheme.storageKey) private var appTheme = AppTheme.default

    /// Shows the Debug tab. Only offered where `DebugMode.isAvailable`.
    @AppStorage(DebugMode.enabledKey) private var isDebugModeEnabled = false
    /// Withhold writes to Hacker News, and whether to answer them as refused.
    /// See `PostingMode`.
    @AppStorage(PostingMode.dryRunKey) private var isPostingDryRun = false
    @AppStorage(PostingMode.simulatesFailureKey) private var simulatesPostingFailure = false

    @State private var isConfirmingClearHistory = false
    @State private var isEditingTabs = false

    /// Settings' own stack. Hidden Stories lists real story cells, so it's a
    /// story stack too: tapping one opens it here, in the sheet.
    @State private var path = NavigationPath()

    /// The Dry Run toggle's state: held on in a build with posting disabled,
    /// whatever the stored setting says.
    private var dryRunBinding: Binding<Bool> {
        Binding {
            PostingMode.isDryRun(dryRunSetting: isPostingDryRun)
        } set: {
            isPostingDryRun = $0
        }
    }

    /// Hide Read's switch.
    private var hidesRead: Binding<Bool> {
        Binding {
            feedFilters.contains(.hideRead)
        } set: { isOn in
            feedFilters.set(.hideRead, isOn: isOn)
        }
    }

    var body: some View {
        NavigationStack(path: $path) {
            List {
                // Every section takes the theme's row color.
                Group {
                    Section("Appearance") {
                        // The badge tracks the selection, so the row reads as the
                        // current theme at a glance.
                        SettingsMenuPicker(
                            title: "Theme",
                            systemImage: appTheme.systemImage,
                            color: .indigo,
                            selection: $appTheme
                        )
                    }

                    // How the feed's page is laid out: its tabs, its title,
                    // and which stories it lists.
                    Section {
                        SettingsMenuPicker(
                            title: "Tabs Position",
                            systemImage: feedTabsPosition.systemImage,
                            color: .indigo,
                            selection: $feedTabsPosition
                        )
                        Toggle(isOn: $showsFeedTitle) {
                            Label {
                                Text("Feed Title")
                            } icon: {
                                SettingsIcon(systemImage: "textformat.size", color: .teal)
                            }
                        }
                        // Swiping a story then turns the page instead, so its
                        // actions are left to its long-press menu.
                        Toggle(isOn: $swipesBetweenTabs) {
                            Label {
                                Text("Swipe Between Tabs")
                            } icon: {
                                SettingsIcon(systemImage: "arrow.left.and.right", color: .purple)
                            }
                        }
                        Toggle(isOn: hidesRead) {
                            Label {
                                Text("Hide Read")
                            } icon: {
                                SettingsIcon(systemImage: "eye.slash", color: .indigo)
                            }
                        }
                        SettingsMenuPicker(
                            title: "Tab Size",
                            systemImage: "capsule",
                            color: .teal,
                            selection: $pillTabSize
                        )
                        // The same editor as the feed's Edit Tabs page.
                        SettingsRow(
                            title: "Edit Tabs",
                            systemImage: "slider.horizontal.3",
                            iconColor: .orange
                        ) {
                            isEditingTabs = true
                        }
                    } header: {
                        Text("Feed Layout")
                    }

                    // How each story looks in the feed, and what tapping it
                    // opens.
                    Section {
                        SettingsMenuPicker(
                            title: "Story Style",
                            systemImage: "rectangle.grid.1x2",
                            color: .pink,
                            selection: $storyStyle
                        )
                        SettingsMenuPicker(
                            title: "Thumbnail Size",
                            systemImage: "photo",
                            color: .orange,
                            selection: $thumbnailSize
                        )
                        // Nothing to place while thumbnails are hidden.
                        if thumbnailSize != .hidden {
                            SettingsMenuPicker(
                                title: "Thumbnail Position",
                                systemImage: thumbnailPosition.systemImage,
                                color: .green,
                                selection: $thumbnailPosition
                            )
                        }
                        Toggle(isOn: $displayStoryDomain) {
                            Label {
                                Text("Display Story Domain")
                            } icon: {
                                SettingsIcon(systemImage: "globe", color: .blue)
                            }
                        }
                        // The bookmark's save sheet is then a long press on
                        // the story, or a swipe, away.
                        Toggle(isOn: $showsFavoriteButton) {
                            Label {
                                Text("Favorite Button on Stories")
                            } icon: {
                                SettingsIcon(systemImage: "heart.fill", color: .red)
                            }
                        }
                        // The thumbnail opens the other.
                        SettingsMenuPicker(
                            title: "Title Opens",
                            systemImage: titleTapAction.systemImage,
                            color: .blue,
                            selection: $titleTapAction
                        )
                    } header: {
                        Text("Stories")
                    }

                    Section {
                        Toggle(isOn: $formatsCode) {
                            Label {
                                Text("Format Code")
                            } icon: {
                                SettingsIcon(systemImage: "chevron.left.forwardslash.chevron.right", color: .teal)
                            }
                        }
                        Toggle(isOn: $formatsQuotes) {
                            Label {
                                Text("Format Quotes")
                            } icon: {
                                SettingsIcon(systemImage: "quote.opening", color: .purple)
                            }
                        }
                        Toggle(isOn: $highlightsNewUsers) {
                            Label {
                                Text("Highlight New Users")
                            } icon: {
                                SettingsIcon(systemImage: "person.badge.clock", color: .green)
                            }
                        }
                    } header: {
                        Text("Comments")
                    }

                    Section("Activity") {
                        NavigationLink(value: SettingsPage.hiddenStories) {
                            Label {
                                Text("Hidden Stories")
                            } icon: {
                                SettingsIcon(systemImage: "eye.slash", color: .gray)
                            }
                        }
                        .badge(interactionStore.hiddenIDs.count)
                        NavigationLink(value: SettingsPage.blockedUsers) {
                            Label {
                                Text("Blocked Users")
                            } icon: {
                                SettingsIcon(systemImage: "person.slash", color: .red)
                            }
                        }
                        .badge(blockedUsers.usernames.count)
                        SettingsRow(
                            title: "Clear Viewing History",
                            systemImage: "clock.arrow.circlepath",
                            iconColor: .orange
                        ) {
                            isConfirmingClearHistory = true
                        }
                    }

                    HackerNewsAccountSection()

                    SupportSection()

                    Section("Acknowledgements") {
                        HuckAcknowledgement()
                    }

                    Section {
                        LabeledContent("Version", value: BuildConfiguration.version)
                            // Selectable, so it can be pasted into a bug report.
                            .textSelection(.enabled)
                    }

                    if DebugMode.isAvailable {
                        Section {
                            Toggle(isOn: $isDebugModeEnabled) {
                                Label {
                                    Text("Debug Mode")
                                } icon: {
                                    SettingsIcon(systemImage: "ladybug", color: .gray)
                                }
                            }
                        } header: {
                            Text("Developer")
                        } footer: {
                            Text("Adds a Debug button to the feed, with counts of every API request the app makes.")
                        }

                        Section {
                            Toggle(isOn: dryRunBinding) {
                                Label {
                                    Text("Dry Run")
                                } icon: {
                                    SettingsIcon(systemImage: "testtube.2", color: .gray)
                                }
                            }
                            // A build with posting disabled is always a dry run.
                            .disabled(BuildConfiguration.isPostingDisabled)
                            Toggle(isOn: $simulatesPostingFailure) {
                                Label {
                                    Text("Simulate Failure")
                                } icon: {
                                    SettingsIcon(systemImage: "exclamationmark.triangle", color: .gray)
                                }
                            }
                            .disabled(!PostingMode.isDryRun(dryRunSetting: isPostingDryRun))
                        } footer: {
                            if BuildConfiguration.isPostingDisabled {
                                Text("""
                                Posting is disabled in this build, so comments, posts, and deletions are never sent \
                                to Hacker News. Simulate Failure answers them as refused instead of accepted.
                                """)
                            } else {
                                Text("""
                                Dry Run keeps comments, posts, and deletions from being sent to Hacker News; the app \
                                carries on as if they were accepted. Simulate Failure answers them as refused instead.
                                """)
                            }
                        }
                    }
                }
                .themedRowBackground()
            }
            .themedScreenBackground(grouped: true)
            // Toggles and the picker are content, so they take the theme's
            // accent — its switch color, for the switches; the toolbar and
            // the alert below follow the primary chrome tint.
            .themeTint()
            .themedSwitches()
            .navigationTitle("Settings")
            .closesSheet()
            .sheet(isPresented: $isEditingTabs) {
                FeedTabsEditor(isSheet: true)
            }
            .alert("Clear Viewing History?", isPresented: $isConfirmingClearHistory) {
                Button("Clear", role: .destructive) {
                    recentlyViewedStore.clearHistory()
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This will remove your list of recently viewed stories. This can't be undone.")
            }
            .navigationDestination(for: SettingsPage.self) { page in
                switch page {
                case .hiddenStories:
                    HiddenStoriesView(path: $path)
                case .blockedUsers:
                    BlockedUsersView()
                }
            }
            .navigationDestination(for: ItemNavigation.self) { navigation in
                StoryDetailsView(from: navigation, path: $path)
            }
        }
        // The same story handling as the app's own stacks, for the story cells
        // Hidden Stories shows. Applied here rather than inherited from the
        // account tab: its browser would try to present from behind this
        // sheet, and its links would land on the account tab's stack.
        .inAppBrowser(path: $path)
        .storyActionsEnabled()
    }
}

/// The pages Settings pushes onto its own stack.
private enum SettingsPage: Hashable {
    case hiddenStories
    case blockedUsers
}

/// Where a Hacker News account is managed. Accounts are created, changed, and
/// deleted on Hacker News, not in Huck — this mirrors the login screen's
/// "Create an account" link with the way to manage or delete one. Its own view
/// for the same reason as `SupportSection`.
private struct HackerNewsAccountSection: View {
    @Environment(\.openInAppBrowser) private var openInAppBrowser

    var body: some View {
        Section {
            SettingsRow(
                title: "Manage Account",
                systemImage: "person.crop.circle",
                iconColor: .orange
            ) {
                openInAppBrowser(SupportLinks.accountFAQ)
            }
        } header: {
            Text("Hacker News Account")
        } footer: {
            footer
                // The FAQ link opens in the in-app browser, as the row does,
                // rather than leaving for Safari.
                .environment(\.openURL, OpenURLAction { url in
                    openInAppBrowser(url)
                    return .handled
                })
        }
    }

    private var footer: Text {
        var faq = AttributedString(localized: "Hacker News FAQ")
        faq.link = SupportLinks.accountFAQ
        return Text("Accounts are created and managed on Hacker News. To delete yours, email hn@ycombinator.com, as outlined in the \(faq).")
    }
}

/// Where to get help, and the rules posting follows. Its own view so it reads
/// `openInAppBrowser` from inside Settings' stack, where `.inAppBrowser(path:)`
/// provides it — `SettingsView` itself sits above that modifier, so it would
/// only see the default, which opens nothing.
private struct SupportSection: View {
    @Environment(\.openInAppBrowser) private var openInAppBrowser

    var body: some View {
        Section {
            SettingsRow(
                title: "Report a Problem",
                systemImage: "ant",
                iconColor: .blue
            ) {
                openInAppBrowser(SupportLinks.reportProblem)
            }
            SettingsRow(
                title: "Privacy Policy",
                systemImage: "hand.raised.fill",
                iconColor: .blue
            ) {
                openInAppBrowser(SupportLinks.privacyPolicy)
            }
            SettingsRow(
                title: "Community Guidelines",
                systemImage: "text.book.closed",
                iconColor: .orange
            ) {
                openInAppBrowser(SupportLinks.guidelines)
            }
            SettingsRow(
                title: "Y Combinator's Terms",
                systemImage: "doc.text",
                iconColor: .gray
            ) {
                openInAppBrowser(SupportLinks.legal)
            }
        } header: {
            Text("Support")
        } footer: {
            VStack(alignment: .leading, spacing: 8) {
                Text("Huck is open source. Problems are reported as issues on GitHub; include the version below.")
                Text("Huck is an independent app, not affiliated with Y Combinator or Hacker News in any way.")
            }
        }
    }
}

/// Thanks to the dog the app is named after, with his photo — kept small, so
/// it sits in a row like the rest of Settings rather than taking it over.
/// Tapping the photo zooms it up to fill the screen.
private struct HuckAcknowledgement: View {
    @State private var isShowingPortrait = false
    @Namespace private var namespace

    var body: some View {
        HStack(spacing: 14) {
            Image(.huck)
                .resizable()
                .scaledToFill()
                .frame(width: 64, height: 64)
                .clipShape(.rect(cornerRadius: 14))
                // The full-size photo grows out of this one, and shrinks back
                // into it.
                .matchedTransitionSource(id: Self.portraitID, in: namespace) { source in
                    source.clipShape(.rect(cornerRadius: 14))
                }
                // A gesture rather than a button, so the row reads as a note
                // rather than a link.
                .onTapGesture { isShowingPortrait = true }
                .accessibilityLabel("Huck, holding a pink ball")
                .accessibilityHint("Shows a larger photo")
                .accessibilityAddTraits(.isButton)
            Text("A special thanks to the real Huck for letting me use his name and likeness.")
                .font(.subheadline)
        }
        .padding(.vertical, 4)
        .fullScreenCover(isPresented: $isShowingPortrait) {
            HuckPortrait()
                .navigationTransition(.zoom(sourceID: Self.portraitID, in: namespace))
        }
    }

    private static let portraitID = "huck"
}

/// Huck's photo, as large as the screen allows, on black as in Photos. Closed
/// with its button, a tap anywhere, or the zoom's own swipe down.
private struct HuckPortrait: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Color.black
                .ignoresSafeArea()
            Image(.huckPortrait)
                .resizable()
                .scaledToFit()
                .clipShape(.rect(cornerRadius: 24))
                .padding()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .accessibilityLabel("Huck, holding a pink ball")
            Button("Close", systemImage: "xmark") {
                dismiss()
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.glass)
            .buttonBorderShape(.circle)
            .controlSize(.large)
            .padding()
        }
        .contentShape(.rect)
        .onTapGesture { dismiss() }
        // Dark just here, for the glass button on black, without changing the
        // app's appearance behind it.
        .environment(\.colorScheme, .dark)
    }
}

/// Where Settings' Support rows lead. Fixed, always-valid URLs.
private enum SupportLinks {
    /// A new issue on Huck's repository, which offers the bug report form.
    static let reportProblem = URL(string: "https://github.com/jasbury1/huck/issues/new/choose")!
    /// Huck's privacy policy, `PRIVACY.md` at the repository's root, as GitHub
    /// renders it on the main branch.
    static let privacyPolicy = URL(string: "https://github.com/jasbury1/huck/blob/main/PRIVACY.md")!
    /// Hacker News' FAQ, which covers changing an account and asking for one to
    /// be deleted — there's no page that does either itself.
    static let accountFAQ = URL(string: "https://news.ycombinator.com/newsfaq.html")!
    /// Hacker News' community guidelines.
    static let guidelines = URL(string: "https://news.ycombinator.com/newsguidelines.html")!
    /// Y Combinator's terms of use and privacy policy, which cover Hacker
    /// News — the "Legal" link in its footer.
    static let legal = URL(string: "https://www.ycombinator.com/legal/")!
}

/// A single tappable settings row styled like the iOS Settings app: a colored
/// SF Symbol inside a small rounded-rectangle badge, followed by a title.
private struct SettingsRow: View {
    let title: LocalizedStringKey
    let systemImage: String
    let iconColor: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label {
                Text(title)
                    .foregroundStyle(.primary)
            } icon: {
                SettingsIcon(systemImage: systemImage, color: iconColor)
            }
            // The whole row takes the tap, not only its label.
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

/// A choice offered by a `SettingsMenuPicker`: a title, and an icon that's
/// shown beside it in the menu.
private protocol SettingsMenuOption: Hashable, Identifiable, CaseIterable
    where AllCases: RandomAccessCollection {
    var title: LocalizedStringKey { get }
    var systemImage: String { get }
}

extension AppTheme: @MainActor SettingsMenuOption {}
extension ThumbnailPosition: @MainActor SettingsMenuOption {}
extension ThumbnailSize: @MainActor SettingsMenuOption {}
extension TitleTapAction: @MainActor SettingsMenuOption {}
extension FeedTabsPosition: @MainActor SettingsMenuOption {}
extension PillTabSize: @MainActor SettingsMenuOption {}
extension StoryStyle: @MainActor SettingsMenuOption {}

/// A settings row that picks one of several options from a menu. The row shows
/// just the chosen option's title; each option's icon appears only in the menu.
/// A `Picker` of `Label`s can't do this — it repeats the chosen option's icon
/// in the row.
private struct SettingsMenuPicker<Option: SettingsMenuOption>: View {
    let title: LocalizedStringKey
    let systemImage: String
    let color: Color
    @Binding var selection: Option

    var body: some View {
        LabeledContent {
            Menu {
                Picker(title, selection: $selection) {
                    ForEach(Option.allCases) { option in
                        Label(option.title, systemImage: option.systemImage)
                            .tag(option)
                    }
                }
            } label: {
                // Drawn to match a menu `Picker`'s value: secondary text and
                // the up-down chevron. `Color.secondary` rather than the
                // `.secondary` style, which the menu's button dims again.
                HStack(spacing: 4) {
                    Text(selection.title)
                    Image(systemName: "chevron.up.chevron.down")
                        .imageScale(.small)
                }
                .foregroundStyle(Color.secondary)
            }
        } label: {
            Label {
                Text(title)
            } icon: {
                SettingsIcon(systemImage: systemImage, color: color)
            }
        }
    }
}

/// The iOS Settings-style icon badge: a colored SF Symbol in a small
/// rounded-rectangle. Shared by tappable rows and toggle rows.
struct SettingsIcon: View {
    let systemImage: String
    let color: Color

    var body: some View {
        // Fitted into a fixed inner box rather than sized by font, so a wide
        // symbol (the code brackets, the eye) keeps the same margin to the
        // badge's edge as a narrow one, as in the Settings app.
        Image(systemName: systemImage)
            .resizable()
            .scaledToFit()
            .fontWeight(.semibold)
            .frame(width: 18, height: 18)
            .foregroundStyle(.white)
            .frame(width: 28, height: 28)
            .background(color, in: RoundedRectangle(cornerRadius: 6))
    }
}

#Preview {
    SettingsView()
        .environment(RecentlyViewedStore(session: UserSession()))
        .environment(InteractionStore(session: UserSession()))
        .environment(BlockedUsersStore())
        .environment(UserSession())
}

#Preview("Acknowledgements") {
    List {
        Section("Acknowledgements") {
            HuckAcknowledgement()
        }
    }
}

#Preview("Huck Portrait") {
    HuckPortrait()
}
