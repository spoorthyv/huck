//
//  StoryOptionsMenu.swift
//  Huck
//
//  Created by James Asbury on 8/7/26.
//

import SwiftUI
import UIKit

/// A story's options, as menu rows. Shared by the story text view's toolbar
/// ellipsis and the long-press menu on feed rows, so both offer the same set.
struct StoryOptions: View {
    let story: StoryModel

    @Environment(\.addToCollection) private var save

    var body: some View {
        // Copy actions. A link post has two distinct URLs — the article and the
        // Hacker News discussion — so it offers both; a text post's only link is
        // the Hacker News page, so it shows a single "Copy Link".
        Section {
            if let contentURL = story.contentURL {
                Button {
                    UIPasteboard.general.url = contentURL
                } label: {
                    Label("Copy Page Link", systemImage: "link")
                }
                Button {
                    UIPasteboard.general.url = story.hackerNewsURL
                } label: {
                    Label("Copy HN Link", systemImage: "text.bubble")
                }
            } else {
                Button {
                    UIPasteboard.general.url = story.hackerNewsURL
                } label: {
                    Label("Copy Link", systemImage: "link")
                }
            }
            // The share sheet, like the paperplane on the story's row.
            Button {
                StoryShareSheet.present(story)
            } label: {
                Label("Share", systemImage: "square.and.arrow.up")
            }
        }
        // Favorites and the reader's collections, in the save sheet.
        Section {
            Button {
                save(story)
            } label: {
                Label("Save…", systemImage: "bookmark")
            }
        }
        // Reporting the story, or never seeing its author again.
        Section {
            FlagMenuButton(target: .story(story.id), author: story.by)
            BlockUserMenuButton(username: story.by)
        }
        Section {
            ShowMetadataMenuButton(metadata: ItemMetadata(story: story))
        }
    }
}
