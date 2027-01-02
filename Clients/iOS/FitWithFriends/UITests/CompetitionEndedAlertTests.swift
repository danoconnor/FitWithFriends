//
//  CompetitionEndedAlertTests.swift
//  FitWithFriends UITests
//
//  The results that show by themselves when a competition has ended. Several ended competitions
//  share one sheet: a list whose rows open each podium.
//

import XCTest

final class CompetitionEndedAlertTests: FWFUITestBase {
    private var homeScreen: XCUIElement { element("homeScreen") }
    private var endScreen: XCUIElement { element("competitionEndScreen") }
    private var endDismissButton: XCUIElement { element("competitionEndDismiss") }

    func testAlertShownForArchivedCompetition() throws {
        let competitionId = try createTestCompetition(name: "Finished Competition")
        try setCompetitionArchived(competitionId: competitionId, userPoints: 500)

        launchApp(loggedIn: true)

        XCTAssertTrue(homeScreen.waitForExistence(timeout: 30))
        XCTAssertTrue(endScreen.waitForExistence(timeout: 30))
    }

    func testAlertNotShownAfterDismissal() throws {
        let competitionId = try createTestCompetition(name: "Finished Competition")
        try setCompetitionArchived(competitionId: competitionId, userPoints: 500)

        launchApp(loggedIn: true)
        XCTAssertTrue(homeScreen.waitForExistence(timeout: 30))
        XCTAssertTrue(endScreen.waitForExistence(timeout: 30))

        endDismissButton.tap()
        XCTAssertTrue(endScreen.waitForNonExistence(timeout: 5))

        // Background and foreground the app — the dismissed competition should not
        // reappear on relaunch (the VM marks it seen in UserDefaults).
        XCUIDevice.shared.press(.home)
        app.activate()

        XCTAssertFalse(endScreen.waitForExistence(timeout: 5))
    }

    func testRematchOpensTheForm() throws {
        let competitionId = try createTestCompetition(name: "Rematch Competition")
        try setCompetitionArchived(competitionId: competitionId, userPoints: 500)

        launchApp(loggedIn: true)

        XCTAssertTrue(homeScreen.waitForExistence(timeout: 30))
        XCTAssertTrue(endScreen.waitForExistence(timeout: 30))

        // The bug: the results closed but nothing followed
        let rematchButton = element("competitionEndRematchButton")
        XCTAssertTrue(rematchButton.waitForExistence(timeout: 5))
        rematchButton.tap()

        XCTAssertTrue(endScreen.waitForNonExistence(timeout: 5))
        XCTAssertTrue(element("competitionNameField").waitForExistence(timeout: 10))

        takeScreenshot(name: "12_RematchForm")
    }

    func testFirstTapOnShareHasSomethingToShare() throws {
        let competitionId = try createTestCompetition(name: "Shared Competition")
        try setCompetitionArchived(competitionId: competitionId, userPoints: 500)

        launchApp(loggedIn: true)
        XCTAssertTrue(endScreen.waitForExistence(timeout: 30))

        let shareButton = element("competitionEndShareButton")
        XCTAssertTrue(shareButton.waitForExistence(timeout: 5))
        shareButton.tap()

        // The bug: the first tap opened a share sheet with no items, which offers no actions.
        // Copy is offered whenever there is something to share.
        let copyAction = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label == %@", "Copy")).firstMatch
        XCTAssertTrue(copyAction.waitForExistence(timeout: 15), "The first tap on Share opened an empty share sheet")
        takeScreenshot(name: "15_ShareResults")
    }

    func testSeveralEndedCompetitionsShareOneRecap() throws {
        for (name, points) in [("Step Showdown", 500), ("Ring Rumble", 300), ("Move Month", 200)] {
            let competitionId = try createTestCompetition(name: name)
            try setCompetitionArchived(competitionId: competitionId, userPoints: points)
        }

        launchApp(loggedIn: true)
        XCTAssertTrue(homeScreen.waitForExistence(timeout: 30))
        XCTAssertTrue(endScreen.waitForExistence(timeout: 30))

        let rows = app.buttons.matching(identifier: "competitionRecapRow")
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 5))
        XCTAssertEqual(rows.count, 3)
        takeScreenshot(name: "13_CompetitionRecap")

        // Open a podium and come back to the list
        rows.firstMatch.tap()
        let backButton = element("competitionEndBackToRecap")
        XCTAssertTrue(backButton.waitForExistence(timeout: 5))
        XCTAssertTrue(element("competitionEndRematchButton").exists)
        takeScreenshot(name: "14_CompetitionRecapPodium")
        backButton.tap()
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 5))

        // One Done closes all of them for good
        tap(element("competitionEndDone"))
        XCTAssertTrue(endScreen.waitForNonExistence(timeout: 5))
        XCTAssertFalse(endScreen.waitForExistence(timeout: 5))
    }

    func testFullStandingsReturnsToRecap() throws {
        for name in ["Step Showdown", "Ring Rumble"] {
            let competitionId = try createTestCompetition(name: name)
            try setCompetitionArchived(competitionId: competitionId, userPoints: 500)
        }

        launchApp(loggedIn: true)
        XCTAssertTrue(endScreen.waitForExistence(timeout: 30))

        let rows = app.buttons.matching(identifier: "competitionRecapRow")
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 5))
        rows.firstMatch.tap()
        let standingsButton = element("competitionEndStandingsButton")
        XCTAssertTrue(standingsButton.waitForExistence(timeout: 5))
        standingsButton.tap()

        let detailScreen = element("competitionDetailScreen")
        XCTAssertTrue(detailScreen.waitForExistence(timeout: 10))
        app.navigationBars.buttons["BackButton"].firstMatch.tap()

        // The recap isn't finished yet, so it comes back
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 10))
    }

    func testProcessingResultsCompetitionDoesNotShowAlert() throws {
        try createTestCompetition(name: "Still Processing")

        launchApp(loggedIn: true)
        XCTAssertTrue(homeScreen.waitForExistence(timeout: 10))
        XCTAssertFalse(endScreen.waitForExistence(timeout: 3))
    }

    func testNoAlertWhenNoCompetitions() {
        launchApp(loggedIn: true)
        XCTAssertTrue(homeScreen.waitForExistence(timeout: 10))
        XCTAssertFalse(endScreen.waitForExistence(timeout: 3))
    }
}
