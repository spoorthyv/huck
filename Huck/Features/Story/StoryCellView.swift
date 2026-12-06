//
//  StoryCellView.swift
//  Huck
//
//  Created by James Asbury on 12/28/25.
//

import SwiftUI

struct StoryCellView: View {
    @Environment(\.hackerNews) private var api
    /// The story's model, owned and retained by its feed (`StoryFeed`). Reading its
    /// `@Observable` properties in the body keeps the row in sync, and because
    /// the same instance survives recycling the row never resets to a placeholder.
    let storyData: StoryModel

    @Binding var path: NavigationPath

    /// Opens link posts in the standardized in-app Safari browser.
    @Environment(\.openInAppBrowser) private var openInAppBrowser
    @Environment(\.openThread) private var openThread

    /// Which side the thumbnail sits on, and how large it is; set from the
    /// Thumbnail Position and Thumbnail Size settings.
    @Environment(\.thumbnailPosition) private var thumbnailPosition
    @Environment(\.thumbnailSize) private var thumbnailSize
    private var showsThumbnail: Bool { thumbnailSize.side != nil }

    /// Whether this row draws a thumbnail: not when thumbnails are hidden, nor
    /// for a text post — an Ask HN, say — which links nowhere and so has no
    /// image, letting its title take the row's full width instead.
    private var showsRowThumbnail: Bool { showsThumbnail && storyData.storyType != .text }

    /// Shared interaction state (drives the upvote arrow's color) and the upvote
    /// action (handles the login gate and the vote toggle).
    @Environment(InteractionStore.self) private var interactionStore
    @Environment(\.upvote) private var upvote
    @Environment(\.favorite) private var favorite

    /// Per-user recently-viewed record: read to grey a seen title, written when
    /// the story is opened.
    @Environment(RecentlyViewedStore.self) private var recentlyViewedStore

    /// Whether to show the link's domain after the title; set in Settings.
    @AppStorage(FeedSettings.displayStoryDomainKey) private var displayStoryDomain = true

    private var storyId: Int { storyData.id }

    private var isUpvoted: Bool { interactionStore.interaction(for: storyId).isUpvoted }
    private var isFavorited: Bool { interactionStore.interaction(for: storyId).isFavorited }

    /// Whether the current user has already opened this story — its title is greyed.
    private var isViewed: Bool { recentlyViewedStore.hasViewed(storyId) }

    /// The fetched score plus any optimistic vote adjustment from the shared store,
    /// so this row stays in sync with the story's other views.
    private var displayedScore: Int { storyData.score + interactionStore.scoreDelta(for: storyId) }

    /// The gaps in the row at the reader's text size: between the source line
    /// and the title, and between the title block and the action row.
    @ScaledMetric(relativeTo: .body) private var titleSpacing: CGFloat = 5
    @ScaledMetric(relativeTo: .body) private var actionsSpacing: CGFloat = 12

    /// The margins around a story row, set here rather than by each list so
    /// the row's tap highlight can reach exactly to its edges. Lists take them
    /// as row insets; `StoryList`, a stack, pads its rows by them.
    static let rowInsets = EdgeInsets(top: 14, leading: 16, bottom: 12, trailing: 16)

    init(model: StoryModel, path: Binding<NavigationPath>) {
        storyData = model
        _path = path
    }

    var body: some View {
        Group {
            if storyData.isUnavailable {
                UnavailableStoryRow()
            } else if let error = storyData.loadError {
                FailedStoryRow(error: error) {
                    await storyData.fetchData(using: api, loadsThumbnail: showsThumbnail)
                }
            } else {
                storyRow
            }
        }
        // Keyed on whether thumbnails show, so turning them back on loads the
        // ones skipped while they were hidden.
        .listRowInsets(Self.rowInsets)
        .task(id: showsThumbnail) {
            await storyData.fetchData(using: api, loadsThumbnail: showsThumbnail)
        }
    }

    /// The source line and title beside the thumbnail, with the action row
    /// across the full width underneath: points and comments together on the
    /// leading side, share and favorite on the trailing.
    private var storyRow: some View {
        VStack(alignment: .leading, spacing: actionsSpacing) {
            HStack(alignment: .top, spacing: 14) {
                if showsRowThumbnail, thumbnailPosition == .left {
                    thumbnailButton
                }
                VStack(alignment: .leading, spacing: titleSpacing) {
                    sourceLine
                    Group {
                        switch storyData.storyType {
                        case .unknown:
                            titleText
                        case .link, .text:
                            Button(action: openStory) {
                                titleText
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    // Wraps to as many lines as it needs rather than
                    // truncating to fit the thumbnail's height.
                    .fixedSize(horizontal: false, vertical: true)
                    .multilineTextAlignment(.leading)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if showsRowThumbnail, thumbnailPosition == .right {
                    thumbnailButton
                }
            }
            actionRow
        }
        // A tap anywhere in the row that isn't one of its buttons — the space
        // around the text, beside the thumbnail, between the actions — opens
        // the comments, with the row highlighting while pressed. It sits behind
        // the content, so the buttons in front keep their own taps, and
        // reaches out over the row's insets to its edges. Hidden from
        // VoiceOver, which already has the Comments button.
        .background {
            Button {
                openThread(.textStory(id: storyId), from: $path)
            } label: {
                Color.clear
            }
            .buttonStyle(RowHighlightButtonStyle())
            .padding(EdgeInsets(
                top: -Self.rowInsets.top,
                leading: -Self.rowInsets.leading,
                bottom: -Self.rowInsets.bottom,
                trailing: -Self.rowInsets.trailing
            ))
            .accessibilityHidden(true)
        }
    }

    /// "author · 2h · example.com" above the title. The author opens their
    /// profile; the age and the site aren't tappable, so a tap on them is left
    /// to the row behind, which opens the comments. The site is left out for
    /// text posts, and when Display Story Domain is off.
    private var sourceLine: some View {
        HStack(spacing: 4) {
            Button {
                path.append(ItemNavigation.userProfile(user: storyData.by))
            } label: {
                Text(storyData.by)
                    .lineLimit(1)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("Posted by \(storyData.by)"))
            .accessibilityHint(Text("Shows their profile"))

            Group {
                separatorDot
                Text(storyData.timestamp.ageString())
                    .fixedSize()
                    .accessibilityLabel(Text("Posted \(storyData.timestamp, format: .relative(presentation: .named))"))
                if displayStoryDomain, let domain = storyData.displayDomain {
                    separatorDot
                    Text(domain)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }
            .allowsHitTesting(false)
        }
        .font(.subheadline)
        .foregroundStyle(.secondary)
    }

    private var separatorDot: some View {
        Text(verbatim: "·")
            .foregroundStyle(.tertiary)
            .accessibilityHidden(true)
    }

    /// Points and comments, the counts read to pick a story, kept together on
    /// the leading side; share and favorite apart on the trailing side.
    ///
    /// Counts are abbreviated ("1.9K") and each label is held to one line, so a
    /// narrow column — the feed beside a thread on an iPhone Duo — can't break
    /// a number across lines.
    private var actionRow: some View {
        HStack {
            HStack(spacing: 18) {
                // The arrow turns orange once upvoted; the action handles
                // login and the toggle.
                Button {
                    upvote(storyData)
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "arrow.up")
                            .fontWeight(isUpvoted ? .bold : .regular)
                            // Bounces as the vote lands — not on the tap
                            // itself, which may only ask for a login.
                            .symbolEffect(.bounce.up, value: isUpvoted)
                        Text(displayedScore, format: .compactCount)
                            .fontWeight(.medium)
                            .fixedSize()
                    }
                    .foregroundStyle(isUpvoted ? Color.orange : Color.gray)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isUpvoted ? Text("Remove Upvote") : Text("Upvote"))
                // A plain number: grammar agreement (`inflect:`) costs too
                // much to redo for every row on every redraw.
                .accessibilityValue(Text(displayedScore, format: .number))

                Button {
                    openThread(.textStory(id: storyId), from: $path)
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "bubble")
                        Text(storyData.commentCount, format: .compactCount)
                            .fontWeight(.medium)
                            .fixedSize()
                    }
                    .foregroundStyle(.gray)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Comments"))
                .accessibilityValue(Text(storyData.commentCount, format: .number))
                .accessibilityIdentifier("story.comments")
            }
            .absorbsNearMisses()

            Spacer(minLength: 16)

            HStack(spacing: 22) {
                // Share the post's Hacker News page via the share sheet.
                ShareLink(item: storyData.hackerNewsURL) {
                    Image(systemName: "paperplane")
                        .foregroundStyle(.gray)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Share"))

                // Saves the post to the reader's favorites. The bookmark
                // fills once saved; the action handles login and the toggle.
                Button {
                    favorite(storyData)
                } label: {
                    Image(systemName: isFavorited ? "bookmark.fill" : "bookmark")
                        .foregroundStyle(isFavorited ? Color.orange : Color.gray)
                        // Fills in place and bounces as the favorite lands.
                        .contentTransition(.symbolEffect(.replace))
                        .symbolEffect(.bounce, value: isFavorited)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isFavorited ? Text("Unfavorite") : Text("Favorite"))
            }
            .absorbsNearMisses()
        }
        .font(.subheadline)
    }

    /// The title, greyed once the story's been opened.
    private var titleText: Text {
        Text(storyData.title)
            .font(.headline)
            .foregroundStyle(isViewed ? Color.secondary : Color.primary)
    }

    /// The thumbnail, navigating to the story just like the title does.
    /// Nothing when thumbnails are hidden.
    @ViewBuilder
    private var thumbnailButton: some View {
        if let side = thumbnailSize.side {
            switch storyData.storyType {
            case .unknown:
                thumbnail(side: side)
            case .link, .text:
                Button(action: openStory) {
                    thumbnail(side: side)
                }
                .buttonStyle(.plain)
            }
        }
    }

    /// The image thumbnail (or its placeholder while loading / for text posts).
    private func thumbnail(side: CGFloat) -> some View {
        StoryThumbnailView(
            status: storyData.thumbnailStatus,
            size: side,
            height: (side * ThumbnailSize.heightRatio).rounded(),
            cornerRadius: side * 14 / 100
        )
    }

    /// Navigates to the story: the linked page opens in the in-app Safari
    /// browser, a text post pushes the comments view. Shared by the title and
    /// the thumbnail. Either counts as viewing the story, so it's recorded here;
    /// opening the comments separately is recorded by `StoryTextView`.
    private func openStory() {
        switch storyData.storyType {
        case .link:
            if let url = storyData.url {
                recentlyViewedStore.recordView(storyId)
                openInAppBrowser(url)
            }
        case .text:
            recentlyViewedStore.recordView(storyId)
            openThread(.textStory(id: storyId), from: $path)
        case .unknown:
            break
        }
    }
}

private extension View {
    /// A near-miss between two of the buttons in a group does nothing, rather
    /// than falling through to the row and opening the comments. Only as wide
    /// as the group, so the space around it still opens them.
    func absorbsNearMisses() -> some View {
        contentShape(.rect)
            .onTapGesture {}
    }
}

/// Draws a story row's pressed state the way a system list row highlights
/// when tapped.
private struct RowHighlightButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(.rect)
            .background(configuration.isPressed ? Color(.systemGray4) : .clear)
    }
}

/// The row for a story that's been deleted or killed. Hacker News keeps the
/// id, so it can linger in a collection or a favorites list, but there's
/// nothing left of it to show.
private struct UnavailableStoryRow: View {
    var body: some View {
        Label("This story is no longer available.", systemImage: "eye.slash")
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 8)
    }
}

/// The row for a story that couldn't be loaded, with a way to try again. The
/// row also retries by itself each time it scrolls back into view.
private struct FailedStoryRow: View {
    let error: any Error
    let retry: () async -> Void

    @State private var isRetrying = false

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Couldn't Load Story")
                    .font(.subheadline.weight(.medium))
                Text(error.readerMessage)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            Button {
                Task {
                    isRetrying = true
                    await retry()
                    isRetrying = false
                }
            } label: {
                Image(systemName: "arrow.clockwise")
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.circle)
            .themeTint()
            .disabled(isRetrying)
            .accessibilityLabel(Text("Try Again"))
        }
        .padding(.vertical, 8)
    }
}
