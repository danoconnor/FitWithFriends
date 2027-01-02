//
//  StandingsTests.swift
//  FitWithFriends
//
//  Places, gaps, the race line and a competition's days.
//

import XCTest
@testable import Fit_with_Friends

private func row(_ name: String, _ total: Double, today: Double? = 0, last: String = "Lee") -> UserCompetitionPoints {
    UserCompetitionPoints(userId: "\(name)\(last)", firstName: name, lastName: last, total: total, today: today)
}

private func standings(_ rows: [UserCompetitionPoints], user: String? = "JordanLee", unit: ScoringUnit = .points) -> Standings {
    Standings(results: rows, currentUserId: user, unit: unit)
}

final class StandingsTests: XCTestCase {
    private let five = [row("James", 950, today: 90), row("Sarah", 1220, today: 120), row("Jordan", 1600, today: 267),
                        row("Marcus", 1745, today: 291), row("Alice", 1990, today: 300)]

    func test_placesAndNeighbors() {
        let standings = standings(five)
        XCTAssertEqual(standings.racers.map(\.shortName), ["Alice", "Marcus", "Jordan", "Sarah", "James"])
        XCTAssertEqual(standings.you?.place, 3)
        XCTAssertEqual(standings.nextAbove?.shortName, "Marcus")
        XCTAssertEqual(standings.nextBelow?.shortName, "Sarah")
        XCTAssertEqual(standings.headlineGap?.title, "145 behind Marcus")
        XCTAssertEqual(standings.headlineGap?.changeText, "Gap grew 24 today")
    }

    func test_signedGaps_minusBehindAndPlusAhead() {
        let standings = standings(five)
        XCTAssertEqual(standings.racers.reversed().compactMap { standings.gap(to: $0)?.signedAmount }, ["−650", "−380", "+145", "+390"])
        XCTAssertNil(standings.gap(to: standings.you!))
    }

    func test_leader_looksBack() {
        let standings = standings([row("Jordan", 500, today: 100), row("Alice", 445, today: 120)])
        XCTAssertEqual(standings.headlineGap?.title, "55 ahead of Alice")
        XCTAssertEqual(standings.headlineGap?.changeText, "Lead shrank 20 today")
    }

    func test_passingSomeoneToday() {
        // Jordan started the day 50 behind and is now 50 ahead
        let passed = standings([row("Jordan", 500, today: 200), row("Alice", 450, today: 100)])
        XCTAssertEqual(passed.headlineGap?.changeText, "You passed Alice today")

        // On the first day everyone starts level, so nobody passed anybody
        let firstDay = standings([row("Jordan", 200, today: 200), row("Alice", 100, today: 100)])
        XCTAssertEqual(firstDay.headlineGap?.changeText, "Lead grew 100 today")
    }

    func test_movingUpSeveralPlaces_saysHowMany() {
        // Jordan started the day 6th of 6 and is now 3rd
        let standings = standings([row("Alice", 900, today: 50), row("Marcus", 745, today: 60), row("Jordan", 700, today: 300),
                                   row("Lucas", 684, today: 30), row("Sarah", 600, today: 20), row("James", 500, today: 10)])
        XCTAssertEqual(standings.placesMovedToday, 3)
        XCTAssertEqual(standings.placesMovedText, "Up 3 places today")
        XCTAssertEqual(standings.nextAbove.flatMap { standings.gap(to: $0) }.flatMap { standings.neighborChangeText(for: $0) }, "Gap closed 240 today")
        XCTAssertEqual(standings.nextBelow.flatMap { standings.gap(to: $0) }.flatMap { standings.neighborChangeText(for: $0) }, "Up 3 places today")
    }

    func test_movingDownSeveralPlaces_saysHowMany() {
        // Jordan started the day 2nd. Ann was ahead all along, so the gap to her alone says nothing about the drop.
        let standings = standings([row("Cat", 450, today: 200), row("Ben", 360, today: 100), row("Ann", 320, today: 5),
                                   row("Jordan", 300, today: 0), row("Dee", 100, today: 0)])
        XCTAssertEqual(standings.headlineGap?.changeText, "Gap grew 5 today")
        XCTAssertEqual(standings.placesMovedText, "Down 2 places today")
        XCTAssertEqual(standings.nextAbove.flatMap { standings.gap(to: $0) }.flatMap { standings.neighborChangeText(for: $0) }, "Down 2 places today")
        XCTAssertNil(standings.nextBelow.flatMap { standings.gap(to: $0) }.flatMap { standings.neighborChangeText(for: $0) })
    }

    func test_movingOnePlaceOrNone_readsAsBefore() {
        let passed = standings([row("Jordan", 500, today: 200), row("Alice", 450, today: 100)])
        XCTAssertEqual(passed.placesMovedToday, 1)
        XCTAssertNil(passed.placesMovedText)
        XCTAssertEqual(passed.headlineGap.flatMap { passed.neighborChangeText(for: $0) }, "You passed Alice today")

        XCTAssertEqual(standings(five).placesMovedToday, 0)
        XCTAssertNil(standings(five).placesMovedText)
    }

    func test_placesMoved_unknownOnTheFirstDayOrWithoutTodaysPoints() {
        let firstDay = standings([row("Alice", 300, today: 300), row("Marcus", 200, today: 200), row("Jordan", 100, today: 100)])
        XCTAssertNil(firstDay.placesMovedToday)
        XCTAssertNil(standings([row("Alice", 300, today: nil), row("Marcus", 200, today: 10), row("Jordan", 100, today: 10)]).placesMovedToday)
    }

    func test_placesMoved_tiesThisMorningStayTies() {
        // All three had 100.1 this morning, which shared 1st place. Jordan is 3rd now.
        let spread = standings([row("Alice", 100.1 + 30.3, today: 30.3), row("Marcus", 100.1 + 20.2, today: 20.2), row("Jordan", 100.1 + 0.7, today: 0.7)])
        XCTAssertEqual(spread.placesMovedToday, -2)
        // Level again in the evening: nobody moved
        let level = standings([row("Alice", 100.1 + 0.7, today: 0.7), row("Marcus", 100.1 + 0.7, today: 0.7), row("Jordan", 100.1 + 0.7, today: 0.7)])
        XCTAssertEqual(level.placesMovedToday, 0)
    }

    func test_ties_shareAPlaceAndTheNextOneIsSkipped() {
        let standings = standings([row("Alice", 500), row("Jordan", 400), row("Marcus", 400), row("Sarah", 100)])
        XCTAssertEqual(standings.racers.map(\.place), [1, 2, 2, 4])
        XCTAssertEqual(standings.racers.map(\.isTied), [false, true, true, false])
        XCTAssertEqual(standings.headlineGap?.title, "100 behind Alice")
        XCTAssertEqual(standings.gap(to: standings.racers[2])?.signedAmount, "tied")
    }

    func test_ties_listedByName() {
        let standings = standings([row("Zoe", 400), row("Adam", 400), row("Mia", 400)], user: nil)
        XCTAssertEqual(standings.racers.map(\.shortName), ["Adam", "Mia", "Zoe"])
    }

    func test_scoresThatLookTheSameAreUnderOne() {
        let standings = standings([row("Alice", 400.3), row("Jordan", 400.1)])
        XCTAssertEqual(standings.headlineGap?.title, "Under 1 behind Alice")
        XCTAssertEqual(standings.headlineGap?.signedAmount, "+<1")
    }

    func test_gapMatchesTheRoundedTotals() {
        // 100.6 and 90.4 show as 101 and 90, so the gap has to be 11
        XCTAssertEqual(standings([row("Alice", 100.6), row("Jordan", 90.4)]).headlineGap?.amount, "11")
    }

    func test_nobodyScored_hasNoGap() {
        let standings = standings([row("Alice", 0), row("Jordan", 0)])
        XCTAssertFalse(standings.hasScores)
        XCTAssertNil(standings.headlineGap)
    }

    func test_sameFirstName_addsTheLastInitial() {
        let standings = standings([row("Alice", 3, last: "Chen"), row("Alice", 2, last: "Park"), row("Jordan", 1)])
        XCTAssertEqual(standings.racers.map(\.shortName), ["Alice C.", "Alice P.", "Jordan"])
    }

    func test_unitsInGaps() {
        XCTAssertEqual(standings([row("Alice", 52), row("Jordan", 35)], unit: .minutes).headlineGap?.title, "17 min behind Alice")
        XCTAssertEqual(standings([row("Alice", 32_000), row("Jordan", 19_700)], unit: .steps).headlineGap?.signedAmount, "+12.3K")
    }

    func test_ordinal() {
        XCTAssertEqual([1, 2, 3, 4, 11, 12, 13, 21, 22, 23, 101, 111].map(Standings.ordinal),
                       ["1st", "2nd", "3rd", "4th", "11th", "12th", "13th", "21st", "22nd", "23rd", "101st", "111th"])
    }

    func test_initials() {
        XCTAssertEqual(Racer.initials(firstName: " jordan", lastName: "Taylor"), "JT")
        XCTAssertEqual(Racer.initials(firstName: "Cher", lastName: ""), "C")
        XCTAssertEqual(Racer.initials(firstName: "", lastName: ""), "?")
    }

    // MARK: - Face colors

    func test_faces_haveDifferentColorsInSmallGroups() {
        for group in 0..<50 {
            let people = (0..<9).map { row("Person\(group)-\($0)", Double($0)) }
            let racers = standings(people, user: people[0].userId).racers.filter { !$0.isYou }
            XCTAssertEqual(Set(racers.map(\.colorIndex)).count, FriendColors.count)
        }
    }

    func test_faces_keepTheirColorWhenScoresChange() {
        let before = standings(five).racers
        let after = standings(five.reversed().enumerated().map { row($1.firstName, Double($0)) }).racers
        for racer in before {
            XCTAssertEqual(racer.colorIndex, after.first { $0.userId == racer.userId }?.colorIndex)
        }
    }

    func test_faces_useTheirOwnColorWhenItIsFree() {
        XCTAssertEqual(FriendColors.indexes(userIds: ["abc"]), ["abc": FriendColors.preferredIndex(userId: "abc")])
        let crowd = FriendColors.indexes(userIds: (0..<80).map { "user\($0)" })
        XCTAssertEqual(Dictionary(grouping: crowd.values, by: { $0 }).mapValues(\.count), Dictionary(uniqueKeysWithValues: (0..<8).map { ($0, 10) }))
    }

    // MARK: - Race line

    func test_line_smallGroupShowsEveryone() {
        let line = RaceLine(standings: standings(five))
        XCTAssertEqual(line.faces.map(\.name), ["James", "Sarah", "You", "Marcus", "Alice"])
        XCTAssertEqual(line.faces.map(\.gap), ["−650", "−380", nil, "+145", "+390"])
        XCTAssertEqual(line.markers.first?.fraction, 0)
        XCTAssertEqual(line.markers.last?.fraction, 1)
        XCTAssertEqual(line.spokenDescription,
                       "You're 3rd of 5, 390 behind Alice, 145 behind Marcus, 380 ahead of Sarah, and 650 ahead of James.")
    }

    func test_line_bigGroupShowsNeighborsAndFirstPlace() {
        let crowd = (0..<23).map { row("Person\($0)", Double(100 + $0 * 50)) }
        let line = RaceLine(standings: standings(crowd + [row("Jordan", 660)]))
        XCTAssertEqual(line.faces.map(\.name), ["Person11", "You", "Person12", "Person22"])
        XCTAssertEqual(line.dots.count, 20)
    }

    func test_line_switchesToDotsAtEight() {
        let seven = (0..<6).map { row("Person\($0)", Double($0)) } + [row("Jordan", 9)]
        XCTAssertTrue(RaceLine(standings: standings(seven)).dots.isEmpty)
        XCTAssertFalse(RaceLine(standings: standings(seven + [row("Kim", 20)])).dots.isEmpty)
    }

    func test_line_bigGroup_firstAndLastPlace() {
        let crowd = (0..<9).map { row("Person\($0)", Double(100 + $0 * 50)) }
        XCTAssertEqual(RaceLine(standings: standings(crowd + [row("Jordan", 900)])).faces.map(\.name), ["Person8", "You"])
        XCTAssertEqual(RaceLine(standings: standings(crowd + [row("Jordan", 1)])).faces.map(\.name), ["You", "Person0", "Person8"])
    }

    func test_line_compactShowsOnlyTheRival() {
        XCTAssertEqual(RaceLine(standings: standings(five), detail: .compact).faces.map(\.name), ["You", "Marcus"])
    }

    func test_line_everyoneLevelStartsAtTheLeft() {
        let line = RaceLine(standings: standings([row("Alice", 0), row("Jordan", 0)]))
        XCTAssertEqual(line.markers.map(\.fraction), [0, 0])
        XCTAssertEqual(line.markers.map(\.gap), [nil, nil])
    }

    func test_line_everyoneTiedForFirstIsAtTheRight() {
        let line = RaceLine(standings: standings([row("Alice", 276), row("Jordan", 276), row("Jo", 276)]))
        XCTAssertEqual(line.markers.map(\.fraction), [1, 1, 1])
        XCTAssertEqual(line.faces.compactMap(\.gap), ["tied", "tied"])
    }

    func test_placement_longNameDoesNotPushItsNeighborsAway() {
        let widths = RaceLinePlacement.limit(widths: [140, 24, 16], centers: [20, 62, 104], spacing: 5, minimum: 52, in: -6...319)
        XCTAssertEqual(widths, [52, 24, 16])
        // With room around it, a name keeps its full width
        XCTAssertEqual(RaceLinePlacement.limit(widths: [24, 140], centers: [20, 290], spacing: 5, minimum: 52, in: -6...319), [24, 140])
    }

    func test_placement_keepsFacesApartAndInside() {
        let spread = RaceLinePlacement.spread([0, 2, 50, 99, 100], gaps: [20, 20, 20, 20], in: 0...100)
        for (left, right) in zip(spread, spread.dropFirst()) { XCTAssertGreaterThanOrEqual(right - left, 20 - 0.001) }
        XCTAssertGreaterThanOrEqual(spread.first!, 0)
        XCTAssertLessThanOrEqual(spread.last!, 100)
        XCTAssertEqual(spread[2], 50, accuracy: 0.001, "One that has room stays where it is")
    }

    func test_placement_notEnoughRoomSharesItEqually() {
        XCTAssertEqual(RaceLinePlacement.spread([0, 0, 0], gaps: [80, 80], in: 0...100), [0, 50, 100])
    }

    func test_placement_shortensOnlyTheLongestNames() {
        XCTAssertEqual(RaceLinePlacement.fit(widths: [20, 100, 30], into: 100), [20, 50, 30])
        XCTAssertEqual(RaceLinePlacement.fit(widths: [20, 30], into: 100), [20, 30])
    }
}

final class CompetitionDaysTests: XCTestCase {
    private var calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York")!
        return calendar
    }()

    private func date(_ month: Int, _ day: Int, _ hour: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour))!
    }

    private func days(_ start: Date, _ end: Date) -> CompetitionDays { CompetitionDays(start: start, end: end, calendar: calendar) }

    func test_theLastDayStillCounts() {
        let days = days(date(12, 16), date(12, 22))
        XCTAssertEqual(days.count, 7)
        XCTAssertEqual(days.left(now: date(12, 21, 23)), 1)
        XCTAssertEqual(days.leftText(now: date(12, 21, 23)), "1 day left")
        XCTAssertEqual(days.leftText(now: date(12, 22, 22)), "Last day")
        XCTAssertEqual(days.end, date(12, 23))
        XCTAssertEqual(days.number(now: date(12, 22, 22)), 7)
    }

    func test_start() {
        let days = days(date(12, 18), date(12, 20))
        XCTAssertEqual(days.startsInText(now: date(12, 15, 9)), "in 3 days")
        XCTAssertEqual(days.startsInText(now: date(12, 17, 23)), "tomorrow")
        XCTAssertEqual(days.startsInText(now: date(12, 18, 1)), "today")
    }

    func test_clocksChanging_doesNotLoseADay() {
        // November 1, 2026 has 25 hours in New York
        XCTAssertEqual(days(date(10, 30), date(11, 3)).count, 5)
        XCTAssertEqual(days(date(10, 30), date(11, 3)).left(now: date(10, 31, 23)), 3)
    }
}

final class CompetitionOrderTests: XCTestCase {
    private func competition(_ name: String, _ start: Double, _ end: Double) -> CompetitionOverview {
        CompetitionOverview(name: name, start: Date(timeIntervalSinceNow: start * 86_400), end: Date(timeIntervalSinceNow: end * 86_400),
                            competitionState: end < 0 ? .archived : .notStartedOrActive)
    }

    func test_soonestToEndFirst_thenSoonestToStart_thenLatestFinished() {
        let sorted = [competition("old", -40, -30), competition("later", 9, 12), competition("long", -2, 20),
                      competition("recent", -9, -3), competition("soon", 3, 9), competition("short", -2, 4)].sorted()
        XCTAssertEqual(sorted.map(\.competitionName), ["short", "long", "soon", "later", "recent", "old"])
    }

    func test_lastDay_isStillActive() {
        let today = Calendar.current.startOfDay(for: Date())
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = .gmt
        // The server sends the last day as midnight UTC of today's date
        let components = Calendar.current.dateComponents([.year, .month, .day], from: today)
        let serverDate = utc.date(from: components)!
        let competition = CompetitionOverview(start: serverDate.addingTimeInterval(-86_400 * 6), end: serverDate)
        XCTAssertEqual(competition.bucket, .active)
        XCTAssertEqual(competition.days.leftText(), "Last day")
    }
}
