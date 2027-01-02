//
//  WatchCompetitionSummaryTests.swift
//  FitWithFriends Watch App Tests
//

import XCTest
@testable import FitWithFriends_Watch_App

final class WatchCompetitionSummaryTests: XCTestCase {
    private typealias Score = (name: String, total: Double, today: Double)
    private let five: [Score] = [("Alice", 1990, 332), ("Marcus", 1745, 291), ("Me", 1600, 267), ("Sarah", 1220, 203), ("James", 950, 135)]

    private func summary(_ scores: [Score], startsIn start: Int = -6, endsIn end: Int = 7, rules: ScoringRules = .default,
                         unit: ScoringUnit = .points, state: CompetitionState = .notStartedOrActive) -> WatchCompetitionSummary {
        let calendar = Calendar.current
        // Noon is on the same day in UTC, which the server uses, almost everywhere
        let today = calendar.date(bySettingHour: 12, minute: 0, second: 0, of: Date())!
        let competition = CompetitionOverview(
            start: calendar.date(byAdding: .day, value: start, to: today)!,
            end: calendar.date(byAdding: .day, value: end, to: today)!,
            currentResults: scores.map { UserCompetitionPoints(userId: $0.name, firstName: $0.name, lastName: "X", total: $0.total, today: $0.today) },
            competitionState: state,
            scoringRules: rules,
            scoringUnit: unit)
        return WatchCompetitionSummary(competition: competition, userId: "Me")
    }

    // MARK: - While it's going on

    func test_active_placeGapAndTimeLeft() {
        let summary = summary(five)
        XCTAssertEqual(summary.stage, .active)
        XCTAssertEqual(summary.headline, "3rd")
        XCTAssertEqual(summary.headlineDetail, "of 5")
        XCTAssertEqual(summary.details, ["145 behind Marcus", "7 days left · +267 today"])
    }

    func test_active_lineShowsTheNextPersonAndFirstPlace() {
        XCTAssertEqual(summary(five).line?.faces.map(\.name), ["You", "Marcus", "Alice"])
        XCTAssertEqual(summary(five).line?.faces.map(\.gap), [nil, "+145", "+390"])
        XCTAssertEqual(summary(five).line?.dots.count, 2)
    }

    func test_active_leaderSeesSecondPlace() {
        let summary = summary([("Me", 500, 0), ("Alice", 420, 0), ("Bob", 300, 0)])
        XCTAssertEqual(summary.headline, "1st")
        XCTAssertEqual(summary.details, ["80 ahead of Alice", "7 days left"])
        XCTAssertEqual(summary.line?.faces.map(\.gap), ["−80", nil])
    }

    func test_active_tiesShareAPlace() {
        let summary = summary([("Alice", 500, 0), ("Me", 500, 0), ("Bob", 300, 0)])
        XCTAssertEqual(summary.headline, "1st")
        XCTAssertEqual(summary.details.first, "Tied with Alice")
    }

    func test_active_roundsLikeThePhone() {
        XCTAssertEqual(summary([("Alice", 100.6, 0), ("Me", 90.4, 0)]).details.first, "11 behind Alice")
    }

    func test_active_otherUnitsSayWhatTheyAre() {
        let steps = summary([("Me", 48210, 6240), ("Priya", 46280, 100)], unit: .steps)
        XCTAssertEqual(steps.details, ["1,930 ahead of Priya", "48,210 steps", "7 days left · +6,240 today"])
        let minutes = summary([("Nina", 201, 0), ("Me", 184, 32)], unit: .minutes)
        XCTAssertEqual(minutes.details, ["17 min behind Nina", "184 min", "7 days left · +32 today"])
    }

    func test_smallWatch_keepsTheGapAndTheTimeLeft() {
        let steps = summary([("Me", 48210, 6240), ("Priya", 46280, 100)], unit: .steps)
        XCTAssertEqual(steps.shortDetails(withStaleScores: false), ["1,930 ahead of Priya", "7 days left · +6,240 today"])
        XCTAssertEqual(steps.shortDetails(withStaleScores: true), ["1,930 ahead of Priya"])
    }

    func test_active_distanceIsInMilesOrKilometers() {
        let distance = summary([("Tom", 62_600, 0), ("Me", 58_580, 10_139)], unit: .meters)
        XCTAssertFalse(distance.details.joined().contains("58,580"), "Meters mean nothing to people")
        XCTAssertTrue(distance.details[1].contains(Locale.current.measurementSystem == .metric ? "58.6 km" : "36.4 mi"))
    }

    func test_active_lastDayCounts() {
        XCTAssertEqual(summary(five, endsIn: 0).stage, .active)
        XCTAssertEqual(summary(five, endsIn: 0).details.last, "Last day · +267 today")
    }

    func test_active_nobodyScoredYet() {
        let level = summary([("Me", 0, 0), ("Alice", 0, 0)])
        XCTAssertEqual(level.headline, "All level")
        XCTAssertNil(level.headlineDetail)
        XCTAssertEqual(level.details, ["Nobody has scored yet", "7 days left"])

        let alone = summary([("Me", 0, 0)])
        XCTAssertEqual(alone.headline, "Just you")
        XCTAssertNil(alone.line)
    }

    // MARK: - Before and after

    func test_upcoming() {
        let summary = summary([("Me", 0, 0), ("Alice", 0, 0)], startsIn: 1, endsIn: 4)
        XCTAssertEqual(summary.stage, .upcoming)
        XCTAssertEqual(summary.headline, "Starts tomorrow")
        XCTAssertEqual(summary.details, ["1 day to go", "\(summary.competition.days.rangeText) · 2 friends"])
    }

    func test_ended_notFinal_onlySaysSoFar() {
        for state in [CompetitionState.notStartedOrActive, .processingResults] {
            let summary = summary([("Me", 4115, 0), ("Alice", 4060, 0)], startsIn: -12, endsIn: -1, state: state)
            XCTAssertEqual(summary.stage, .soFar)
            XCTAssertEqual(summary.headline, "In the lead.")
            XCTAssertEqual(summary.details, ["1st of 2 so far", "55 ahead of Alice", "Final in about a day"])
        }
    }

    func test_final_won() {
        let summary = summary([("Me", 4115, 0), ("Alice", 4060, 0)], startsIn: -12, endsIn: -3, state: .archived)
        XCTAssertEqual(summary.stage, .final)
        XCTAssertEqual(summary.headline, "You won.")
        XCTAssertEqual(summary.details, ["55 ahead of Alice"])
        XCTAssertNil(summary.line, "The podium takes its place")
    }

    func test_final_lost() {
        let summary = summary(five.map { ($0.name, $0.name == "Me" ? 1000 : $0.total, 0) }, startsIn: -12, endsIn: -3, state: .archived)
        XCTAssertEqual(summary.headline, "Strong showing.")
        XCTAssertEqual(summary.details, ["4th of 5"])
        XCTAssertEqual(summary.result.podiumEntries.map(\.racer.shortName), ["Alice", "Marcus", "Sarah"])
    }
}
