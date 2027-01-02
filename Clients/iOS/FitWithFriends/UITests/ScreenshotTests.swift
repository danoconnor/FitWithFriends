//
//  ScreenshotTests.swift
//  FitWithFriends UITests
//
//  Captures App Store screenshots in the language fastlane asks for. Run via: bundle exec fastlane screenshots
//  Requires Docker to be installed (the lane manages compose up/down).
//

import XCTest

final class ScreenshotTests: FWFUITestBase {
    private var competitionName: String { ScreenshotNames.competition(Snapshot.deviceLanguage) }

    override func setUpWithError() throws {
        // Reads the language, which the competitions' names need before the app starts
        setupSnapshot(XCUIApplication())
        try super.setUpWithError()
    }

    override func setupApp(_ app: XCUIApplication) {
        setupSnapshot(app)
    }

    /// The user's own calories, exercise minutes and stand hours, starting with today and going back.
    /// The goals are 400, 30 and 12, so most of these days close all rings.
    private static let ownDays = [
        (335, 35, 9), (480, 42, 12), (340, 36, 12), (425, 33, 12), (460, 40, 12),
        (410, 31, 12), (440, 38, 12), (380, 29, 12), (430, 35, 12)
    ]

    private func day(_ daysAgo: Int) -> Date {
        Date(timeIntervalSinceNow: -Double(daysAgo) * 24 * 60 * 60)
    }

    private func seedOwnDays(from first: Int, through last: Int = 0) throws {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withFullDate]
        formatter.timeZone = .current
        let summaries: [[String: Any]] = (last...first).map { daysAgo in
            let (calories, exercise, stand) = Self.ownDays[daysAgo]
            return ["date": formatter.string(from: day(daysAgo)),
                    "activeCaloriesBurned": calories, "activeCaloriesGoal": 400,
                    "exerciseTime": exercise, "exerciseTimeGoal": 30,
                    "standTime": stand, "standTimeGoal": 12]
        }
        let (_, response) = try makeAuthenticatedRequest(method: "POST", path: "activityData/dailySummary", body: ["values": summaries])
        XCTAssertEqual(response.statusCode, 200, "Failed to save the user's own days")
    }

    /// Takes a picture of the app alone: a new simulator shows alerts and notifications of its own.
    private func picture(_ name: String) {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let alert = springboard.alerts.firstMatch
        if alert.exists {
            alert.buttons.firstMatch.tap()
            XCTAssertTrue(alert.waitForNonExistence(timeout: 10))
        }
        let notification = springboard.otherElements["NotificationShortLookView"].firstMatch
        if notification.exists {
            notification.swipeUp()
            XCTAssertTrue(notification.waitForNonExistence(timeout: 10))
        }
        snapshot(name)
    }

    /// The greeting gets the name a little later than the rest of the home page.
    private func waitForName() {
        let greeting = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Jordan'")).firstMatch
        XCTAssertTrue(greeting.waitForExistence(timeout: 10))
    }

    /// 01 — Welcome / sign-in screen
    func test01_WelcomeScreen() {
        launchApp(loggedIn: false)

        XCTAssertTrue(element("welcomeScreen").waitForExistence(timeout: 5))
        XCTAssertTrue(element("signInButton").waitForExistence(timeout: 3))

        picture("01_WelcomeScreen")
    }

    /// 02 — Home screen with an active competition and a full leaderboard
    func test02_HomeScreen() throws {
        let competitionId = try createCompetitionForScreenshots(name: competitionName)
        try seedCompetitionWithUsers(competitionId: competitionId)
        try seedOwnDays(from: 5)

        launchApp(loggedIn: true, isPro: true)

        XCTAssertTrue(element("heroCompetitionCard", containing: competitionName).waitForExistence(timeout: 15))

        waitForName()
        picture("02_HomeScreen")
    }

    /// 03 — Competition detail view with a full leaderboard
    func test03_CompetitionDetail() throws {
        let competitionId = try createCompetitionForScreenshots(name: competitionName)
        try seedCompetitionWithUsers(competitionId: competitionId)
        try seedOwnDays(from: 5)

        launchApp(loggedIn: true, isPro: true)

        openCompetition(named: competitionName)

        picture("03_CompetitionDetail")
    }

    /// 03b — User daily details view showing activity rings for each day of competition
    func test03b_UserDailyDetails() throws {
        let competitionId = try createCompetitionForScreenshots(name: competitionName, daysInPast: 5)
        // Give Alice Chen varied activity per day so the rings look different each day
        try seedCompetitionWithUsers(competitionId: competitionId, dailyDataOverrides: [
            "Alice Chen": [
                // day -5 (oldest): moderate
                ["caloriesBurned": 310, "caloriesGoal": 400, "exerciseTime": 22, "exerciseTimeGoal": 30, "standTime":  9, "standTimeGoal": 12],
                // day -4: strong
                ["caloriesBurned": 420, "caloriesGoal": 400, "exerciseTime": 38, "exerciseTimeGoal": 30, "standTime": 12, "standTimeGoal": 12],
                // day -3: low (rest day)
                ["caloriesBurned": 180, "caloriesGoal": 400, "exerciseTime": 12, "exerciseTimeGoal": 30, "standTime":  7, "standTimeGoal": 12],
                // day -2: strong
                ["caloriesBurned": 390, "caloriesGoal": 400, "exerciseTime": 35, "exerciseTimeGoal": 30, "standTime": 11, "standTimeGoal": 12],
                // day -1: moderate
                ["caloriesBurned": 290, "caloriesGoal": 400, "exerciseTime": 26, "exerciseTimeGoal": 30, "standTime": 10, "standTimeGoal": 12],
                // today: on track
                ["caloriesBurned": 340, "caloriesGoal": 400, "exerciseTime": 27, "exerciseTimeGoal": 30, "standTime": 11, "standTimeGoal": 12],
            ]
        ])
        try seedOwnDays(from: 5)

        launchApp(loggedIn: true)

        openCompetition(named: competitionName)

        tap(element("standingsRow", containing: "Alice Chen"))
        XCTAssertTrue(element("dayRow").waitForExistence(timeout: 10))

        picture("03b_UserDailyDetails")
    }

    /// 04 — The form for a new competition
    func test04_CreateCompetition() throws {
        launchApp(loggedIn: true, isPro: true)

        // The iPad shows the home page around the form
        waitForName()
        tap(element("createCompetitionButton"))
        XCTAssertTrue(element("competitionNameField").waitForExistence(timeout: 5))

        picture("04_CreateCompetition")
    }

    /// 05 — A public competition. The page for getting Pro has a price, which Apple doesn't allow in screenshots.
    func test05_PublicCompetition() throws {
        let name = ScreenshotNames.publicCompetition(Snapshot.deviceLanguage)
        let competitionId = try createPublicCompetition(name: name)
        try seedCompetitionWithUsers(competitionId: competitionId)

        launchApp(loggedIn: true, isPro: true)

        tap(element("publicCompetitionCard", containing: name))
        XCTAssertTrue(element("standingsRow").waitForExistence(timeout: 10))

        picture("05_PublicCompetition")
    }

    /// 06 — Competition end view with confetti (1st place finish)
    func test06_CompetitionEndAlert() throws {
        let competitionId = try createCompetitionForScreenshots(name: competitionName)
        try setCompetitionDates(competitionId: competitionId, start: day(8), end: day(2))
        let seededUserIds = try seedCompetitionWithUsers(competitionId: competitionId)
        try seedOwnDays(from: 8, through: 2)

        // Archive with points for all users so the leaderboard is fully populated.
        // Test user is 1st to trigger confetti, with what ownDays add up to; seeded users are 2nd–5th.
        let seededPoints = [2168, 2035, 1423, 1108]
        let additionalPoints = zip(seededUserIds, seededPoints).map { userId, points in
            (userId: userId, points: points)
        }
        try setCompetitionArchived(competitionId: competitionId,
                                   userPoints: 2228,
                                   additionalUserPoints: additionalPoints)

        launchApp(loggedIn: true, isPro: true)

        // Confetti is already in motion when the results appear
        XCTAssertTrue(element("competitionEndScreen").waitForExistence(timeout: 30))

        picture("06_CompetitionEndAlert")
    }
}
