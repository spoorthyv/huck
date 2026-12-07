//
//  AddToCollectionView.swift
//  Huck
//
//  Created by James Asbury on 8/29/26.
//

import SwiftUI

/// The save sheet, presented from a story's bookmark or its "More" menu.
/// Favorites comes first, as a collection of its own, then the reader's
/// collections, each with a checkmark if it holds the story. Tapping one
/// saves the story there or takes it out. "New Collection" at the bottom
/// makes a collection with the story in it.
///
/// Favorites live with the Hacker News account, so signed out its row asks
/// to sign in instead, through `signIn`: the sheet must close before the
/// login screen can open.
struct AddToCollectionView: View {
    let story: StoryModel
    let signIn: () -> Void

    @Environment(CollectionsStore.self) private var collectionsStore
    @Environment(InteractionStore.self) private var interactionStore
    @Environment(UserSession.self) private var session
    @Environment(\.favorite) private var favorite
    @Environment(\.dismiss) private var dismiss
    @Environment(\.self) private var environment

    @State private var isNamingNewCollection = false
    @State private var newCollectionName = ""

    private var isFavorited: Bool { interactionStore.interaction(for: story.id).isFavorited }

    var body: some View {
        NavigationStack {
            List {
                // Every section takes the theme's row color.
                Group {
                    Section {
                        favoritesRow
                        ForEach(Array(collectionsStore.collections.enumerated()), id: \.element.id) { index, collection in
                            row(
                                pill: FeedPill(collection: collection, index: index),
                                isSaved: collectionsStore.collection(collection.id, contains: story.id)
                            ) {
                                toggle(collection)
                            }
                        }
                    }

                    Section {
                        Button {
                            isNamingNewCollection = true
                        } label: {
                            Label("New Collection", systemImage: "plus")
                        }
                        .disabled(!collectionsStore.canCreateCollection)
                    }
                }
                .themedRowBackground()
            }
            .themedScreenBackground(grouped: true)
            .navigationTitle("Save To")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(role: .confirm) { dismiss() }
                }
            }
            .alert("New Collection", isPresented: $isNamingNewCollection) {
                TextField("Name", text: $newCollectionName)
                Button("Cancel", role: .cancel) { newCollectionName = "" }
                Button("Create") {
                    if let created = collectionsStore.createCollection(named: newCollectionName) {
                        collectionsStore.addStory(story.id, to: created.id)
                    }
                    newCollectionName = ""
                }
            } message: {
                Text("Choose a name for your collection.")
            }
        }
        .presentationDetents([.medium, .large])
    }

    /// Favorites, which needs an account: signed out, the row signs in.
    @ViewBuilder
    private var favoritesRow: some View {
        if session.isSignedIn {
            row(pill: .favorites, isSaved: isFavorited) {
                favorite(story)
            }
        } else {
            row(pill: .favorites, isSaved: false, subtitle: "Sign in to save favorites", action: signIn)
        }
    }

    /// A place to save the story: its icon in its tab's color, so it matches
    /// its pill on the feed, its name, and a checkmark once the story's there.
    private func row(
        pill: FeedPill,
        isSaved: Bool,
        subtitle: LocalizedStringKey? = nil,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                SettingsIcon(systemImage: pill.systemImage, color: pill.resolvedSelectedFill(in: environment))
                VStack(alignment: .leading, spacing: 2) {
                    Text(pill.title)
                    if let subtitle {
                        Text(subtitle)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
                if isSaved {
                    Image(systemName: "checkmark")
                        .foregroundStyle(.themeAccent)
                        .fontWeight(.semibold)
                }
            }
            .contentShape(Rectangle())
        }
        .foregroundStyle(.primary)
        .accessibilityAddTraits(isSaved ? .isSelected : [])
    }

    /// Adds the story to the collection, or removes it if it's already there.
    private func toggle(_ collection: StoryCollection) {
        if collectionsStore.collection(collection.id, contains: story.id) {
            collectionsStore.removeStory(story.id, from: collection.id)
        } else {
            collectionsStore.addStory(story.id, to: collection.id)
        }
    }
}
