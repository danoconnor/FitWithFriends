//
//  WatchCompetitionDetailTests.swift
//  FitWithFriends Watch App UITests
//
//  Tests for tapping into a competition card and viewing the standings, and then one person.
//

import XCTest

final class WatchCompetitionDetailTests: WatchUITestBase {
    /// A person's row in the standings, which is one button.
    private func row(_ name: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", name)).firstMatch
    }

    func testTapCardOpensDetail() throws {
        let competitionId = try createCompetitionWithHistory(name: "Detail Test", daysInPast: 3)
        try seedCompetitionWithUsers(competitionId: competitionId)
        try seedSelfActivityData(daysAgo: 3,
                                  caloriesBurned: 300, caloriesGoal: 400,
                                  exerciseTime: 25, exerciseTimeGoal: 30,
                                  standTime: 10, standTimeGoal: 12)

        launchApp(loggedIn: true)

        // On watchOS, NavigationLink collapses child views into a single Button
        let card = competitionCard(named: "Detail Test")
        XCTAssertTrue(card.waitForExistence(timeout: 30))

        // Tap the card to navigate to the detail view
        card.tap()

        XCTAssertTrue(row("Alice").waitForExistence(timeout: 10), "Alice isn't in the standings")

        takeScreenshot(name: "Watch_CompetitionDetail")
    }

    func testDetailShowsAllUsers() throws {
        let competitionId = try createCompetitionWithHistory(name: "Full Leaderboard", daysInPast: 3)
        try seedCompetitionWithUsers(competitionId: competitionId)
        try seedSelfActivityData(daysAgo: 3,
                                  caloriesBurned: 300, caloriesGoal: 400,
                                  exerciseTime: 25, exerciseTimeGoal: 30,
                                  standTime: 10, standTimeGoal: 12)

        launchApp(loggedIn: true)

        // Wait for card and tap into detail
        let card = competitionCard(named: "Full Leaderboard")
        XCTAssertTrue(card.waitForExistence(timeout: 30))
        card.tap()

        XCTAssertTrue(row("Alice").waitForExistence(timeout: 10), "Alice isn't in the standings")
        for name in ["Marcus", "You", "Sarah", "James"] {
            for _ in 0..<3 where !row(name).exists { app.swipeUp() }
            XCTAssertTrue(row(name).waitForExistence(timeout: 5), "\(name) isn't in the standings")
        }

        takeScreenshot(name: "Watch_FullLeaderboard")
    }

    func testTappingAPersonShowsTheirDays() throws {
        let competitionId = try createCompetitionWithHistory(name: "Person Test", daysInPast: 3)
        try seedCompetitionWithUsers(competitionId: competitionId)

        launchApp(loggedIn: true)
        let card = competitionCard(named: "Person Test")
        XCTAssertTrue(card.waitForExistence(timeout: 30))
        card.tap()
        XCTAssertTrue(row("Alice").waitForExistence(timeout: 10))
        row("Alice").tap()

        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'today'")).firstMatch.waitForExistence(timeout: 15))

        // The other days start below the edge of the smallest watch
        let yesterday = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Yesterday'")).firstMatch
        for _ in 0..<3 where !yesterday.waitForExistence(timeout: 2) { app.swipeUp() }
        XCTAssertTrue(yesterday.exists)
        takeScreenshot(name: "Watch_Person")
    }

    func testBackNavigationFromDetail() throws {
        let competitionId = try createCompetitionWithHistory(name: "Nav Test", daysInPast: 3)
        try seedCompetitionWithUsers(competitionId: competitionId)

        launchApp(loggedIn: true)

        let card = competitionCard(named: "Nav Test")
        XCTAssertTrue(card.waitForExistence(timeout: 30))

        // Tap into detail
        card.tap()

        // Wait for detail view content to appear
        XCTAssertTrue(row("Alice").waitForExistence(timeout: 10), "Detail view did not appear")

        // The list can count as being in front of the back button, so tap where it is
        let backButton = app.buttons["BackButton"]
        XCTAssertTrue(backButton.waitForExistence(timeout: 5), "Back button not found")
        backButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()

        // Should be back on the card view with competition card visible
        XCTAssertTrue(card.waitForExistence(timeout: 10))
    }
}
