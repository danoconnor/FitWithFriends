//
//  CompetitionModelsTests.swift
//  FitWithFriends
//
//  What a person's days add up to, how scoring is explained, and the scores kept on the phone.
//

import XCTest
@testable import Fit_with_Friends

private func day(_ daysAgo: Double, move: UInt = 0, exercise: UInt = 0, stand: UInt = 0, points: Double = 0) -> DailySummary {
    // The server sends the person's own calendar day as midnight UTC, whatever the time is here
    let here = Calendar.current.date(byAdding: .day, value: -Int(daysAgo), to: Date())!
    var utc = Calendar(identifier: .gregorian)
    utc.timeZone = .gmt
    let date = utc.date(from: Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: here))!
    return DailySummary(date: date,
                        caloriesBurned: move, caloriesGoal: 400,
                        exerciseTime: exercise, exerciseTimeGoal: 30,
                        standTime: stand, standTimeGoal: 12, points: points)
}

final class DailyStatsTests: XCTestCase {
    func test_countsRingsStreakAndBestDay() {
        let days = [day(1, move: 450, exercise: 30, stand: 12, points: 400),
                    day(2, move: 100),
                    day(3, move: 500, exercise: 10, stand: 5, points: 250),
                    day(4, move: 500, exercise: 35, stand: 12, points: 300)]
        let stats = DailyStats(summaries: days, dayCount: 7)
        XCTAssertEqual(stats.fullRingDays, 2)
        XCTAssertEqual(stats.bestMoveStreak, 2)
        XCTAssertEqual(stats.bestDayScore, 400)
        XCTAssertEqual(stats.bestDay, days[0].day)
        XCTAssertEqual(stats.total, 950)
    }

    func test_streakNeedsDaysInARow() {
        // Two days closed with a day in between that has no data at all
        XCTAssertEqual(DailyStats(summaries: [day(1, move: 500), day(3, move: 500)], dayCount: 3).bestMoveStreak, 1)
    }

    func test_averageCountsDaysWithoutActivity() {
        XCTAssertEqual(DailyStats(summaries: [day(1, points: 300)], dayCount: 3).average, 100)
    }

    func test_noDays() {
        let stats = DailyStats(summaries: [], dayCount: 0)
        XCTAssertEqual(stats.average, 0)
        XCTAssertNil(stats.bestDay)
    }

    func test_ringsAreOnlyMentionedWhenTheyCount() {
        let stats = DailyStats(summaries: [day(1, points: 8_000)], dayCount: 2)
        let texts = stats.resultTexts(rules: .daily(metric: .steps), unit: .steps, total: 8_000, showsTotal: true)
        XCTAssertEqual(texts.map(\.value), ["8,000", "4,000", "8,000"])
        XCTAssertFalse(texts.contains { $0.label.contains("ring") })
    }
}

final class ScoringExplanationTests: XCTestCase {
    func test_defaultRings_sampleDayAddsUp() {
        let explanation = ScoringExplanation(rules: .default, unit: .points)
        XCTAssertEqual(explanation.headline.second, "up to 600 a day.")
        XCTAssertEqual(explanation.example.lines.map(\.value), ["90", "120", "75"])
        XCTAssertEqual(explanation.example.total, "285")
        XCTAssertEqual(explanation.rules.map(\.value), [nil, "Off", "600"])
    }

    func test_ownDay_isUsedWhenThereIsOne() {
        let yesterday = day(1, move: 400, exercise: 30, stand: 6, points: 250)
        let explanation = ScoringExplanation(rules: .default, unit: .points, ownDays: [day(0, move: 10, points: 3), yesterday])
        XCTAssertEqual(explanation.example.lines.map(\.value), ["100", "100", "50"])
        XCTAssertTrue(explanation.example.title.hasPrefix("Your "), explanation.example.title)
    }

    func test_goalFloorAndLimit_areApplied() {
        let rules = ScoringRules.rings(includedRings: [.calories], minGoals: RingMinGoals(calories: 800), dailyCap: 40)
        let explanation = ScoringExplanation(rules: rules, unit: .points, ownDays: [day(1, move: 400, points: 40)])
        XCTAssertEqual(explanation.example.lines.first?.detail, "400 of 800 cal")
        XCTAssertEqual(explanation.example.lines.map(\.value), ["50", "40"])
        XCTAssertEqual(explanation.example.total, "40")
    }

    func test_oneOrTwoRings_haveALowerLimit() {
        XCTAssertEqual(ScoringRules.rings(includedRings: [.calories], minGoals: nil, dailyCap: nil).dailyLimit, 200)
        XCTAssertEqual(ScoringRules.rings(includedRings: [.calories, .stand], minGoals: nil, dailyCap: nil).dailyLimit, 400)
        XCTAssertEqual(ScoringRules.default.summary, "1 point a percent, up to 600 a day")
        XCTAssertNil(ScoringRules.daily(metric: .steps).dailyLimit)
    }
}

@MainActor
final class PersonViewModelTests: XCTestCase {
    private func makeViewModel(userId: String) -> PersonViewModel {
        let competitionManager = MockCompetitionManager()
        let competition = CompetitionOverview(
            start: Date(timeIntervalSinceNow: -86_400 * 3), end: Date(timeIntervalSinceNow: 86_400 * 3),
            currentResults: [UserCompetitionPoints(userId: "me", firstName: "Jordan", lastName: "Taylor", total: 100, today: 10),
                             UserCompetitionPoints(userId: "alice", firstName: "Alice", lastName: "Chen", total: 490, today: 20)])
        competitionManager.return_competitionOverviews = [competition.competitionId: competition]
        competitionManager.return_getUserCompetitionDetails = UserCompetitionDailyDetails(
            userId: userId, competitionId: competition.competitionId, dailySummaries: [day(1, move: 420, exercise: 38, stand: 12, points: 332)])
        return PersonViewModel(competitionManager: competitionManager, loggedInUserId: "me",
                               competitionId: competition.competitionId, userId: userId)
    }

    func test_friend_isComparedWithYou() async {
        let viewModel = makeViewModel(userId: "alice")
        XCTAssertEqual(viewModel.placeText, "1st of 2 · 390 ahead of you")
        await viewModel.load()
        XCTAssertEqual(viewModel.loadState, .loaded)
        XCTAssertFalse(viewModel.days.isEmpty)
        XCTAssertNotNil(viewModel.days.first?.yourScore)
        XCTAssertEqual(viewModel.days.compactMap { $0.summary }.count, 1)
    }

    func test_ownPage_hasNoComparison() async {
        let viewModel = makeViewModel(userId: "me")
        XCTAssertTrue(viewModel.isYou)
        XCTAssertEqual(viewModel.placeText, "2nd of 2 · 390 behind Alice")
        await viewModel.load()
        XCTAssertNil(viewModel.days.first?.yourScore)
    }

    func test_dayDetail() async {
        let viewModel = makeViewModel(userId: "alice")
        await viewModel.load()
        let withActivity = viewModel.days.first { $0.summary != nil }
        let without = viewModel.days.first { $0.summary == nil }
        XCTAssertEqual(withActivity.flatMap(viewModel.detail), "420\u{00A0}cal · 38\u{00A0}min · 12\u{00A0}hr")
        XCTAssertEqual(without.flatMap(viewModel.detail), "No activity recorded")
    }
}

final class SavedCompetitionsTests: XCTestCase {
    private var directory: URL!

    override func setUpWithError() throws {
        directory = URL.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: directory)
    }

    func test_savedCompetitions_comeBackForTheSameUserOnly() {
        let store = SavedCompetitionsFile(directory: directory)
        let competition = CompetitionOverview(name: "Ring Rumble",
                                              currentResults: [UserCompetitionPoints(userId: "me", firstName: "Jordan", lastName: "Taylor", total: 12.5, today: 3)],
                                              scoringRules: .daily(metric: .steps))
        store.save(SavedCompetitions(userId: "me", date: Date(timeIntervalSince1970: 1_800_000_000), overviews: [competition]))

        // Loading waits for the save before it
        XCTAssertNil(store.load(userId: "someone_else"))

        // The next time the app starts
        let loaded = SavedCompetitionsFile(directory: directory).load(userId: "me")
        XCTAssertEqual(loaded?.date, Date(timeIntervalSince1970: 1_800_000_000))
        XCTAssertEqual(loaded?.overviews.first?.competitionName, "Ring Rumble")
        XCTAssertEqual(loaded?.overviews.first?.scoringUnit, .steps)
        XCTAssertEqual(loaded?.overviews.first?.currentResults.first?.totalPoints, 12.5)
    }

    func test_clear_andDamagedFile() throws {
        let store = SavedCompetitionsFile(directory: directory)
        store.save(SavedCompetitions(userId: "me", date: Date(), overviews: []))
        store.clear()
        XCTAssertNil(store.load(userId: "me"))

        try Data("not json".utf8).write(to: directory.appending(path: "SavedCompetitions.json"))
        XCTAssertNil(store.load(userId: "me"))
    }
}

final class CompetitionEqualityTests: XCTestCase {
    /// SwiftUI leaves a view alone when its values are equal, so new scores must make a difference.
    func test_newScoresAreNotEqualToOldOnes() {
        let id = UUID(), date = Date()
        func overview(total: Double, today: Double = 10, isAdmin: Bool = false) -> CompetitionOverview {
            CompetitionOverview(id: id, start: date, end: date,
                                currentResults: [UserCompetitionPoints(userId: "a", total: total, today: today)], isUserAdmin: isAdmin)
        }
        XCTAssertEqual(overview(total: 100), overview(total: 100))
        XCTAssertNotEqual(overview(total: 100), overview(total: 110))
        XCTAssertNotEqual(overview(total: 100), overview(total: 100, today: 20))
        XCTAssertNotEqual(overview(total: 100), overview(total: 100, isAdmin: true))
        XCTAssertEqual(overview(total: 100).id, overview(total: 110).id, "It's still the same competition, so its row stays where it is")
    }
}
