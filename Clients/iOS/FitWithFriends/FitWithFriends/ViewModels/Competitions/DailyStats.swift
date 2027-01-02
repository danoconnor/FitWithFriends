//
//  DailyStats.swift
//  FitWithFriends
//
//  What one person's days in a competition add up to.
//

import Foundation

struct DailyStats: Equatable {
    /// Days that count so far, including ones without any activity.
    let dayCount: Int
    let total: Double
    let fullRingDays: Int
    let bestMoveStreak: Int
    let bestDay: Date?
    let bestDayScore: Double

    /// - Parameter dayCount: how many of the competition's days have started. Days without any
    ///   activity aren't in the summaries but still count in an average.
    init(summaries: [DailySummary], dayCount: Int) {
        self.dayCount = max(dayCount, summaries.count)
        total = summaries.reduce(0) { $0 + $1.points }
        fullRingDays = summaries.filter(\.closedAllRings).count

        var streak = 0, bestStreak = 0
        var previousDay: Date?
        for summary in summaries.sorted(by: { $0.date < $1.date }) {
            let followsPreviousDay = previousDay.map { Self.isNextDay(summary.date, after: $0) } ?? false
            streak = summary.closedMoveRing ? (followsPreviousDay ? streak + 1 : 1) : 0
            bestStreak = max(bestStreak, streak)
            previousDay = summary.date
        }
        bestMoveStreak = bestStreak

        let best = summaries.max { $0.points < $1.points }
        bestDay = best.flatMap { $0.points > 0 ? $0.day : nil }
        bestDayScore = best?.points ?? 0
    }

    var average: Double { dayCount > 0 ? total / Double(dayCount) : 0 }

    private static func isNextDay(_ day: Date, after previous: Date) -> Bool {
        // The server sends whole days as UTC dates
        (20 * 3600 ... 28 * 3600).contains(day.timeIntervalSince(previous))
    }
}

/// A number with what it means under it: "4 of 6", "days with all rings closed".
struct StatText: Equatable {
    let value: String
    let label: String
}

extension DailyStats {
    private func daysText(_ count: Int) -> String { count == 1 ? "1 day" : "\(count) days" }

    private func bestDayText(unit: ScoringUnit) -> StatText {
        guard let bestDay else { return StatText(value: "–", label: "best day") }
        return StatText(value: ScoringValueFormatter.formatCompact(bestDayScore, unit: unit), label: "best day,\n\(bestDay.fwfWeekdayMonthDay)")
    }

    private var ringDaysText: StatText {
        StatText(value: "\(fullRingDays) of \(dayCount)", label: "days with all\nrings closed")
    }

    private func averageText(unit: ScoringUnit) -> StatText {
        StatText(value: ScoringValueFormatter.formatCompact(average, unit: unit), label: "a day\non average")
    }

    private func totalText(_ total: Double, unit: ScoringUnit) -> StatText {
        StatText(value: ScoringValueFormatter.formatCompact(total, unit: unit), label: ScoringValueFormatter.longUnitName(unit))
    }

    /// The three numbers for a finished competition. Rings only mean something in a rings competition.
    /// - Parameter total: the score in the standings, shown when the podium doesn't already have it.
    func resultTexts(rules: ScoringRules, unit: ScoringUnit, total: Double, showsTotal: Bool) -> [StatText] {
        guard rules.kind == .rings else {
            return [showsTotal ? totalText(total, unit: unit) : StatText(value: daysText(dayCount), label: "in all"),
                    averageText(unit: unit),
                    bestDayText(unit: unit)]
        }
        return [showsTotal ? totalText(total, unit: unit) : ringDaysText,
                showsTotal ? ringDaysText : StatText(value: daysText(bestMoveStreak), label: "longest\nMove streak"),
                bestDayText(unit: unit)]
    }

    /// The three numbers on a person's page.
    func personTexts(rules: ScoringRules, unit: ScoringUnit, total: Double) -> [StatText] {
        [totalText(total, unit: unit),
         averageText(unit: unit),
         rules.kind == .rings ? ringDaysText : bestDayText(unit: unit)]
    }
}

extension DailySummary {
    var closedMoveRing: Bool { caloriesGoal > 0 && caloriesBurned >= caloriesGoal }

    var closedAllRings: Bool {
        closedMoveRing
            && (exerciseTimeGoal == 0 || exerciseTime >= exerciseTimeGoal)
            && (standTimeGoal == 0 || standTime >= standTimeGoal)
    }

    /// The day these numbers are for. The server sends whole days as UTC dates.
    var day: Date { date.convertFromUTCToCurrentTimezone() ?? date }
}
