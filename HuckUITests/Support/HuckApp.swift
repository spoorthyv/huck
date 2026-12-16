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

    /// A button in the feed's top bar: Search, Account, or More for its •••
    /// menu.
    @MainActor
    func toolbarButton(_ label: String) -> XCUIElement {
        navigationBars.buttons[label].firstMatch
    }

    /// Opens the feed's ••• menu and taps `item`: New Post or Settings.
    @MainActor
    func tapMenuItem(_ item: String) {
        toolbarButton("More").tap()
        let button = buttons[item].firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 5))
        button.tap()
    }

    /// Closes the page open as a sheet over the feed.
    @MainActor
    func closeSheet() {
        buttons["Close"].firstMatch.tap()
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

    /// Drags a pill strip left until `pill`, past the screen's edge, can be
    /// tapped.
    @MainActor
    func revealPill(_ pill: XCUIElement) {
        let window = windows.firstMatch
        for _ in 0..<4 where !pill.isHittable {
            let y = pill.frame.midY
            let start = window.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: window.frame.width * 0.8, dy: y))
            let end = start.withOffset(CGVector(dx: -window.frame.width * 0.5, dy: 0))
            start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.3)
        }
        XCTAssertTrue(pill.isHittable, "\(pill.label) never scrolled into view")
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
