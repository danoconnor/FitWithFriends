//
//  HomeScreenTests.swift
//  FitWithFriends UITests
//
//  Created by Dan O'Connor on 3/27/26.
//

import XCTest

final class HomeScreenTests: FWFUITestBase {
    private var emptyState: XCUIElement { element("startCompetitionButton") }

    /// They end in 2, 5 and 9 days.
    private func createThreeRunningCompetitions() throws {
        // More than one competition at a time needs Pro
        try makeUserPro()
        for (name, daysLeft) in [("Ends Last", 9), ("Ends First", 2), ("Ends Second", 5)] {
            let competitionId = try createTestCompetition(name: name)
            try setCompetitionDates(competitionId: competitionId,
                                    start: Date(timeIntervalSinceNow: -2 * 24 * 60 * 60),
                                    end: Date(timeIntervalSinceNow: Double(daysLeft) * 24 * 60 * 60))
            try seedCompetitionWithUsers(competitionId: competitionId)
        }
    }

    func testHomeScreenWithCompetition() throws {
        let competitionId = try createTestCompetition(name: "Screenshot Competition")
        try seedCompetitionWithUsers(competitionId: competitionId)

        launchApp(loggedIn: true)

        // The running competition is the big card, and its label says how the race stands
        let card = element("heroCompetitionCard", containing: "Screenshot Competition")
        XCTAssertTrue(card.waitForExistence(timeout: 15))
        XCTAssertTrue(card.label.contains("of 5"), card.label)
        XCTAssertFalse(emptyState.exists)

        takeScreenshot(name: "02_HomeScreen")
    }

    /// Every running competition has the big card, one above the other, soonest to end first.
    func testEveryRunningCompetitionIsABigCard() throws {
        try createThreeRunningCompetitions()
        launchApp(loggedIn: true, isPro: true)

        let cards = ["Ends First", "Ends Second", "Ends Last"].map { element("heroCompetitionCard", containing: $0) }
        for card in cards {
            XCTAssertTrue(card.waitForExistence(timeout: 15))
            XCTAssertTrue(card.label.contains("of 5"), card.label)
        }
        XCTAssertLessThanOrEqual(cards[0].frame.maxY, cards[1].frame.minY)
        XCTAssertLessThanOrEqual(cards[1].frame.maxY, cards[2].frame.minY)
        XCTAssertEqual(cards[0].frame.width, cards[2].frame.width, accuracy: 1)
        takeScreenshot(name: "HomeScreen_SeveralRunning")

        // The one at the bottom opens its own page
        openCompetition(named: "Ends Last")
        XCTAssertTrue(app.staticTexts["Ends Last"].waitForExistence(timeout: 5))
    }

    /// The ring icon at the top scrolls to today's rings, which three big cards push off the screen.
    func testRingIconGoesToTodaysRings() throws {
        try createThreeRunningCompetitions()
        launchApp(loggedIn: true, isPro: true)
        XCTAssertTrue(element("heroCompetitionCard", containing: "Ends Last").waitForExistence(timeout: 15))

        let icon = element("todayRingsButton")
        XCTAssertTrue(icon.waitForExistence(timeout: 5))
        XCTAssertEqual(icon.value as? String, "Move 420 of 500 cal, Exercise 35 of 30 min, Stand 9 of 12 hr")
        let card = element("todayRingsCard")
        XCTAssertGreaterThan(card.frame.maxY, app.frame.maxY)

        icon.tap()

        let isOnScreen = NSPredicate { [app] _, _ in card.frame.minY > 0 && card.frame.maxY < app!.frame.maxY }
        wait(for: [expectation(for: isOnScreen, evaluatedWith: nil)], timeout: 5)
        takeScreenshot(name: "HomeScreen_RingIconTapped")
    }

    func testNoRingIconWithoutActivity() throws {
        launchApp(loggedIn: true, extraEnvironment: ["FWF_UI_TEST_NO_HEALTH_DATA": "1"])

        XCTAssertTrue(element("activityHelpButton").waitForExistence(timeout: 15))
        XCTAssertFalse(element("todayRingsButton").exists)
    }

    func testUpcomingCompetitionIsTheCardWhenNothingIsRunning() throws {
        let competitionId = try createTestCompetition(name: "Next Week")
        try setCompetitionDates(competitionId: competitionId,
                                start: Date(timeIntervalSinceNow: 3 * 24 * 60 * 60),
                                end: Date(timeIntervalSinceNow: 9 * 24 * 60 * 60))

        launchApp(loggedIn: true)

        let card = element("heroCompetitionCard", containing: "Next Week")
        XCTAssertTrue(card.waitForExistence(timeout: 15))
        XCTAssertTrue(card.label.contains("Starts"), card.label)
    }

    func testHomeScreenEmptyState() {
        launchApp(loggedIn: true)

        // Wait longer, since the empty state needs the server's answer first
        XCTAssertTrue(emptyState.waitForExistence(timeout: 15))

        takeScreenshot(name: "03_HomeScreen_Empty")
    }

    /// The bug: a card with the same competition on it kept the old scores.
    func testPullingToRefreshShowsNewScores() throws {
        let competitionId = try createTestCompetition(name: "Refresh Competition")

        launchApp(loggedIn: true)
        XCTAssertTrue(element("heroCompetitionCard", containing: "Refresh Competition").waitForExistence(timeout: 15))
        XCTAssertFalse(element("heroCompetitionCard", containing: "of 5").exists)

        // Four friends join while the app is open
        try seedCompetitionWithUsers(competitionId: competitionId)
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25))
            .press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.9)),
                   withVelocity: .slow, thenHoldForDuration: 0.3)

        XCTAssertTrue(element("heroCompetitionCard", containing: "of 5").waitForExistence(timeout: 15))
    }

    func testHomeScreenWithoutConnection() throws {
        try createTestCompetition(name: "Offline Competition")

        launchApp(loggedIn: true, offlineAtLaunch: true)

        // The error shows instead of the empty state, since we don't know what the user is in
        let retryButton = element("retryLoadingCompetitionsButton")
        XCTAssertTrue(retryButton.waitForExistence(timeout: 15))
        XCTAssertFalse(emptyState.exists)
        takeScreenshot(name: "HomeScreen_CantConnect")

        // Trying again while still offline comes back to the error
        retryButton.tap()
        // The error can go away for a moment while it tries
        _ = retryButton.waitForNonExistence(timeout: 3)
        XCTAssertTrue(retryButton.waitForExistence(timeout: 15))
        XCTAssertFalse(emptyState.exists)

        // Trying again once the connection is back loads the competition
        restoreConnection()
        retryButton.tap()
        XCTAssertTrue(element("heroCompetitionCard", containing: "Offline Competition").waitForExistence(timeout: 15))
        XCTAssertFalse(retryButton.exists)
        takeScreenshot(name: "HomeScreen_Reconnected")
    }
}
