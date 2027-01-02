//
//  ScoringExplanation.swift
//  FitWithFriends
//
//  The words for how a competition is scored, used by "How scoring works", the create and join
//  screens and the line under a competition's name.
//

import Foundation

struct ScoringExplanation {
    struct Line: Identifiable {
        let id: String
        /// "Move"
        let label: String
        /// "450 of 500 cal"
        var detail: String?
        let value: String
        /// The ring this line is about, for the colored dot.
        var ring: ScoringRing?
    }

    struct Example {
        /// "One day, added up"
        let title: String
        let lines: [Line]
        let totalLabel: String
        let total: String
    }

    struct Rule: Identifiable {
        let icon: String
        let title: String
        let detail: String
        var value: String?
        /// Off and None are quieter than a number.
        var isValueQuiet = true

        var id: String { title }
    }

    /// The headline's two lines.
    let headline: (first: String, second: String)
    let detail: String
    let example: Example
    let rules: [Rule]

    /// - Parameter ownDays: the user's days in this competition, for an example with their own numbers.
    init(rules scoringRules: ScoringRules, unit: ScoringUnit, ownDays: [DailySummary] = []) {
        let daysWithActivity = ownDays.filter { $0.points > 0 }.sorted { $0.date > $1.date }

        switch scoringRules {
        case let .rings(includedRings, minGoals, _):
            let rings = ScoringRing.allCases.filter { includedRings.contains($0) }
            let limit = scoringRules.dailyLimit ?? 0
            headline = ("A point a percent,", "up to \(limit.formatted()) a day.")
            let names = rings.map(\.displayName).formatted(.list(type: .and))
            switch rings.count {
            case ScoringRing.allCases.count: detail = "Every ring counts the same. Passing a goal keeps earning."
            case 1: detail = "Only the \(names) ring counts. Passing the goal keeps earning."
            default: detail = "\(names) count the same. Passing a goal keeps earning."
            }
            example = Self.ringsExample(rings: rings, minGoals: minGoals, limit: limit, days: daysWithActivity)

            let floors = Self.floorTexts(rings: rings, minGoals: minGoals)
            rules = [
                Rule(icon: "figure.run", title: "What counts", detail: names),
                Rule(icon: "scalemass",
                     title: "Goal floor",
                     detail: floors.isEmpty ? "Your own goals are used" : "Goals under \(floors.formatted(.list(type: .and))) are scored as if they were that",
                     value: floors.isEmpty ? "Off" : "On",
                     isValueQuiet: floors.isEmpty),
                Rule(icon: "gauge.with.dots.needle.50percent",
                     title: "Daily limit",
                     detail: "The most a day can earn",
                     value: limit.formatted(),
                     isValueQuiet: false),
            ]
        case let .daily(metric):
            let word = ScoringValueFormatter.longUnitName(unit)
            headline = ("Every \(Self.singular(word)) counts.", "Most \(word) wins.")
            detail = metric == .steps
                ? "Your iPhone and Apple Watch both count, without counting a step twice."
                : "Walking and running both count, from your iPhone and your Apple Watch."
            example = Self.daysExample(days: daysWithActivity, sample: metric == .steps ? [8_120, 6_090, 9_310] : [5_150, 3_060, 8_050], unit: unit)
            rules = [
                Rule(icon: metric == .steps ? "shoeprints.fill" : "figure.walk",
                     title: "What counts",
                     detail: metric == .steps ? "All steps in Apple Health" : "Walking and running in Apple Health"),
                Rule(icon: "gauge.with.dots.needle.50percent", title: "Daily limit", detail: "Big days count in full", value: "None"),
            ]
        case let .workouts(metric, activityTypes):
            let word = ScoringValueFormatter.longUnitName(unit)
            headline = ("Every \(Self.singular(word)) counts.", "Most \(word) wins.")
            switch metric {
            case .duration: detail = "Only time inside a recorded workout is added."
            case .calories: detail = "Only active calories from a recorded workout are added."
            case .distance: detail = "Only distance from a recorded workout is added."
            }
            let sample: [Double]
            switch metric {
            case .duration: sample = [32, 50, 40]
            case .calories: sample = [310, 420, 380]
            case .distance: sample = [5_150, 3_060, 8_050]
            }
            example = Self.daysExample(days: daysWithActivity, sample: sample, unit: unit)
            rules = [
                Rule(icon: "dumbbell",
                     title: "Workouts that count",
                     detail: ScoringRules.workoutTypesText(activityTypes, limit: .max)),
                Rule(icon: "gauge.with.dots.needle.50percent", title: "Daily limit", detail: "Long days count in full", value: "None"),
            ]
        }
    }

    private static func singular(_ word: String) -> String {
        word.hasSuffix("s") ? String(word.dropLast()) : word
    }

    private static func floorTexts(rings: [ScoringRing], minGoals: RingMinGoals?) -> [String] {
        guard let minGoals else { return [] }
        return rings.compactMap { ring in
            minGoals.floor(for: ring).map { "\($0.formatted()) \(ring.unitName)" }
        }
    }

    /// One of the user's own days, or a made-up one.
    private static func ringsExample(rings: [ScoringRing], minGoals: RingMinGoals?, limit: Int, days: [DailySummary]) -> Example {
        let sample = DailySummary(caloriesBurned: 450, caloriesGoal: 500, exerciseTime: 36, exerciseTimeGoal: 30, standTime: 9, standTimeGoal: 12)
        // Today isn't over, so an earlier day makes a better example
        let day = days.first { !Calendar.current.isDateInToday($0.day) } ?? days.first ?? sample

        var total = 0.0
        var lines: [Line] = rings.map { ring in
            let amount = day.amount(for: ring)
            let goal = max(day.goal(for: ring), UInt(max(0, minGoals?.floor(for: ring) ?? 0)))
            let points = goal > 0 ? Double(amount) / Double(goal) * 100 : 0
            total += points
            return Line(id: ring.rawValue,
                        label: ring.displayName,
                        detail: "\(amount.formatted()) of \(goal.formatted()) \(ring.unitName)",
                        value: ScoringValueFormatter.formatCompact(points, unit: .points),
                        ring: ring)
        }
        if total > Double(limit) {
            lines.append(Line(id: "limit", label: "Daily limit", value: limit.formatted()))
            total = Double(limit)
        }
        let isOwnDay = !days.isEmpty
        return Example(title: isOwnDay ? "Your \(day.day.formatted(.dateTime.weekday(.wide))), added up" : "One day, added up",
                       lines: lines,
                       totalLabel: "Points that day",
                       total: ScoringValueFormatter.formatCompact(total, unit: .points))
    }

    /// The user's last three days, or made-up ones.
    private static func daysExample(days: [DailySummary], sample: [Double], unit: ScoringUnit) -> Example {
        let lines: [Line]
        let total: Double
        if days.isEmpty {
            total = sample.reduce(0) { $0 + ScoringValueFormatter.displayValue($1, unit: unit) }
            lines = zip(["Friday", "Saturday", "Sunday"], sample).map { name, value in
                Line(id: name, label: name, value: ScoringValueFormatter.formatCompact(value, unit: unit))
            }
        } else {
            let latest = days.prefix(3)
            total = latest.reduce(0) { $0 + ScoringValueFormatter.displayValue($1.points, unit: unit) }
            lines = latest.map { day in
                Line(id: "\(day.date)", label: day.day.fwfRelativeDay, value: ScoringValueFormatter.formatCompact(day.points, unit: unit))
            }
        }
        let title: String
        switch (days.isEmpty, lines.count) {
        case (true, _): title = "Three days, added up"
        case (false, 1): title = "Your day so far"
        case (false, 2): title = "Your last two days"
        default: title = "Your last three days"
        }
        return Example(title: title,
                       lines: lines,
                       totalLabel: "Added together",
                       total: "\(ScoringValueFormatter.formatDisplayValue(total, unit: unit)) \(ScoringValueFormatter.longUnitName(unit))")
    }
}

// MARK: - Short wording

extension ScoringRules {
    /// The most a day can earn. Nil when there's no limit.
    var dailyLimit: Int? {
        guard case let .rings(includedRings, _, dailyCap) = self else { return nil }
        // The server stops at 200 for each ring that counts
        return dailyCap ?? includedRings.count * 200
    }

    /// "Activity rings", "Steps", "Workout minutes": under a competition's name.
    var shortName: String {
        switch self {
        case .rings: return "Activity rings"
        case .daily(metric: .steps): return "Steps"
        case .daily(metric: .walkingRunningDistance): return "Walking and running"
        case .workouts(metric: .duration, _): return "Workout minutes"
        case .workouts(metric: .calories, _): return "Workout calories"
        case .workouts(metric: .distance, _): return "Workout distance"
        }
    }

    /// "1 point a percent, up to 600 a day": one line for someone deciding whether to join.
    var summary: String {
        switch self {
        case let .rings(includedRings, minGoals, _):
            var text = "1 point a percent, up to \((dailyLimit ?? 0).formatted()) a day"
            if includedRings.count < ScoringRing.allCases.count {
                let names = ScoringRing.allCases.filter { includedRings.contains($0) }.map(\.displayName)
                text = "\(names.formatted(.list(type: .and))) only. " + text
            }
            if let minGoals, !minGoals.isEmpty { text += ", with a goal floor" }
            return text
        case .daily(metric: .steps): return "Every step counts. Highest total wins."
        case .daily(metric: .walkingRunningDistance): return "Distance walked and run. Highest total wins."
        case let .workouts(_, activityTypes): return Self.workoutTypesText(activityTypes, limit: 3)
        }
    }

    /// "Scored by miles walked and run", on a public competition.
    var scoredByText: String {
        let unit = ScoringValueFormatter.longUnitName(ScoringUnit.derive(from: self))
        switch self {
        case .rings: return "Scored by activity rings"
        case .daily(metric: .steps): return "Scored by steps"
        case .daily(metric: .walkingRunningDistance): return "Scored by \(unit) walked and run"
        case .workouts: return "Scored by workout \(unit)"
        }
    }

    /// "Any workout you record", or "Running, Cycling and 2 more"
    static func workoutTypesText(_ activityTypes: [UInt]?, limit: Int) -> String {
        guard let activityTypes, !activityTypes.isEmpty else { return "Any workout you record" }
        let known = Set(WorkoutActivityTypeCatalog.commonEntries.map(\.rawValue))
        let names = activityTypes.filter(known.contains).compactMap { WorkoutActivityTypeCatalog.displayName(for: $0) }
        let shown = Array(names.prefix(limit))
        let others = activityTypes.count - shown.count
        guard !shown.isEmpty else { return others == 1 ? "1 workout type" : "\(others) workout types" }
        return (shown + (others > 0 ? ["\(others) more"] : [])).formatted(.list(type: .and))
    }
}

extension RingMinGoals {
    func floor(for ring: ScoringRing) -> Int? {
        switch ring {
        case .calories: return calories
        case .exercise: return exerciseTime
        case .stand: return standTime
        }
    }
}

extension Date {
    /// "Today", "Yesterday" or "Sun, Dec 13"
    var fwfRelativeDay: String {
        if Calendar.current.isDateInToday(self) { return "Today" }
        if Calendar.current.isDateInYesterday(self) { return "Yesterday" }
        return fwfWeekdayMonthDay
    }
}
