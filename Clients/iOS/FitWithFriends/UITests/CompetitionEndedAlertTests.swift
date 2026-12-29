//
//  CompetitionEndedAlertTests.swift
//  FitWithFriends UITests
//
//  Note: the redesign replaces the old `UIAlert` with a full-screen
//  `CompetitionEndView` sheet. Tests now look for the screen's accessibility
//  identifier rather than `app.alerts.firstMatch`. Several ended competitions share one
//  sheet: a recap list whose rows open each podium.
//

import XCTest

final class CompetitionEndedAlertTests: FWFUITestBase {
    private var homeScreen: XCUIElement { app.otherElements["homeScreen"] }
    private var endScreen: XCUIElement { app.staticTexts["competitionEndScreen"] }
    private var endDismissButton: XCUIElement { app.buttons["competitionEndDismiss"] }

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

    func testRematchOpensCreateWizard() throws {
        let competitionId = try createTestCompetition(name: "Rematch Competition")
        try setCompetitionArchived(competitionId: competitionId, userPoints: 500)

        launchApp(loggedIn: true)

        XCTAssertTrue(homeScreen.waitForExistence(timeout: 30))
        XCTAssertTrue(endScreen.waitForExistence(timeout: 30))

        // Tapping the rematch / new-competition CTA must dismiss the end cover AND
        // open the create wizard (the bug: the cover dismissed but nothing followed).
        let rematchButton = app.buttons["competitionEndRematchButton"]
        XCTAssertTrue(rematchButton.waitForExistence(timeout: 5))
        rematchButton.tap()

        XCTAssertTrue(endScreen.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.otherElements["createWizard"].waitForExistence(timeout: 10))

        takeScreenshot(name: "12_RematchCreateWizard")
    }

    func testFirstTapOnShareHasSomethingToShare() throws {
        let competitionId = try createTestCompetition(name: "Shared Competition")
        try setCompetitionArchived(competitionId: competitionId, userPoints: 500)

        launchApp(loggedIn: true)
        XCTAssertTrue(endScreen.waitForExistence(timeout: 30))

        let shareButton = app.buttons["competitionEndShareButton"]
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
        let backButton = app.buttons["competitionEndBackToRecap"]
        XCTAssertTrue(backButton.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["competitionEndRematchButton"].exists)
        takeScreenshot(name: "14_CompetitionRecapPodium")
        backButton.tap()
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 5))

        // One Done closes all of them for good
        endDismissButton.tap()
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
        let standingsButton = app.buttons["competitionEndStandingsButton"]
        XCTAssertTrue(standingsButton.waitForExistence(timeout: 5))
        standingsButton.tap()

        let detailScreen = app.staticTexts["competitionDetailScreen"]
        XCTAssertTrue(detailScreen.waitForExistence(timeout: 10))
        // Drag the standings sheet down to close it
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.12))
            .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.95)))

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
