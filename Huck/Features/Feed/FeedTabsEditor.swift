//
//  FeedTabsEditor.swift
//  Huck
//

import SwiftUI

/// The Edit Tabs page, opened from the pencil at the end of the feed's pills:
/// reorders the tabs, takes them off the bar and puts them back, and makes
/// and deletes collections.
///
/// Taking a tab off the bar only hides it, a collection's stories included;
/// it waits under More Tabs to be added back. Deleting a collection is its
/// own button, and asks first.
struct FeedTabsEditor: View {
    /// The tab on screen, which a new collection takes over.
    @Binding var selection: FeedTab
    /// Whether it's a page of the feed's pager rather than a sheet: no Done
    /// button, and its title a large one at the top of its list, as the
    /// feed's pages have.
    var isPage = false
    /// Whether a page shows its own large title.
    var showsTitle = true
    /// Room left at a page's top, for a title and pills floating over it.
    var topInset: CGFloat = 0
    /// Reports how far a page has scrolled from its top.
    var onScroll: ((CGFloat) -> Void)?

    @AppStorage(FeedTabLayout.storageKey) private var layout = FeedTabLayout()
    @Environment(CollectionsStore.self) private var collectionsStore
    @Environment(\.self) private var environment
    @Environment(\.dismiss) private var dismiss

    @State private var isNamingNewCollection = false
    @State private var newCollectionName = ""
    /// The collection awaiting confirmation of its deletion.
    @State private var collectionToDelete: StoryCollection?

    private var arrangement: (shown: [FeedPill], hidden: [FeedPill]) {
        FeedPill.arranged(by: layout, collections: collectionsStore.collections)
    }

    var body: some View {
        if isPage {
            editor
        } else {
            NavigationStack {
                editor
                    .navigationTitle("Edit Tabs")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button(role: .confirm) { dismiss() }
                        }
                    }
            }
        }
    }

    private var editor: some View {
        let arrangement = arrangement
        return List {
            if isPage, showsTitle {
                Section {
                    Text("Edit Tabs")
                        .pageTitleFont()
                        .accessibilityAddTraits(.isHeader)
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                        .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 0, trailing: 16))
                }
                .listSectionMargins(.horizontal, 0)
            }
            Group {
                Section {
                    ForEach(arrangement.shown, id: \.tab) { pill in
                        row(for: pill) {
                            editButton(adds: false) { hide(pill.tab) }
                                // The bar keeps at least one tab.
                                .disabled(arrangement.shown.count == 1)
                        }
                    }
                    .onMove(perform: move)
                } header: {
                    Text("Tabs")
                } footer: {
                    Text("Drag to reorder.")
                }

                if !arrangement.hidden.isEmpty {
                    Section("More Tabs") {
                        ForEach(arrangement.hidden, id: \.tab) { pill in
                            row(for: pill) {
                                editButton(adds: true) { show(pill.tab) }
                            }
                        }
                    }
                }

                Section {
                    Button {
                        isNamingNewCollection = true
                    } label: {
                        Label("New Collection", systemImage: "folder.badge.plus")
                    }
                    .disabled(!collectionsStore.canCreateCollection)
                }
            }
            .themedRowBackground()
        }
        // As a page, its title sits where the feed pages' titles do.
        .contentMargins(.top, isPage ? topInset : nil, for: .scrollContent)
        .onScrollGeometryChange(for: CGFloat.self) { geometry in
            geometry.contentOffset.y + geometry.contentInsets.top
        } action: { _, offset in
            onScroll?(offset)
        }
        // Always editing, so the tabs on the bar show their drag handles.
        .environment(\.editMode, .constant(.active))
        .themedScreenBackground()
        .confirmsCollectionDeletion(of: $collectionToDelete)
        .alert("New Collection", isPresented: $isNamingNewCollection) {
            TextField("Name", text: $newCollectionName)
            Button("Cancel", role: .cancel) { newCollectionName = "" }
            Button("Create") {
                if let collection = collectionsStore.createCollection(named: newCollectionName) {
                    selection = .collection(collection.id)
                }
                newCollectionName = ""
            }
        } message: {
            Text("Choose a name for your collection.")
        }
    }

    /// A tab's row: its add or remove button, its icon in its selected
    /// color, its name, and for a collection, a button to delete it.
    private func row(for pill: FeedPill, @ViewBuilder editButton: () -> some View) -> some View {
        HStack(spacing: 12) {
            editButton()
            SettingsIcon(systemImage: pill.systemImage, color: pill.resolvedSelectedFill(in: environment))
            Text(pill.title)
            Spacer()
            if let collection = collection(for: pill.tab) {
                Button {
                    collectionToDelete = collection
                } label: {
                    Image(systemName: "trash")
                        .foregroundStyle(.red)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Delete Collection")
            }
        }
    }

    /// The green plus or red minus at the start of a row, as in the Control
    /// Center editor.
    private func editButton(adds: Bool, action: @escaping () -> Void) -> some View {
        Button {
            withAnimation { action() }
        } label: {
            Image(systemName: adds ? "plus.circle.fill" : "minus.circle.fill")
                .font(.title3)
                .symbolRenderingMode(.palette)
                .foregroundStyle(.white, adds ? Color.green : Color.red)
        }
        .buttonStyle(.borderless)
        .accessibilityLabel(adds ? "Add Tab" : "Remove Tab")
    }

    private func collection(for tab: FeedTab) -> StoryCollection? {
        guard case let .collection(id) = tab else { return nil }
        return collectionsStore.collections.first { $0.id == id }
    }

    private func move(from source: IndexSet, to destination: Int) {
        var shown = arrangement.shown.map(\.tab)
        shown.move(fromOffsets: source, toOffset: destination)
        layout.set(shown: shown, hidden: arrangement.hidden.map(\.tab))
    }

    private func hide(_ tab: FeedTab) {
        let arrangement = arrangement
        layout.set(
            shown: arrangement.shown.map(\.tab).filter { $0 != tab },
            hidden: [tab] + arrangement.hidden.map(\.tab)
        )
    }

    private func show(_ tab: FeedTab) {
        let arrangement = arrangement
        layout.set(
            shown: arrangement.shown.map(\.tab) + [tab],
            hidden: arrangement.hidden.map(\.tab).filter { $0 != tab }
        )
    }
}
