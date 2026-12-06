//
//  FeedView.swift
//  Huck
//
//  Created by James Asbury on 12/23/25.
//

import SwiftUI

struct FeedView: View {
    @State private var path = NavigationPath()

    /// The feed or collection on screen, picked from the pills under the title.
    /// Kept in scene storage so the app reopens on the one it was left on.
    @SceneStorage("feed.kind") private var feedTab = FeedTab.topStories

    var body: some View {
        // Side by side when there's room: the feed on the left, the comments of
        // the story opened from it on the right. Restored under a new ID, as
        // paths saved by the old home page could start with a pushed feed.
        ThreadSplitNavigation(restorationID: "feedRoot", path: $path, opensRoutedLinks: true) {
            StoryFeedView(selection: $feedTab, path: $path)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        NewPostButton(path: $path)
                    }
                }
                .navigationDestination(for: ItemNavigation.self) { navigation in
                    StoryDetailsView(from: navigation, path: $path)
                }
        }
        .storyActionsEnabled()
    }
}

/// Opens the new-post page, signing in first if need be. Its own view so it
/// can read `composeNewPost`, which `storyActionsEnabled()` supplies only to
/// the views inside the navigation stack.
private struct NewPostButton: View {
    @Binding var path: NavigationPath
    @Environment(\.composeNewPost) private var composeNewPost
    @Environment(\.openThread) private var openThread

    var body: some View {
        Button {
            composeNewPost { openThread(.textStory(id: $0), from: $path) }
        } label: {
            Label("New Post", systemImage: "square.and.pencil")
        }
    }
}
