//
//  StoryCardParts.swift
//  Huck
//

import SwiftUI

/// "example.com · author · 2h", above a story's title in the feed and at the
/// top of its thread. The author opens their profile; the site and the age
/// aren't tappable, so in a feed row a tap on them is left to the row behind,
/// which opens the comments. The site is left out for text posts, and when
/// Display Story Domain is off.
struct StorySourceLine: View {
    let story: StoryModel
    let showAuthor: () -> Void

    @AppStorage(FeedSettings.displayStoryDomainKey) private var displayStoryDomain = true

    var body: some View {
        HStack(spacing: 4) {
            if displayStoryDomain, let domain = story.displayDomain {
                Group {
                    Text(domain)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    separatorDot
                }
                .allowsHitTesting(false)
            }

            Button(action: showAuthor) {
                Text(story.by)
                    .lineLimit(1)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("Posted by \(story.by)"))
            .accessibilityHint(Text("Shows their profile"))

            Group {
                separatorDot
                Text(story.timestamp.ageString())
                    .fixedSize()
                    .accessibilityLabel(Text("Posted \(story.timestamp, format: .relative(presentation: .named))"))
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
}

/// A story's actions, under it in the feed and at the top of its thread:
/// points and comments, the counts read to pick a story, kept together on
/// the leading side; share and save apart on the trailing side.
///
/// Counts are abbreviated ("1.9K") and each label is held to one line, so a
/// narrow column — the feed beside a thread on an iPhone Duo — can't break
/// a number across lines.
struct StoryActionRow: View {
    let story: StoryModel
    /// Opens the comments, from the feed. In the thread they're already
    /// showing, so the count is only a count.
    var openComments: (() -> Void)?

    /// Shared interaction state, for the arrow's color and the bookmark's
    /// fill, and the actions that handle login and the toggles.
    @Environment(InteractionStore.self) private var interactionStore
    @Environment(CollectionsStore.self) private var collectionsStore
    @Environment(\.upvote) private var upvote
    @Environment(\.addToCollection) private var save
    @Environment(\.favorite) private var favorite
    @AppStorage(FeedSettings.showsFavoriteButtonKey) private var showsFavoriteButton = false

    private var isUpvoted: Bool { interactionStore.interaction(for: story.id).isUpvoted }

    private var isFavorited: Bool { interactionStore.interaction(for: story.id).isFavorited }

    /// Whether the story is in Favorites or any collection.
    private var isSaved: Bool {
        interactionStore.interaction(for: story.id).isFavorited || collectionsStore.containsStory(story.id)
    }

    /// The fetched score plus any optimistic vote adjustment from the shared
    /// store, so every view of the story agrees.
    private var displayedScore: Int { story.score + interactionStore.scoreDelta(for: story.id) }

    var body: some View {
        HStack {
            HStack(spacing: 18) {
                // The arrow turns orange once upvoted; the action handles
                // login and the toggle.
                Button {
                    upvote(story)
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

                if let openComments {
                    Button(action: openComments) {
                        commentCount
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text("Comments"))
                    .accessibilityValue(Text(story.commentCount, format: .number))
                    .accessibilityIdentifier("story.comments")
                } else {
                    commentCount
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(Text("Comments"))
                        .accessibilityValue(Text(story.commentCount, format: .number))
                }
            }
            .absorbsNearMisses()

            Spacer(minLength: 16)

            HStack(spacing: 22) {
                // The share sheet: the article, with a copy button for each
                // of the post's links.
                Button {
                    StoryShareSheet.present(story)
                } label: {
                    Image(systemName: "paperplane")
                        .foregroundStyle(.gray)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Share"))

                if showsFavoriteButton {
                    favoriteButton
                } else {
                    saveButton
                }
            }
            .absorbsNearMisses()
        }
        .font(.subheadline)
    }

    /// Opens the save sheet: Favorites and the reader's collections. The
    /// bookmark fills once the post is in any.
    private var saveButton: some View {
        Button {
            save(story)
        } label: {
            Image(systemName: isSaved ? "bookmark.fill" : "bookmark")
                .foregroundStyle(isSaved ? Color.orange : Color.gray)
                // Fills in place and bounces as the save lands.
                .contentTransition(.symbolEffect(.replace))
                .symbolEffect(.bounce, value: isSaved)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Save"))
        .accessibilityValue(isSaved ? Text("Saved") : Text(verbatim: ""))
    }

    /// In the bookmark's place when chosen in Settings: a tap favorites the
    /// post. The save sheet is then a long press on the story's row.
    private var favoriteButton: some View {
        Button {
            favorite(story)
        } label: {
            Image(systemName: isFavorited ? "heart.fill" : "heart")
                .foregroundStyle(isFavorited ? Color.red : Color.gray)
                .contentTransition(.symbolEffect(.replace))
                .symbolEffect(.bounce, value: isFavorited)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isFavorited ? Text("Unfavorite") : Text("Favorite"))
    }

    private var commentCount: some View {
        HStack(spacing: 5) {
            Image(systemName: "bubble")
            Text(story.commentCount, format: .compactCount)
                .fontWeight(.medium)
                .fixedSize()
        }
        .foregroundStyle(.gray)
    }
}

extension View {
    /// A near-miss between two of the buttons in a group does nothing, rather
    /// than falling through to a feed row and opening the comments. Only as
    /// wide as the group, so the space around it still opens them.
    func absorbsNearMisses() -> some View {
        contentShape(.rect)
            .onTapGesture {}
    }
}
