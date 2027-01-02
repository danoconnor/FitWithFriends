//
//  WatchHomeScreenTests.swift
//  FitWithFriends Watch App UITests
//
//  Tests for the Watch app's root screen states: signed out, no connection,
//  no competitions, and competition cards.
//

import XCTest

final class WatchHomeScreenTests: WatchUITestBase {
    private var emptyState: XCUIElement { app.staticTexts["Who do you\nwant to beat?"] }

    func testSignedOutState() {
        launchApp(loggedIn: false)

        let signInText = app.staticTexts["Sign in on\nyour iPhone."]
        XCTAssertTrue(signInText.waitForExistence(timeout: 15))

        takeScreenshot(name: "Watch_SignedOut")
    }

    func testNoCompetitionsState() {
        launchApp(loggedIn: true)

        XCTAssertTrue(emptyState.waitForExistence(timeout: 30))

        takeScreenshot(name: "Watch_NoCompetitions")
    }

    func testWithoutConnection() throws {
        try createTestCompetition(name: "Offline Competition")

        launchApp(loggedIn: true, offlineAtLaunch: true)

        // The error shows instead of the empty state, since we don't know what the user is in
        let errorTitle = app.staticTexts["Can't connect"]
        XCTAssertTrue(errorTitle.waitForExistence(timeout: 30))
        XCTAssertFalse(emptyState.exists)
        takeScreenshot(name: "Watch_CantConnect")

        // Trying again while still offline comes back to the error
        let retryButton = app.buttons["retryLoadingCompetitionsButton"]
        if !retryButton.isHittable { app.swipeUp() }
        retryButton.tap()
        // The error can go away for a moment while it tries
        _ = errorTitle.waitForNonExistence(timeout: 3)
        XCTAssertTrue(errorTitle.waitForExistence(timeout: 30))
        XCTAssertFalse(emptyState.exists)

        // Trying again once the connection is back loads the competition
        restoreConnection()
        if !retryButton.isHittable { app.swipeUp() }
        retryButton.tap()
        XCTAssertTrue(competitionCard(named: "Offline Competition").waitForExistence(timeout: 30))
        XCTAssertFalse(errorTitle.exists)
        takeScreenshot(name: "Watch_Reconnected")
    }

    func testCompetitionCardDisplayed() throws {
        let competitionId = try createCompetitionWithHistory(name: "Spring Showdown", daysInPast: 3)
        try seedCompetitionWithUsers(competitionId: competitionId)
        try seedSelfActivityData(daysAgo: 3,
                                  caloriesBurned: 300, caloriesGoal: 400,
                                  exerciseTime: 25, exerciseTimeGoal: 30,
                                  standTime: 10, standTimeGoal: 12)

        launchApp(loggedIn: true)

        // On watchOS, NavigationLink collapses child views into a single Button
        // whose label contains all text content. Query buttons by label predicate.
        let card = competitionCard(named: "Spring Showdown")
        XCTAssertTrue(card.waitForExistence(timeout: 30))

        // It says how the race stands and who's next
        XCTAssertTrue(card.label.contains("of 5"), card.label)
        XCTAssertTrue(card.label.contains("behind") || card.label.contains("ahead of") || card.label.contains("Tied with"), card.label)

        takeScreenshot(name: "Watch_CompetitionCard")
    }

    func testMultipleCompetitions() throws {
        try createTestCompetition(name: "Competition A")
        try createTestCompetition(name: "Competition B")

        launchApp(loggedIn: true)

        // At least one competition card should be visible
        let cardA = competitionCard(named: "Competition A")
        let cardB = competitionCard(named: "Competition B")
        XCTAssertTrue(cardA.waitForExistence(timeout: 30) || cardB.waitForExistence(timeout: 5))

        takeScreenshot(name: "Watch_MultipleCompetitions")
    }
}
