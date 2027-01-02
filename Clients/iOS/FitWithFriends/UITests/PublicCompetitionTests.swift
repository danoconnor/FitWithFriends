//
//  PublicCompetitionTests.swift
//  FitWithFriends UITests
//
//  Created by Dan O'Connor on 3/29/26.
//

import XCTest

final class PublicCompetitionTests: FWFUITestBase {
    private func card(_ name: String) -> XCUIElement { element("publicCompetitionCard", containing: name) }
    private var detailScreen: XCUIElement { element("publicCompetitionDetailScreen") }

    func testPublicCompetitionDisplayed() throws {
        try createPublicCompetition(name: "Weekly Challenge")

        launchApp(loggedIn: true)

        XCTAssertTrue(card("Weekly Challenge").waitForExistence(timeout: 15))
        XCTAssertTrue(app.staticTexts["Open to anyone"].exists)
        takeScreenshot(name: "06_PublicCompetitions")
    }

    /// Without Pro, people can look at a public competition. Joining it is what needs Pro.
    func testFreeUserCanLookButNeedsProToJoin() throws {
        let competitionId = try createPublicCompetition(name: "Locked Preview Challenge")
        try seedCompetitionWithUsers(competitionId: competitionId)

        launchApp(loggedIn: true)
        XCTAssertTrue(card("Locked Preview Challenge").waitForExistence(timeout: 15))
        XCTAssertFalse(element("publicCompetitionRowJoinButton").exists)
        tap(card("Locked Preview Challenge"))

        XCTAssertTrue(detailScreen.waitForExistence(timeout: 10))
        XCTAssertTrue(element("standingsRow", containing: "Alice Chen").waitForExistence(timeout: 10)
                      || app.staticTexts["Alice Chen"].exists)
        XCTAssertFalse(element("publicCompetitionJoinButton").exists)
        takeScreenshot(name: "11_PublicCompetitionDetailUpgrade")

        // The Pro page opens, and closes again
        tap(element("publicCompetitionUpgradeButton"))
        XCTAssertTrue(element("proUpgradeScreen").waitForExistence(timeout: 5))
        XCTAssertTrue(element("startProButton").waitForExistence(timeout: 5))
        takeScreenshot(name: "08_ProUpgradeSheet")
        tap(app.buttons["closeButton"].firstMatch)
        XCTAssertTrue(element("proUpgradeScreen").waitForNonExistence(timeout: 5))
        XCTAssertTrue(detailScreen.exists)
    }

    /// A Pro user finds a public competition, looks at its standings and scoring (which come from
    /// the endpoint for people who aren't in it), joins, and sees it on the home screen.
    func testPublicCompetitionDetailPreviewAndJoinEndToEnd() throws {
        let competitionId = try createPublicCompetition(name: "Preview & Join Challenge")
        try seedCompetitionWithUsers(competitionId: competitionId)

        // The server must see the user as Pro for the join to succeed, and so must the app
        try makeUserPro()
        launchApp(loggedIn: true, isPro: true)
        tap(card("Preview & Join Challenge"))

        XCTAssertTrue(detailScreen.waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Alice Chen"].waitForExistence(timeout: 10)
                      || element("standingsRow", containing: "Alice Chen").exists)
        takeScreenshot(name: "10_PublicCompetitionDetail")

        tap(element("scoringRulesButton"))
        XCTAssertTrue(element("scoringRulesSheet").waitForExistence(timeout: 5))
        tap(app.buttons["closeButton"].firstMatch)
        XCTAssertTrue(element("scoringRulesSheet").waitForNonExistence(timeout: 5))

        tap(element("publicCompetitionJoinButton"))

        XCTAssertTrue(element("heroCompetitionCard", containing: "Preview & Join Challenge").waitForExistence(timeout: 15)
                      || element("competitionDetailScreen").exists)
        XCTAssertFalse(element("publicCompetitionJoinButton").exists)
    }
}
