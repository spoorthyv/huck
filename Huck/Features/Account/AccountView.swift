//
//  AccountView.swift
//  Huck
//
//  Created by James Asbury on 12/23/25.
//

import Foundation
import SwiftUI

struct AccountView: View {
    @Environment(UserSession.self) private var session
    @State private var path = NavigationPath()

    /// Whether the login sheet is presented. Owned here rather than in
    /// `UserView` because both the signed-out profile's "Sign In" card and the
    /// account menu open the same sheet.
    @State private var showingLogin = false

    var body: some View {
        // Reading `session.username` here is what ties this tab to the auth
        // state: it's observable, so signing in or out re-evaluates the view.
        // The profile is shown either way — signed out it drops to the tabs and
        // actions that work without an account, and offers its own login sheet.
        // Side by side when there's room: the profile on the left, the thread of
        // a post or comment opened from it on the right.
        // Not restored: opened as a sheet, it starts at the profile each time.
        ThreadSplitNavigation(restorationID: nil, path: $path) {
            UserView(
                username: session.username,
                path: $path,
                onSignIn: { showingLogin = true }
            )
            .navigationDestination(for: ItemNavigation.self) { navigation in
                StoryDetailsView(from: navigation, path: $path)
            }
            // New Post at the top right, beside the overflow button.
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    NewPostButton(path: $path)
                }
            }
            // Present signed in or out, so the overflow button never
            // shifts position underneath a tap.
            .toolbarOverflowMenu {
                accountMenu
            }
            .closesSheet()
        }
        .sheet(isPresented: $showingLogin) {
            LoginView()
        }
        // Signing in is the login sheet's whole purpose, so it's done the moment
        // an account appears; the page behind it fills in on its own.
        .onChange(of: session.isSignedIn) { _, signedIn in
            if signedIn { showingLogin = false }
        }
        .storyActionsEnabled()
    }

    /// The account tab's overflow menu: the options for your profile, then the
    /// session action that applies right now.
    @ViewBuilder
    private var accountMenu: some View {
        if let username = session.username {
            ProfileOptions(username: username)
                // Icons match their text, not the app's orange tint.
                .tint(.primary)
            Divider()
        }
        sessionAction
    }

    /// Log Out when signed in, Sign In when signed out. A menu icon takes the
    /// tint even on a destructive row (the role only colors the text), so Log
    /// Out is tinted red to keep its icon matching.
    @ViewBuilder
    private var sessionAction: some View {
        if session.isSignedIn {
            Button(role: .destructive) {
                // Clearing the session cascades: `ContentView` observes the
                // account and re-points every per-user store, and the
                // profile below falls back to its signed-out state.
                session.signOut()
            } label: {
                Label("Log Out", systemImage: "rectangle.portrait.and.arrow.right")
            }
            .tint(.red)
        } else {
            Button {
                showingLogin = true
            } label: {
                Label("Sign In", systemImage: "person.crop.circle")
            }
            .tint(.primary)
        }
    }
}

#Preview {
    // AccountView(authenticatedUser: "jasbury")
}

/// Starts a new post, which opens on the account's page once it's
/// submitted. Its own view so it reads `composeNewPost` from inside the
/// navigation stack, where `storyActionsEnabled()` supplies it.
private struct NewPostButton: View {
    @Binding var path: NavigationPath
    @Environment(\.composeNewPost) private var composeNewPost
    @Environment(\.openThread) private var openThread

    var body: some View {
        Button("New Post", systemImage: "square.and.pencil") {
            composeNewPost { openThread(.textStory(id: $0), from: $path) }
        }
        .accessibilityIdentifier("New Post")
    }
}
