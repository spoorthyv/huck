//
//  HuckApp.swift
//  HuckUITests
//

import XCTest

/// Launching the app the way UI tests need it, and the gestures and
/// navigation they share.
extension XCUIApplication {
    /// The app over its bundled fixtures, so nothing touches the network.
    @MainActor
    static func launchedWithFixtures() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-HuckFixtures"]
        app.launch()
        return app
    }

    /// One of the feed's buttons: Search, Account, or More for its •••
    /// menu. With the tabs along the bottom they're in the top bar; with
    /// the tabs on top, in a bar along the bottom, so they're found by
    /// their identifier wherever they are.
    @MainActor
    func toolbarButton(_ label: String) -> XCUIElement {
        buttons.matching(identifier: label).firstMatch
    }

    /// Opens the feed's ••• menu, there with the tabs along the bottom, and
    /// taps `item`: New Post or Settings.
    @MainActor
    func tapMenuItem(_ item: String) {
        toolbarButton("More").tap()
        let button = buttons[item].firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 5))
        button.tap()
    }

    /// Closes the page open over the feed: a sheet, with the feed's tabs
    /// along the bottom, or, with them on top, a page in the tab bar,
    /// left for the News Feed.
    @MainActor
    func closeSheet() {
        let close = buttons["Close"].firstMatch
        if close.exists {
            close.tap()
        } else {
            buttons.matching(identifier: "News Feed").firstMatch.tap()
        }
    }

    /// Searches Users for `username` and opens their profile, from the feed.
    @MainActor
    func openProfile(of username: String) {
        toolbarButton("Search").tap()
        let field = searchFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()
        field.typeText(username + "\n")
        let users = pillTab("Users")
        XCTAssertTrue(users.waitForExistence(timeout: 10))
        revealPill(users)
        users.tap()
        let result = staticTexts[username].firstMatch
        XCTAssertTrue(result.waitForExistence(timeout: 15))
        result.tap()
    }

    /// The pill in a `PillTabBar` titled `title` — not, say, a story row's
    /// Comments button.
    @MainActor
    func pillTab(_ title: String) -> XCUIElement {
        buttons.matching(NSPredicate(format: "identifier == 'pillTab' AND label == %@", title)).firstMatch
    }

    /// Drags a pill strip left until `pill`, past the screen's edge, is
    /// wholly on screen. Asked whether it's hittable while off screen, a
    /// pill fails the test rather than answering, so it goes by the frame.
    @MainActor
    func revealPill(_ pill: XCUIElement) {
        let window = windows.firstMatch
        for _ in 0..<4 where !window.frame.contains(pill.frame) {
            let y = pill.frame.midY
            let start = window.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: window.frame.width * 0.8, dy: y))
            let end = start.withOffset(CGVector(dx: -window.frame.width * 0.5, dy: 0))
            start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.3)
        }
        XCTAssertTrue(window.frame.contains(pill.frame), "\(pill.label) never scrolled into view")
    }

    /// Drags the content up by `distance`, holding before lifting so it stops
    /// where the drag ends rather than flinging on.
    @MainActor
    func scrollUp(by distance: CGFloat) {
        let start = windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.85))
        let end = start.withOffset(CGVector(dx: 0, dy: -distance))
        start.press(forDuration: 0.1, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.5)
    }

    /// Flicks the content up, for getting a long way down a list.
    @MainActor
    func flickUp() {
        let start = windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.85))
        let end = start.withOffset(CGVector(dx: 0, dy: -600))
        start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .fast, thenHoldForDuration: 0)
    }

    /// Goes back one level in the current navigation stack.
    @MainActor
    func goBack() {
        navigationBars.buttons.element(boundBy: 0).tap()
    }

    /// Lets in-flight work settle — a recording session's fetches, say — for
    /// up to `seconds`.
    func pause(_ seconds: TimeInterval) {
        _ = XCTWaiter.wait(for: [XCTestExpectation(description: "pause")], timeout: seconds)
    }
}
