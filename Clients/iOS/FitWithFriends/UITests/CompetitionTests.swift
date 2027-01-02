//
//  CompetitionTests.swift
//  FitWithFriends UITests
//
//  Created by Dan O'Connor on 3/27/26.
//
//  Starting a competition, and a competition's own page while it runs and after it ends.
//

import XCTest

final class CompetitionTests: FWFUITestBase {
    private var nameField: XCUIElement { element("competitionNameField") }
    private var submitButton: XCUIElement { element("createCompetitionSubmitButton") }
    private var proUpgradeButton: XCUIElement { element("createCompetitionProUpgradeButton") }

    private func openCreateForm(isPro: Bool = false) {
        launchApp(loggedIn: true, isPro: isPro)
        tap(element("createCompetitionButton"))
        XCTAssertTrue(nameField.waitForExistence(timeout: 5))
    }

    /// A competition that ended yesterday, whose last scores are still coming in.
    @discardableResult
    private func createEndedCompetition(name: String) throws -> (id: String, others: [String]) {
        let competitionId = try createTestCompetition(name: name)
        try setCompetitionDates(competitionId: competitionId,
                                start: Date(timeIntervalSinceNow: -14 * 24 * 60 * 60),
                                end: Date(timeIntervalSinceNow: -1 * 24 * 60 * 60))
        return (competitionId, try seedCompetitionWithUsers(competitionId: competitionId))
    }

    // MARK: - Starting one

    func testCreateCompetition() {
        openCreateForm()

        nameField.tap()
        nameField.typeText("My Test Competition")
        // Return closes the keyboard, it doesn't start a new line in the name
        nameField.typeText("\n")
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5))
        takeScreenshot(name: "04_CreateCompetition")

        tap(submitButton)

        // Inviting friends comes next
        XCTAssertTrue(element("shareInviteButton").waitForExistence(timeout: 15))
        XCTAssertTrue(app.staticTexts["My Test Competition"].exists)
        takeScreenshot(name: "04b_InviteFriends")

        // And the competition is on the home screen afterwards
        tap(app.buttons["closeButton"].firstMatch)
        XCTAssertTrue(element("heroCompetitionCard", containing: "My Test Competition").waitForExistence(timeout: 15))
    }

    /// A free user gets told about the limit before filling in the form, not after.
    func testCreateCompetition_freeLimitShowsAtOnce() throws {
        try createTestCompetition(name: "The Only One")
        launchApp(loggedIn: true)
        XCTAssertTrue(element("heroCompetitionCard", containing: "The Only One").waitForExistence(timeout: 15))

        tap(element("createCompetitionButton"))

        XCTAssertTrue(element("competitionLimitNotice").waitForExistence(timeout: 5))
        XCTAssertTrue(proUpgradeButton.exists)
        XCTAssertFalse(submitButton.exists)
    }

    func testCreateCompetition_threeWaysToScore() {
        openCreateForm()

        XCTAssertTrue(element("scoringMode_Rings").waitForExistence(timeout: 3))
        XCTAssertTrue(element("scoringMode_Daily").exists)
        XCTAssertTrue(element("scoringMode_Workouts").exists)
    }

    func testCreateCompetition_workoutsNeedPro() {
        openCreateForm(isPro: false)
        XCTAssertTrue(submitButton.waitForExistence(timeout: 3), "Rings are free")

        tap(element("scoringMode_Workouts"))

        XCTAssertTrue(proUpgradeButton.waitForExistence(timeout: 3))
        XCTAssertFalse(submitButton.exists)
    }

    func testCreateCompetition_proCanPickWorkouts() {
        openCreateForm(isPro: true)

        tap(element("scoringMode_Workouts"))
        XCTAssertTrue(submitButton.waitForExistence(timeout: 3))
        XCTAssertFalse(proUpgradeButton.exists)

        tap(element("workoutTypesPickerButton"))
        XCTAssertTrue(element("anyWorkoutRow").waitForExistence(timeout: 5))
        tap(element("workoutType_Running"))
        tap(element("useWorkoutTypesButton"))
        XCTAssertTrue(submitButton.waitForExistence(timeout: 5))
    }

    // MARK: - While it runs

    func testCompetitionDetail() throws {
        let competitionId = try createTestCompetition(name: "Detail Test Competition")
        try seedCompetitionWithUsers(competitionId: competitionId)

        launchApp(loggedIn: true)
        openCompetition(named: "Detail Test Competition")

        XCTAssertTrue(element("standingsRow", containing: "Alice Chen").waitForExistence(timeout: 5))
        takeScreenshot(name: "05_CompetitionDetail")
    }

    func testScoringRulesSheetOpensFromDetail() throws {
        let competitionId = try createTestCompetition(name: "Rules Sheet Test")
        try seedCompetitionWithUsers(competitionId: competitionId)

        launchApp(loggedIn: true)
        openCompetition(named: "Rules Sheet Test")
        tap(element("scoringRulesButton"))

        XCTAssertTrue(element("scoringRulesSheet").waitForExistence(timeout: 5))
        XCTAssertTrue(element("scoringExample").exists)
        takeScreenshot(name: "10_ScoringRulesSheet")
    }

    func testPersonView() throws {
        let competitionId = try createCompetitionForScreenshots(name: "User Detail Test", daysInPast: 3)
        try seedCompetitionWithUsers(competitionId: competitionId)
        try seedSelfActivityData(daysAgo: 3,
                                 caloriesBurned: 300, caloriesGoal: 400,
                                 exerciseTime: 25, exerciseTimeGoal: 30,
                                 standTime: 10, standTimeGoal: 12)

        launchApp(loggedIn: true)
        openCompetition(named: "User Detail Test")
        tap(element("standingsRow", containing: "Alice Chen"))

        XCTAssertTrue(element("personScreen").waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Alice Chen"].exists)
        XCTAssertTrue(element("dayRow").waitForExistence(timeout: 10))
        takeScreenshot(name: "06_UserDailyDetails")
    }

    // MARK: - Removing someone

    func testCreatorRemovesSomeone() throws {
        let competitionId = try createTestCompetition(name: "Remove Test")
        try seedCompetitionWithUsers(competitionId: competitionId)
        let oldToken = try inviteToken(competitionId: competitionId)

        launchApp(loggedIn: true)
        openCompetition(named: "Remove Test")
        tap(element("competitionDetailMenu"))
        tap(app.buttons["Remove someone"].firstMatch)
        XCTAssertTrue(element("removePeopleScreen").waitForExistence(timeout: 5))

        let removeJames = app.buttons["Remove James Park"].firstMatch
        tap(removeJames)
        takeScreenshot(name: "19_RemoveSomeone")
        // Changing your mind keeps them in
        app.alerts.buttons["Cancel"].tap()
        XCTAssertTrue(removeJames.exists)

        removeJames.tap()
        app.alerts.buttons["Remove"].tap()
        XCTAssertTrue(removeJames.waitForNonExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Remove Alice Chen"].firstMatch.exists)

        tap(app.buttons["closeButton"].firstMatch)
        XCTAssertTrue(element("standingsRow", containing: "Alice Chen").waitForExistence(timeout: 5))
        XCTAssertFalse(element("standingsRow", containing: "James Park").exists)

        // They can't come back with the link they had
        XCTAssertNotEqual(try inviteToken(competitionId: competitionId), oldToken)
    }

    /// Only the person who started a competition can take people out of it.
    func testMemberCannotRemoveAnyone() throws {
        try joinCompetitionOfSomeoneElse(name: "Member Test")

        launchApp(loggedIn: true)
        openCompetition(named: "Member Test")
        tap(element("competitionDetailMenu"))

        XCTAssertTrue(app.buttons["Leave competition"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Remove someone"].exists)
    }

    private func inviteToken(competitionId: String) throws -> String {
        let (data, _) = try makeAuthenticatedRequest(method: "GET", path: "competitions/\(competitionId)/adminDetail")
        let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        return try XCTUnwrap(json?["competitionAccessToken"] as? String)
    }

    /// A public competition that another test user started and the signed-in user joined.
    @discardableResult
    private func joinCompetitionOfSomeoneElse(name: String) throws -> String {
        // Seeding a competition is how the tests make other users; one of them creates the
        // competition that the test user then joins.
        let helperId = try createTestCompetition(name: "Helper Comp")
        let creatorId = try XCTUnwrap(try seedCompetitionWithUsers(competitionId: helperId).first)
        try makeAuthenticatedRequest(method: "POST", path: "competitions/delete", body: ["competitionId": helperId])

        let competitionId = try createPublicCompetition(name: name, createdBy: creatorId)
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
        return competitionId
    }

    // MARK: - After it ended

    func testEndedCompetitionDoesNotNameAWinnerYet() throws {
        try createEndedCompetition(name: "Completed Comp Test")

        launchApp(loggedIn: true)
        openCompetition(named: "Completed Comp Test")

        // The server hasn't archived it, so the scores can still change
        XCTAssertTrue(element("competitionResultCard").waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Standings so far"].waitForExistence(timeout: 5))
        for early in ["Final standings", "You won."] {
            XCTAssertFalse(app.staticTexts[early].exists, "Shows \"\(early)\" before the scores are final")
        }
        takeScreenshot(name: "11_CompletedCompetitionDetail")
    }

    func testEndedCompetitionNamesTheWinnerOnceFinal() throws {
        let (competitionId, others) = try createEndedCompetition(name: "Final Comp Test")
        try setCompetitionArchived(competitionId: competitionId,
                                   userPoints: 900,
                                   additionalUserPoints: others.enumerated().map { (userId: $1, points: 500 - $0 * 100) })

        launchApp(loggedIn: true)

        // Final results are announced first; close that to get to the home screen
        let endScreen = element("competitionEndScreen")
        XCTAssertTrue(endScreen.waitForExistence(timeout: 30))
        tap(element("competitionEndDismiss"))
        XCTAssertTrue(endScreen.waitForNonExistence(timeout: 5))

        openCompetition(named: "Final Comp Test")
        XCTAssertTrue(app.staticTexts["You won."].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Final standings"].exists)
        takeScreenshot(name: "18_CompletedCompetitionDetailFinal")
    }

    func testRematchFromEndedCompetitionOpensTheForm() throws {
        try createEndedCompetition(name: "Rematch Detail Comp")

        launchApp(loggedIn: true)
        openCompetition(named: "Rematch Detail Comp")
        tap(element("competitionDetailRematchButton"))

        XCTAssertTrue(nameField.waitForExistence(timeout: 10))
    }

    /// Opens a finished competition's page and taps Share once. Copy is only offered when there is
    /// something to share.
    private func assertFirstTapSharesResults(competitionName: String, screenshot: String) {
        launchApp(loggedIn: true)
        openCompetition(named: competitionName)
        tap(element("competitionDetailShareButton"))

        let copyAction = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label == %@", "Copy")).firstMatch
        XCTAssertTrue(copyAction.waitForExistence(timeout: 15), "The first tap on Share offered nothing to share")
        takeScreenshot(name: screenshot)
    }

    func testCreatorSharesResultsFromEndedCompetition() throws {
        try createEndedCompetition(name: "Creator Share Comp")
        assertFirstTapSharesResults(competitionName: "Creator Share Comp", screenshot: "16_ShareCompletedCreator")
    }

    /// The bug: Share did nothing for anyone but the creator.
    func testMemberSharesResultsFromEndedCompetition() throws {
        let competitionId = try joinCompetitionOfSomeoneElse(name: "Member Share Comp")
        try setCompetitionDates(competitionId: competitionId,
                                start: Date(timeIntervalSinceNow: -14 * 24 * 60 * 60),
                                end: Date(timeIntervalSinceNow: -1 * 24 * 60 * 60))
        assertFirstTapSharesResults(competitionName: "Member Share Comp", screenshot: "17_ShareCompletedMember")
    }
}
