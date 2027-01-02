//
//  WatchScreenshotTests.swift
//  FitWithFriends Watch App UITests
//
//  Takes the App Store pictures of the watch app, which fastlane's snapshot can't do.
//  Run via: bundle exec fastlane watch_screenshots language:ja
//

import XCTest

final class WatchScreenshotTests: WatchUITestBase {
    /// The App Store's name for the language, such as "es-MX".
    private let language = ProcessInfo.processInfo.environment["WATCH_SCREENSHOT_LANGUAGE"] ?? "en-US"
    private let folder = ProcessInfo.processInfo.environment["WATCH_SCREENSHOT_FOLDER"]

    override func setUpWithError() throws {
        try XCTSkipIf(folder == nil, "Only fastlane takes these pictures")
        try super.setUpWithError()
    }

    override func setupApp(_ app: XCUIApplication) {
        app.launchArguments += ["-AppleLanguages", "(\(language))", "-AppleLocale", language.replacingOccurrences(of: "-", with: "_")]
    }

    /// 01 to 03 — A competition, its standings and the user's own day
    func test01_Race() throws {
        try seedDays([day(520, 42, 12), day(480, 40, 12), day(500, 44, 12), day(390, 36, 9)])
        let name = ScreenshotNames.competition(language)
        try seedFriends(in: createCompetition(name: name, from: -3, to: 4))

        launchApp()
        XCTAssertTrue(competitionCard(named: name).waitForExistence(timeout: 30))
        try picture("01_Race")

        competitionCard(named: name).tap()
        let ownRow = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'userRow_Jordan'")).firstMatch
        XCTAssertTrue(ownRow.waitForExistence(timeout: 10))
        try picture("02_Standings")

        ownRow.tap()
        XCTAssertTrue(element("watchPersonView").waitForExistence(timeout: 15))
        try picture("03_YourDay")
    }

    /// 04 — A competition that hasn't started
    func test04_Upcoming() throws {
        let name = ScreenshotNames.publicCompetition(language)
        try seedFriends(in: createCompetition(name: name, from: 2, to: 9))

        launchApp()
        XCTAssertTrue(competitionCard(named: name).waitForExistence(timeout: 30))
        try picture("04_Upcoming")
    }

    /// 05 — The podium, with the user in first place
    func test05_Won() throws {
        let name = ScreenshotNames.competition(language)
        let competitionId = try createCompetition(name: name, from: -12, to: -3)
        let friends = try seedFriends(in: competitionId)
        let points = [["userId": try XCTUnwrap(userId), "points": 4115]] + zip(friends, [4060, 3690, 2875, 900]).map { ["userId": $0, "points": $1] }
        try post("testHelpers/setCompetitionArchived", ["competitionId": competitionId, "userFinalPoints": points])

        launchApp()
        XCTAssertTrue(competitionCard(named: name).waitForExistence(timeout: 30))
        try picture("05_Won")
    }

    // MARK: - Helpers

    private func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any)[identifier].firstMatch
    }

    private func picture(_ name: String) throws {
        // The rings fill up and pages slide in
        Thread.sleep(forTimeInterval: 2.5)
        let folder = URL(fileURLWithPath: try XCTUnwrap(folder))
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try XCUIScreen.main.screenshot().pngRepresentation.write(to: folder.appendingPathComponent("Watch-\(name).png"))
    }

    private func post(_ path: String, _ body: [String: Any]) throws {
        let (_, response) = try makeAuthenticatedRequest(method: "POST", path: path, body: body)
        XCTAssertEqual(response.statusCode, 200, "\(path) failed")
    }

    /// - Parameters:
    ///   - start: Days from now, like `end`.
    private func createCompetition(name: String, from start: Int, to end: Int) throws -> String {
        let competitionId = try createTestCompetition(name: name)
        let formatter = ISO8601DateFormatter()
        try post("testHelpers/setCompetitionDates", [
            "competitionId": competitionId,
            "startDate": formatter.string(from: date(start)),
            "endDate": formatter.string(from: date(end))
        ])
        return competitionId
    }

    private func date(_ daysFromNow: Int) -> Date {
        Date(timeIntervalSinceNow: Double(daysFromNow) * 24 * 60 * 60)
    }

    private func day(_ calories: Int, _ exercise: Int, _ stand: Int) -> [String: Any] {
        ["caloriesBurned": calories, "caloriesGoal": 400,
         "exerciseTime": exercise, "exerciseTimeGoal": 30,
         "standTime": stand, "standTimeGoal": 12]
    }

    /// The user's own activity, ending today.
    private func seedDays(_ days: [[String: Any]]) throws {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withFullDate]
        formatter.timeZone = .current
        try post("activityData/dailySummary", ["values": days.enumerated().map { index, day in
            var day = day
            day["date"] = formatter.string(from: date(index + 1 - days.count))
            day["activeCaloriesBurned"] = day.removeValue(forKey: "caloriesBurned")
            day["activeCaloriesGoal"] = day.removeValue(forKey: "caloriesGoal")
            return day
        }])
    }

    /// Four friends with a few days of activity, starting with today.
    /// - Returns: Their user ids.
    @discardableResult
    private func seedFriends(in competitionId: String) throws -> [String] {
        let friends: [(String, String, [[String: Any]])] = [
            ("Alice", "Chen", [day(620, 52, 12), day(560, 44, 12), day(480, 41, 12), day(430, 36, 9)]),
            ("Marcus", "Johnson", [day(540, 47, 12), day(520, 41, 11), day(450, 38, 12), day(380, 32, 9)]),
            ("Sarah", "Kim", [day(330, 27, 11), day(300, 29, 10), day(290, 18, 10), day(200, 12, 8)]),
            ("James", "Park", [day(220, 20, 9), day(260, 14, 9), day(180, 18, 8), day(160, 11, 7)])
        ]
        let users = friends.map { firstName, lastName, days in
            days[0].merging(["firstName": firstName, "lastName": lastName, "dailyData": days]) { _, new in new }
        }
        let (data, response) = try makeAuthenticatedRequest(method: "POST", path: "testHelpers/seedCompetitionUsers",
                                                            body: ["competitionId": competitionId, "users": users])
        XCTAssertEqual(response.statusCode, 200, "Failed to seed competition users")
        let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        return try XCTUnwrap(json?["userIds"] as? [String])
    }
}
