//
//  CompetitionTests.swift
//  FitWithFriends UITests
//
//  Created by Dan O'Connor on 3/27/26.
//
//  Updated for the redesigned 3-step create wizard (Templates → Scoring → Invite).
//  Tests tap "Start blank" on Step 1 to land on the scoring step, then drive the
//  scoring config. The old single-form flow no longer exists.
//

import XCTest

final class CompetitionTests: FWFUITestBase {
    private var homeScreen: XCUIElement { app.otherElements["homeScreen"] }
    private var createWizard: XCUIElement { app.otherElements["createWizard"] }
    private var competitionDetailScreen: XCUIElement { app.staticTexts["competitionDetailScreen"] }

    private var createButton: XCUIElement { app.buttons["createCompetitionButton"] }
    private var startBlankButton: XCUIElement { app.buttons["createWizardStartBlank"] }
    private var submitButton: XCUIElement { app.buttons["createCompetitionSubmitButton"] }
    private var proUpgradeButton: XCUIElement { app.buttons["createCompetitionProUpgradeButton"] }

    /// Tap "Start a new competition" then "Start blank" so we're on Step 2 (scoring).
    /// Most wizard tests want to drive the scoring config directly without picking a template.
    private func openScoringStep() {
        XCTAssertTrue(createButton.waitForExistence(timeout: 5))
        createButton.tap()

        XCTAssertTrue(createWizard.waitForExistence(timeout: 5))
        XCTAssertTrue(startBlankButton.waitForExistence(timeout: 3))
        startBlankButton.tap()
    }

    func testCreateCompetition() {
        launchApp(loggedIn: true)
        XCTAssertTrue(homeScreen.waitForExistence(timeout: 10))

        openScoringStep()

        // Fill in competition name
        let nameField = app.textFields["e.g., January Challenge"]
        XCTAssertTrue(nameField.waitForExistence(timeout: 3))
        nameField.tap()
        nameField.typeText("My Test Competition")

        takeScreenshot(name: "04_CreateCompetition")

        // Tap Create button — uses an accessibility label of "Create" so we can
        // match the legacy expectation, but identifier is more reliable.
        XCTAssertTrue(submitButton.waitForExistence(timeout: 3))
        submitButton.tap()

        // Wizard advances to the Invite step on success — we're still inside the
        // sheet, so the home screen is hidden behind it. Verify the new competition
        // appears in the manager (it should land in the invite step's share card).
        XCTAssertTrue(app.staticTexts["My Test Competition"].waitForExistence(timeout: 10))
    }

    func testCompetitionDetail() throws {
        // Create a test competition via the backend API
        try createTestCompetition(name: "Detail Test Competition")

        launchApp(loggedIn: true)

        // Wait for the home screen to load and competition to appear
        XCTAssertTrue(homeScreen.waitForExistence(timeout: 10))
        let competitionText = app.staticTexts["Detail Test Competition"]
        XCTAssertTrue(competitionText.waitForExistence(timeout: 15))

        // Tap the competition to open detail
        competitionText.tap()

        // Verify detail view appears (replaces the old `Competition Details` nav bar)
        XCTAssertTrue(competitionDetailScreen.waitForExistence(timeout: 5))

        takeScreenshot(name: "05_CompetitionDetail")
    }

    func testCompletedCompetitionDrawerAndDetail() throws {
        let competitionId = try createTestCompetition(name: "Completed Comp Test")

        // Shift the window into the past so the competition lands in the Completed bucket.
        let start = Date(timeIntervalSinceNow: -14 * 24 * 60 * 60)
        let end = Date(timeIntervalSinceNow: -1 * 24 * 60 * 60)
        try setCompetitionDates(competitionId: competitionId, start: start, end: end)

        // Seed activity within the new window so standings + recap have real data.
        try seedSelfActivityData(daysAgo: 14,
                                 caloriesBurned: 500, caloriesGoal: 400,
                                 exerciseTime: 35, exerciseTimeGoal: 30,
                                 standTime: 12, standTimeGoal: 12)
        try seedCompetitionWithUsers(competitionId: competitionId)

        launchApp(loggedIn: true)
        XCTAssertTrue(homeScreen.waitForExistence(timeout: 10))

        // The competition sits in the collapsed "Completed" drawer — expand it.
        let drawer = app.buttons["competitionDrawer_Completed"]
        XCTAssertTrue(drawer.waitForExistence(timeout: 15))
        drawer.tap()

        // Tap the compact completed row to open the detail sheet.
        let row = app.staticTexts["Completed Comp Test"]
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.tap()

        XCTAssertTrue(competitionDetailScreen.waitForExistence(timeout: 5))

        // Completed detail shows the result card, recap grid, and standings (instead of the live
        // "Time left" standing card). The server hasn't archived it, so the scores aren't final:
        // the page mustn't name a winner yet.
        // (The card's title shows in capitals, but tests and VoiceOver get its original text.)
        XCTAssertTrue(app.staticTexts["Your result so far"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Your competition recap"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Standings so far"].exists)
        XCTAssertTrue(app.staticTexts["LEADER"].exists)
        for early in ["Your final result", "Final standings", "CHAMPION", "WINNER"] {
            XCTAssertFalse(app.staticTexts[early].exists, "Shows \"\(early)\" before the scores are final")
        }

        takeScreenshot(name: "11_CompletedCompetitionDetail")
    }

    func testCompletedDetailNamesChampionOnceFinal() throws {
        let competitionId = try createTestCompetition(name: "Final Comp Test")
        let otherIds = try seedCompetitionWithUsers(competitionId: competitionId)
        try setCompetitionDates(competitionId: competitionId,
                                start: Date(timeIntervalSinceNow: -14 * 24 * 60 * 60),
                                end: Date(timeIntervalSinceNow: -2 * 24 * 60 * 60))
        try setCompetitionArchived(competitionId: competitionId,
                                   userPoints: 900,
                                   additionalUserPoints: otherIds.enumerated().map { (userId: $1, points: 500 - $0 * 100) })

        launchApp(loggedIn: true)

        // Final results are announced first; close that popup to get to the home screen.
        let endScreen = app.staticTexts["competitionEndScreen"]
        XCTAssertTrue(endScreen.waitForExistence(timeout: 30))
        app.buttons["competitionEndDismiss"].tap()
        XCTAssertTrue(endScreen.waitForNonExistence(timeout: 5))

        let drawer = app.buttons["competitionDrawer_Completed"]
        XCTAssertTrue(drawer.waitForExistence(timeout: 15))
        drawer.tap()

        let row = app.staticTexts["Final Comp Test"]
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.tap()

        XCTAssertTrue(competitionDetailScreen.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Your final result"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["CHAMPION"].exists)
        XCTAssertTrue(app.staticTexts["Final standings"].exists)

        takeScreenshot(name: "18_CompletedCompetitionDetailFinal")
    }

    func testRematchFromCompletedDetailOpensCreateWizard() throws {
        let competitionId = try createTestCompetition(name: "Rematch Detail Comp")

        // Shift the window into the past so the competition is completed (shows the rematch CTA).
        let start = Date(timeIntervalSinceNow: -14 * 24 * 60 * 60)
        let end = Date(timeIntervalSinceNow: -1 * 24 * 60 * 60)
        try setCompetitionDates(competitionId: competitionId, start: start, end: end)
        try seedCompetitionWithUsers(competitionId: competitionId)

        launchApp(loggedIn: true)
        XCTAssertTrue(homeScreen.waitForExistence(timeout: 10))

        let drawer = app.buttons["competitionDrawer_Completed"]
        XCTAssertTrue(drawer.waitForExistence(timeout: 15))
        drawer.tap()

        let row = app.staticTexts["Rematch Detail Comp"]
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.tap()

        XCTAssertTrue(competitionDetailScreen.waitForExistence(timeout: 5))

        // Tapping rematch must dismiss the detail sheet AND open the create wizard
        // (the bug: the sheet dismissed but nothing followed).
        let rematchButton = app.buttons["competitionDetailRematchButton"]
        XCTAssertTrue(rematchButton.waitForExistence(timeout: 5))
        rematchButton.tap()

        XCTAssertTrue(competitionDetailScreen.waitForNonExistence(timeout: 5))
        XCTAssertTrue(createWizard.waitForExistence(timeout: 10))
    }

    /// Launches the app, opens a finished competition's page, and taps Share once. Copy is only
    /// offered when there is something to share.
    private func assertFirstTapSharesResults(competitionName: String, screenshot: String) {
        launchApp(loggedIn: true)
        XCTAssertTrue(homeScreen.waitForExistence(timeout: 10))

        let drawer = app.buttons["competitionDrawer_Completed"]
        XCTAssertTrue(drawer.waitForExistence(timeout: 15))
        drawer.tap()

        let row = app.staticTexts[competitionName]
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.tap()
        XCTAssertTrue(competitionDetailScreen.waitForExistence(timeout: 5))

        let shareButton = app.buttons["competitionDetailShareButton"]
        XCTAssertTrue(shareButton.waitForExistence(timeout: 5))
        shareButton.tap()

        let copyAction = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label == %@", "Copy")).firstMatch
        XCTAssertTrue(copyAction.waitForExistence(timeout: 15), "The first tap on Share offered nothing to share")
        takeScreenshot(name: screenshot)
    }

    func testCreatorSharesResultsFromCompletedDetail() throws {
        let competitionId = try createTestCompetition(name: "Creator Share Comp")
        try setCompetitionDates(competitionId: competitionId,
                                start: Date(timeIntervalSinceNow: -14 * 24 * 60 * 60),
                                end: Date(timeIntervalSinceNow: -1 * 24 * 60 * 60))
        try seedCompetitionWithUsers(competitionId: competitionId)

        assertFirstTapSharesResults(competitionName: "Creator Share Comp", screenshot: "16_ShareCompletedCreator")
    }

    /// The bug: Share did nothing for anyone but the creator.
    func testMemberSharesResultsFromCompletedDetail() throws {
        // Seeding a competition is how the tests make other users; one of them creates the
        // competition that the test user then joins.
        let helperId = try createTestCompetition(name: "Helper Comp")
        let creatorId = try XCTUnwrap(try seedCompetitionWithUsers(competitionId: helperId).first)
        try makeAuthenticatedRequest(method: "POST", path: "competitions/delete", body: ["competitionId": helperId])

        let competitionId = try createPublicCompetition(name: "Member Share Comp", createdBy: creatorId)
        try makeUserPro()
        let (_, joinResponse) = try makeAuthenticatedRequest(method: "POST", path: "competitions/joinPublic",
                                                             body: ["competitionId": competitionId])
        XCTAssertEqual(joinResponse.statusCode, 200, "Failed to join public competition")
        // The shared clean-up deletes competitions, which only their creator can do.
        let memberId = try XCTUnwrap(userId)
        addTeardownBlock { [self] in
            _ = try? makeAuthenticatedRequest(method: "POST", path: "competitions/leave",
                                              body: ["userId": memberId, "competitionId": competitionId])
        }

        try seedCompetitionWithUsers(competitionId: competitionId)
        try setCompetitionDates(competitionId: competitionId,
                                start: Date(timeIntervalSinceNow: -14 * 24 * 60 * 60),
                                end: Date(timeIntervalSinceNow: -1 * 24 * 60 * 60))

        assertFirstTapSharesResults(competitionName: "Member Share Comp", screenshot: "17_ShareCompletedMember")
    }

    func testScoringRulesSheetOpensFromDetail() throws {
        try createTestCompetition(name: "Rules Sheet Test")

        launchApp(loggedIn: true)

        XCTAssertTrue(homeScreen.waitForExistence(timeout: 10))
        let competitionText = app.staticTexts["Rules Sheet Test"]
        XCTAssertTrue(competitionText.waitForExistence(timeout: 15))
        competitionText.tap()

        XCTAssertTrue(competitionDetailScreen.waitForExistence(timeout: 5))

        // Tap the ? help button in the header to open the "How scoring works" sheet.
        let helpButton = app.buttons["scoringRulesButton"]
        XCTAssertTrue(helpButton.waitForExistence(timeout: 5))
        helpButton.tap()

        // The sheet surfaces its "HOW SCORING WORKS" header tag and a worked example.
        XCTAssertTrue(app.staticTexts["HOW SCORING WORKS"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["WORKED EXAMPLE"].waitForExistence(timeout: 5))

        takeScreenshot(name: "10_ScoringRulesSheet")
    }

    func testUserDetailsView() throws {
        // Create a competition with activity data
        let competitionId = try createCompetitionForScreenshots(name: "User Detail Test", daysInPast: 3)
        try seedCompetitionWithUsers(competitionId: competitionId)
        try seedSelfActivityData(daysAgo: 3,
                                  caloriesBurned: 300, caloriesGoal: 400,
                                  exerciseTime: 25, exerciseTimeGoal: 30,
                                  standTime: 10, standTimeGoal: 12)

        launchApp(loggedIn: true)

        // Wait for the home screen and competition to load
        XCTAssertTrue(homeScreen.waitForExistence(timeout: 10))
        let competitionText = app.staticTexts["User Detail Test"]
        XCTAssertTrue(competitionText.waitForExistence(timeout: 15))

        // Open competition detail
        competitionText.tap()
        XCTAssertTrue(competitionDetailScreen.waitForExistence(timeout: 5))

        // Tap on Alice Chen (first seeded user) to view their daily details.
        // Scope to the leaderboard in the detail sheet to avoid matching the
        // home screen leaderboard.
        let leaderboard = app.otherElements["competitionLeaderboard"].firstMatch
        XCTAssertTrue(leaderboard.waitForExistence(timeout: 5))
        let userRow = leaderboard.staticTexts["Alice Chen"]
        XCTAssertTrue(userRow.waitForExistence(timeout: 5))
        userRow.tap()

        // Verify user details view appears with the Alice Chen header.
        // The redesigned daily details uses inline navigation title.
        XCTAssertTrue(app.navigationBars["Alice Chen"].waitForExistence(timeout: 10))

        takeScreenshot(name: "06_UserDailyDetails")
    }

    func testPrivateBadgeShown() throws {
        try createTestCompetition(name: "Private Badge Test")

        launchApp(loggedIn: true)

        XCTAssertTrue(homeScreen.waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Private Badge Test"].waitForExistence(timeout: 10))

        // Private competitions should show a "Private" badge
        XCTAssertTrue(app.staticTexts["Private"].waitForExistence(timeout: 5))
    }

    func testCreateCompetitionScoringDropdownExists() {
        launchApp(loggedIn: true)
        XCTAssertTrue(homeScreen.waitForExistence(timeout: 10))

        openScoringStep()

        // The redesign replaces the dropdown menu with a segmented control. All
        // three scoring modes are visible at the same time.
        XCTAssertTrue(app.buttons["scoringMode_Rings"].waitForExistence(timeout: 3),
                      "Rings segment should be visible")
        XCTAssertTrue(app.buttons["scoringMode_Daily"].exists,
                      "Daily segment should be visible")
        XCTAssertTrue(app.buttons["scoringMode_Workouts"].exists,
                      "Workouts segment should be visible")
    }

    func testCreateCompetitionKeyboardDismiss() {
        launchApp(loggedIn: true)
        XCTAssertTrue(homeScreen.waitForExistence(timeout: 10))

        openScoringStep()

        // Tap the name field and type some text
        let nameField = app.textFields["e.g., January Challenge"]
        XCTAssertTrue(nameField.waitForExistence(timeout: 3))
        nameField.tap()
        nameField.typeText("Test")

        // Verify keyboard is visible by checking the Done button exists
        let doneButton = app.buttons["Done"]
        XCTAssertTrue(doneButton.waitForExistence(timeout: 3), "Keyboard Done button should be visible")
        doneButton.tap()

        // After tapping Done the keyboard should be dismissed — wait for the
        // dismissal animation to complete before asserting.
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 3))
    }

    func testCreateCompetitionProUpgradeShownForNonProUser() {
        launchApp(loggedIn: true, isPro: false)
        XCTAssertTrue(homeScreen.waitForExistence(timeout: 10))

        openScoringStep()

        // Switch to a Pro-only scoring mode
        let workoutsSegment = app.buttons["scoringMode_Workouts"]
        XCTAssertTrue(workoutsSegment.waitForExistence(timeout: 3))
        workoutsSegment.tap()

        // For a non-pro user selecting a pro-only scoring type, the wizard's
        // submit button is the Pro upgrade CTA (accessibility label "Upgrade to Pro").
        XCTAssertTrue(proUpgradeButton.waitForExistence(timeout: 3),
                      "Pro upgrade CTA should appear in the wizard for non-pro users selecting a pro scoring type")

        // The regular Create button should NOT be present
        XCTAssertFalse(submitButton.exists,
                       "Create button should not be shown when Pro upgrade is required")
    }

    func testCreateCompetitionCreateButtonShownForProUser() {
        launchApp(loggedIn: true, isPro: true)
        XCTAssertTrue(homeScreen.waitForExistence(timeout: 10))

        openScoringStep()

        // Fill in competition name so canSubmit is true
        let nameField = app.textFields["e.g., January Challenge"]
        XCTAssertTrue(nameField.waitForExistence(timeout: 3))
        nameField.tap()
        nameField.typeText("Pro Competition")

        // For a pro user, the Create button should be visible
        XCTAssertTrue(submitButton.waitForExistence(timeout: 3),
                      "Create button should be visible for pro users")

        // Pro upgrade button should NOT be present
        XCTAssertFalse(proUpgradeButton.exists,
                       "Pro upgrade CTA should not appear for pro users")
    }

    func testCreateCompetitionWorkoutTypeAnyOption() {
        launchApp(loggedIn: true, isPro: true)
        XCTAssertTrue(homeScreen.waitForExistence(timeout: 10))

        openScoringStep()

        // Switch to the Workouts mode
        let workoutsSegment = app.buttons["scoringMode_Workouts"]
        XCTAssertTrue(workoutsSegment.waitForExistence(timeout: 3))
        workoutsSegment.tap()

        // Open the workout types picker sheet
        let workoutTypesButton = app.buttons["workoutTypesPickerButton"]
        XCTAssertTrue(workoutTypesButton.waitForExistence(timeout: 3))
        workoutTypesButton.tap()

        // Verify "Any workout type" appears at the top of the picker sheet
        XCTAssertTrue(app.staticTexts["Any workout type"].waitForExistence(timeout: 3),
                      "The workout type picker should include an 'Any workout type' option")
    }
}
