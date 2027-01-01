//
//  CompetitionWireFormatTests.swift
//  FitWithFriends
//
//  Decoding tests pinned to the on-the-wire JSON the backend emits today, plus
//  legacy-server fallbacks (omitted scoringRules / scoringUnit / value).
//

import HealthKit
import XCTest
@testable import Fit_with_Friends

final class CompetitionWireFormatTests: XCTestCase {

    /// Uses the same decoder configuration as the networking layer so dates parse identically
    /// to production responses.
    private func decode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
        return try JSONDecoder.fwfDefaultDecoder.decode(T.self, from: Data(json.utf8))
    }

    // MARK: - CompetitionOverview

    func testCompetitionOverview_decodesNewFields() throws {
        let json = """
        {
            "competitionId": "11111111-1111-1111-1111-111111111111",
            "competitionName": "Steps Challenge",
            "competitionStart": "2026-04-01T00:00:00.000Z",
            "competitionEnd": "2026-04-08T00:00:00.000Z",
            "currentResults": [],
            "competitionState": 1,
            "isPublic": false,
            "isUserAdmin": true,
            "scoringRules": { "kind": "daily", "metric": "steps" },
            "scoringUnit": "steps"
        }
        """
        let overview = try decode(CompetitionOverview.self, json)
        XCTAssertEqual(overview.scoringUnit, .steps)
        guard case let .daily(metric) = overview.scoringRules else {
            return XCTFail("expected .daily rule")
        }
        XCTAssertEqual(metric, .steps)
    }

    func testCompetitionOverview_legacyServer_omitsScoringFields_fallsBackToDefaults() throws {
        // Older server response: no scoringRules, no scoringUnit. Must still decode and
        // give the legacy rings/points behaviour so the leaderboard renders unchanged.
        let json = """
        {
            "competitionId": "22222222-2222-2222-2222-222222222222",
            "competitionName": "Legacy Comp",
            "competitionStart": "2026-04-01T00:00:00.000Z",
            "competitionEnd": "2026-04-08T00:00:00.000Z",
            "currentResults": [],
            "competitionState": 1,
            "isPublic": false,
            "isUserAdmin": false
        }
        """
        let overview = try decode(CompetitionOverview.self, json)
        XCTAssertTrue(overview.scoringRules.isDefault)
        XCTAssertEqual(overview.scoringUnit, .points)
    }

    func testCompetitionOverview_codableRoundTrip_preservesScoringConfig() throws {
        let original = CompetitionOverview(
            id: UUID(),
            name: "Round Trip",
            start: Date(timeIntervalSince1970: 1_700_000_000),
            end: Date(timeIntervalSince1970: 1_700_604_800),
            currentResults: [],
            isUserAdmin: true,
            competitionState: .notStartedOrActive,
            isPublic: true,
            scoringRules: .workouts(metric: .duration, activityTypes: [37]),
            scoringUnit: .minutes
        )
        let data = try JSONEncoder.fwfDefaultEncoder.encode(original)
        let decoded = try JSONDecoder.fwfDefaultDecoder.decode(CompetitionOverview.self, from: data)
        guard case let .workouts(metric, types) = decoded.scoringRules else {
            return XCTFail("expected workouts rule")
        }
        XCTAssertEqual(metric, .duration)
        XCTAssertEqual(types, [37])
        XCTAssertEqual(decoded.scoringUnit, .minutes)
    }

    // MARK: - UserCompetitionDailyDetails

    func testUserCompetitionDailyDetails_legacyServer_defaultsScoringUnitToPoints() throws {
        // Older server omits scoringUnit; iOS must default to .points to keep the rings UI working.
        let json = """
        {
            "userId": "abc",
            "firstName": "A",
            "lastName": "B",
            "competitionId": "33333333-3333-3333-3333-333333333333",
            "dailySummaries": []
        }
        """
        let details = try decode(UserCompetitionDailyDetails.self, json)
        XCTAssertEqual(details.scoringUnit, .points)
    }

    func testUserCompetitionDailyDetails_decodesScoringUnit() throws {
        let json = """
        {
            "userId": "abc",
            "firstName": "A",
            "lastName": "B",
            "competitionId": "44444444-4444-4444-4444-444444444444",
            "dailySummaries": [],
            "scoringUnit": "meters"
        }
        """
        let details = try decode(UserCompetitionDailyDetails.self, json)
        XCTAssertEqual(details.scoringUnit, .meters)
    }

    // MARK: - DailySummary value vs points

    func testDailySummary_prefersValueOverPoints() throws {
        // Server sends both `value` (rule-aware) and `points` (legacy alias). When both are
        // present, iOS should honour `value` so non-rings rules display correct totals.
        let json = """
        {
            "date": "2026-04-15T00:00:00.000Z",
            "caloriesBurned": 0, "caloriesGoal": 0,
            "exerciseTime": 0, "exerciseTimeGoal": 0,
            "standTime": 0, "standTimeGoal": 0,
            "stepCount": 0, "distanceWalkingRunningMeters": 0,
            "value": 8500,
            "points": 999
        }
        """
        let summary = try decode(DailySummary.self, json)
        XCTAssertEqual(summary.points, 8500)
    }

    func testDailySummary_fallsBackToPointsWhenValueMissing() throws {
        // Older server only sends `points`. Decoder should still surface that.
        let json = """
        {
            "date": "2026-04-15T00:00:00.000Z",
            "caloriesBurned": 100, "caloriesGoal": 400,
            "exerciseTime": 10, "exerciseTimeGoal": 30,
            "standTime": 5, "standTimeGoal": 12,
            "points": 75
        }
        """
        let summary = try decode(DailySummary.self, json)
        XCTAssertEqual(summary.points, 75)
        // Legacy payload omits step/distance — defaults apply.
        XCTAssertEqual(summary.stepCount, 0)
        XCTAssertEqual(summary.distanceWalkingRunningMeters, 0)
    }

    func testDailySummary_decodesNewDailyMetricFields() throws {
        let json = """
        {
            "date": "2026-04-15T00:00:00.000Z",
            "caloriesBurned": 0, "caloriesGoal": 0,
            "exerciseTime": 0, "exerciseTimeGoal": 0,
            "standTime": 0, "standTimeGoal": 0,
            "stepCount": 8500,
            "distanceWalkingRunningMeters": 4200,
            "value": 8500
        }
        """
        let summary = try decode(DailySummary.self, json)
        XCTAssertEqual(summary.stepCount, 8500)
        XCTAssertEqual(summary.distanceWalkingRunningMeters, 4200)
    }

    // MARK: - Dates

    /// Device settings that changed our dates before the format had a fixed locale
    private let otherDeviceLocales = [
        "th_TH@calendar=buddhist",
        "ja_JP@calendar=japanese",
        "ar_EG@numbers=arab"
    ]

    /// 2026-12-30T00:30:15.250Z
    private let sampleDate = Date(timeIntervalSince1970: 1_798_590_615.25)

    private func formatterWithoutFixedLocale(deviceLocale: String) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: deviceLocale)
        formatter.dateFormat = DateFormatter.isoFormatter.dateFormat
        return formatter
    }

    private func withDefaultTimeZone(_ identifier: String, _ body: () throws -> Void) rethrows {
        let original = NSTimeZone.default
        defer { NSTimeZone.default = original }
        NSTimeZone.default = TimeZone(identifier: identifier)!
        try body()
    }

    func testDates_ignoreDeviceCalendarAndDigits() {
        XCTAssertEqual(DateFormatter.isoFormatter.locale.identifier, "en_US_POSIX")

        withDefaultTimeZone("America/New_York") {
            let sent = DateFormatter.isoFormatter.string(from: sampleDate)
            XCTAssertEqual(sent, "2026-12-29T19:30:15.250-0500")

            for deviceLocale in otherDeviceLocales {
                XCTAssertNotEqual(formatterWithoutFixedLocale(deviceLocale: deviceLocale).string(from: sampleDate), sent,
                                  "\(deviceLocale) should need the fixed locale")
            }
        }
    }

    /// The server uses the offset to find the day a workout happened for the person
    func testDates_workoutKeepsLocalOffset() throws {
        let workout = Workout(workout: WorkoutSampleDTO(startDate: sampleDate,
                                                        duration: 60,
                                                        caloriesBurned: 10,
                                                        activityType: .running,
                                                        distance: 1,
                                                        unit: .mile))
        let expected = [
            "America/New_York": "2026-12-29T19:30:15.250-0500",
            "Asia/Bangkok": "2026-12-30T07:30:15.250+0700"
        ]
        for (timeZone, startDate) in expected {
            try withDefaultTimeZone(timeZone) {
                let data = try JSONEncoder.fwfDefaultEncoder.encode(workout)
                let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
                XCTAssertEqual(json["startDate"] as? String, startDate)
            }
        }
    }

    /// The sign-in token is stored with this format, so a token saved before the update has to stay readable.
    /// Its date was read from the server and stored with the same device settings.
    func testDates_tokenStoredBeforeFixedLocaleStillDecodes() throws {
        for deviceLocale in otherDeviceLocales {
            let oldFormatter = formatterWithoutFixedLocale(deviceLocale: deviceLocale)
            let readByOldVersion = try XCTUnwrap(oldFormatter.date(from: "2026-12-30T00:30:15.250Z"), deviceLocale)
            let stored = [
                "accessToken": "access",
                "accessTokenExpiry": oldFormatter.string(from: readByOldVersion),
                "refreshToken": "refresh",
                "userId": "user"
            ]

            let token = try JSONDecoder.fwfDefaultDecoder.decode(Token.self, from: JSONEncoder().encode(stored))
            XCTAssertEqual(token.refreshToken, "refresh")
            XCTAssertEqual(token.accessTokenExpiry.timeIntervalSince1970, sampleDate.timeIntervalSince1970, accuracy: 0.01, deviceLocale)
        }
    }

    func testDates_competitionDayIsTheSameInOtherCalendars() throws {
        // Midnight UTC on April 1 2026 becomes midnight in Bangkok on April 1 2026
        let utcMidnight = Date(timeIntervalSince1970: 1_775_001_600)
        for identifier in [Calendar.Identifier.gregorian, .buddhist, .japanese] {
            var deviceCalendar = Calendar(identifier: identifier)
            deviceCalendar.timeZone = try XCTUnwrap(TimeZone(identifier: "Asia/Bangkok"))
            XCTAssertEqual(utcMidnight.convertFromUTCToCurrentTimezone(deviceCalendar: deviceCalendar),
                           utcMidnight.addingTimeInterval(-7 * 60 * 60), "\(identifier)")
        }
    }
}
