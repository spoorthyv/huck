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
    /// Lines or cards, from the Story Style setting; set only by the feed.
    @Environment(\.storyStyle) private var storyStyle
    /// What the title opens, from the Title Opens setting; the thumbnail
    /// opens the other.
    @Environment(\.titleTapAction) private var titleTapAction
    private var showsThumbnail: Bool { thumbnailSize.side != nil }

    /// Whether this row draws a thumbnail: not when thumbnails are hidden, nor
    /// for a text post — an Ask HN, say — which links nowhere and so has no
    /// image, letting its title take the row's full width instead.
    private var showsRowThumbnail: Bool { showsThumbnail && storyData.storyType != .text }

    /// Per-user recently-viewed record: read to grey a seen title, written when
    /// the story is opened.
    @Environment(RecentlyViewedStore.self) private var recentlyViewedStore

    private var storyId: Int { storyData.id }

    /// Whether the current user has already opened this story — its title is greyed.
    private var isViewed: Bool { recentlyViewedStore.hasViewed(storyId) }

    /// The gaps in the row at the reader's text size: between the source line
    /// and the title, and between the title block and the action row.
    @ScaledMetric(relativeTo: .body) private var titleSpacing: CGFloat = 5
    @ScaledMetric(relativeTo: .body) private var actionsSpacing: CGFloat = 12

    /// The margins around a story row, set here rather than by each list so
    /// every list spaces its rows alike. Lists take them
    /// as row insets; `StoryList`, a stack, pads its rows by them.
    static let rowInsets = EdgeInsets(top: 14, leading: 16, bottom: 12, trailing: 16)

    /// In the card style, the margins from a card's edge to the story inside,
    /// and the card's corner radius.
    static let cardContentInsets = EdgeInsets(top: 16, leading: 16, bottom: 14, trailing: 16)
    static let cardCornerRadius: CGFloat = 23
    /// The row insets around a card: 12 points in from the screen's sides,
    /// with half the 8-point gap between cards above and below.
    static let cardRowInsets = EdgeInsets(top: 4, leading: 12, bottom: 4, trailing: 12)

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
        .storyCard(isCard: storyStyle == .cards)
        // Keyed on whether thumbnails show, so turning them back on loads the
        // ones skipped while they were hidden.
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
                    StorySourceLine(story: storyData) {
                        path.append(ItemNavigation.userProfile(user: storyData.by))
                    }
                    Group {
                        switch storyData.storyType {
                        case .unknown:
                            titleText
                        case .link, .text:
                            Button { open(titleTapAction) } label: {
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
            StoryActionRow(story: storyData) {
                openThread(.textStory(id: storyId), from: $path)
            }
        }
        // The space around the title, thumbnail and actions takes no tap;
        // the row's long press and swipes are the feed's.
    }

    /// The title, greyed once the story's been opened.
    private var titleText: Text {
        Text(storyData.title)
            .font(.headline)
            .foregroundStyle(isViewed ? Color.secondary : Color.primary)
    }

    /// The thumbnail, opening whichever of the link and the post the title
    /// doesn't. Nothing when thumbnails are hidden.
    @ViewBuilder
    private var thumbnailButton: some View {
        if let side = thumbnailSize.side {
            switch storyData.storyType {
            case .unknown:
                thumbnail(side: side)
            case .link, .text:
                Button { open(titleTapAction.other) } label: {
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

    /// Opens the linked page in the in-app browser, which counts as viewing
    /// the story, or the post's comments, recorded as viewed by
    /// `StoryTextView`. A text post links nowhere, so both open its comments.
    private func open(_ action: TitleTapAction) {
        switch (action, storyData.storyType) {
        case (_, .unknown):
            break
        case (.link, .link):
            if let url = storyData.url {
                recentlyViewedStore.recordView(storyId)
                openInAppBrowser(url)
            }
        case (.post, _), (_, .text):
            openThread(.textStory(id: storyId), from: $path)
        }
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

private extension View {
    /// Lays a story row out as a list row divided by lines, or, in the card
    /// style, as a rounded card in the grouped row color, the Save To sheet's,
    /// inset from the screen's sides. The card is the row's content rather
    /// than its background, so it slides with a swipe, and it clips the row's
    /// tap highlight to its corners.
    @ViewBuilder
    func storyCard(isCard: Bool) -> some View {
        if isCard {
            let shape = RoundedRectangle(cornerRadius: StoryCellView.cardCornerRadius, style: .continuous)
            padding(StoryCellView.cardContentInsets)
                .background(shape.fill(.themeGroupedRowBackground))
                .clipShape(shape)
                .contentShape(.contextMenuPreview, shape)
                .listRowInsets(StoryCellView.cardRowInsets)
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
        } else {
            listRowInsets(StoryCellView.rowInsets)
        }
    }
}
