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
            headline = (String(localized: "A point a percent,", comment: "First line of a headline. Each percent of a ring's goal is worth one point."),
                        String(localized: "up to \(limit.formatted()) a day.", comment: "Second line of a headline: a number of points"))
            let names = rings.map(\.displayName).formatted(.list(type: .and))
            switch rings.count {
            case ScoringRing.allCases.count: detail = String(localized: "Every ring counts the same. Passing a goal keeps earning.")
            case 1: detail = String(localized: "Only the \(names) ring counts. Passing the goal keeps earning.", comment: "The name of one Activity ring: Move, Exercise or Stand")
            default: detail = String(localized: "\(names) count the same. Passing a goal keeps earning.", comment: "The names of two Activity rings: 'Move and Stand'")
            }
            example = Self.ringsExample(rings: rings, minGoals: minGoals, limit: limit, days: daysWithActivity)

            let floors = Self.floorTexts(rings: rings, minGoals: minGoals)
            rules = [
                Rule(icon: "figure.run", title: String(localized: "What counts"), detail: names),
                Rule(icon: "scalemass",
                     title: String(localized: "Goal floor", comment: "A rule: ring goals lower than this are scored as if they were this"),
                     detail: floors.isEmpty
                        ? String(localized: "Your own goals are used")
                        : String(localized: "Goals under \(floors.formatted(.list(type: .and))) are scored as if they were that", comment: "One or more amounts: '300 cal and 20 min'"),
                     value: floors.isEmpty
                        ? String(localized: "Off", comment: "A rule isn't used")
                        : String(localized: "On", comment: "A rule is used"),
                     isValueQuiet: floors.isEmpty),
                Rule(icon: "gauge.with.dots.needle.50percent",
                     title: String(localized: "Daily limit"),
                     detail: String(localized: "The most a day can earn", comment: "Points"),
                     value: limit.formatted(),
                     isValueQuiet: false),
            ]
        case let .daily(metric):
            headline = Self.headline(for: unit)
            detail = metric == .steps
                ? String(localized: "Your iPhone and Apple Watch both count, without counting a step twice.")
                : String(localized: "Walking and running both count, from your iPhone and your Apple Watch.")
            example = Self.daysExample(days: daysWithActivity, sample: metric == .steps ? [8_120, 6_090, 9_310] : [5_150, 3_060, 8_050], unit: unit)
            rules = [
                Rule(icon: metric == .steps ? "shoeprints.fill" : "figure.walk",
                     title: String(localized: "What counts"),
                     detail: metric == .steps
                        ? String(localized: "All steps in Apple Health")
                        : String(localized: "Walking and running in Apple Health")),
                Rule(icon: "gauge.with.dots.needle.50percent",
                     title: String(localized: "Daily limit"),
                     detail: String(localized: "Big days count in full", comment: "Days with a lot of steps. There's no daily limit."),
                     value: String(localized: "None", comment: "There's no daily limit")),
            ]
        case let .workouts(metric, activityTypes):
            headline = Self.headline(for: unit)
            switch metric {
            case .duration: detail = String(localized: "Only time inside a recorded workout is added.")
            case .calories: detail = String(localized: "Only active calories from a recorded workout are added.")
            case .distance: detail = String(localized: "Only distance from a recorded workout is added.")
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
                     title: String(localized: "Workouts that count"),
                     detail: ScoringRules.workoutTypesText(activityTypes, limit: .max)),
                Rule(icon: "gauge.with.dots.needle.50percent",
                     title: String(localized: "Daily limit"),
                     detail: String(localized: "Long days count in full", comment: "Days with long workouts. There's no daily limit."),
                     value: String(localized: "None", comment: "There's no daily limit")),
            ]
        }
    }

    /// "Every step counts. / Most steps wins."
    private static func headline(for unit: ScoringUnit) -> (first: String, second: String) {
        switch unit {
        case .points: return (String(localized: "Every point counts."), String(localized: "Most points wins."))
        case .steps: return (String(localized: "Every step counts."), String(localized: "Most steps wins."))
        case .kcal: return (String(localized: "Every calorie counts."), String(localized: "Most calories wins."))
        case .minutes: return (String(localized: "Every minute counts."), String(localized: "Most minutes wins."))
        case .meters:
            return ScoringValueFormatter.usesMiles
                ? (String(localized: "Every mile counts."), String(localized: "Most miles wins."))
                : (String(localized: "Every kilometer counts."), String(localized: "Most kilometers wins."))
        }
    }

    private static func floorTexts(rings: [ScoringRing], minGoals: RingMinGoals?) -> [String] {
        guard let minGoals else { return [] }
        return rings.compactMap { ring in
            minGoals.floor(for: ring).map { ring.text(for: $0) }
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
                        detail: String(localized: "\(amount.formatted()) of \(ring.text(for: goal))", comment: "An amount out of a goal: '450 of 500 cal'"),
                        value: ScoringValueFormatter.formatCompact(points, unit: .points),
                        ring: ring)
        }
        if total > Double(limit) {
            lines.append(Line(id: "limit", label: String(localized: "Daily limit"), value: limit.formatted()))
            total = Double(limit)
        }
        let isOwnDay = !days.isEmpty
        return Example(title: isOwnDay
                           ? String(localized: "Your \(day.day.formatted(.dateTime.weekday(.wide))), added up", comment: "A weekday: 'Your Tuesday, added up'. Above an example of how points are counted.")
                           : String(localized: "One day, added up", comment: "Above an example of how points are counted"),
                       lines: lines,
                       totalLabel: String(localized: "Points that day"),
                       total: ScoringValueFormatter.formatCompact(total, unit: .points))
    }

    /// The user's last three days, or made-up ones.
    private static func daysExample(days: [DailySummary], sample: [Double], unit: ScoringUnit) -> Example {
        let lines: [Line]
        let total: Double
        if days.isEmpty {
            total = sample.reduce(0) { $0 + ScoringValueFormatter.displayValue($1, unit: unit) }
            let weekdays = Calendar.current.standaloneWeekdaySymbols.map(\.startingWithCapital)
            lines = zip([weekdays[5], weekdays[6], weekdays[0]], sample).map { name, value in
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
        case (true, _): title = String(localized: "Three days, added up", comment: "Above an example of how scores are counted")
        case (false, 1): title = String(localized: "Your day so far")
        case (false, 2): title = String(localized: "Your last two days")
        default: title = String(localized: "Your last three days")
        }
        return Example(title: title,
                       lines: lines,
                       totalLabel: String(localized: "Added together", comment: "Before a total"),
                       total: ScoringValueFormatter.withLongUnit(ScoringValueFormatter.formatDisplayValue(total, unit: unit), unit: unit))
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
        case .rings: return String(localized: "Activity rings")
        case .daily(metric: .steps): return String(localized: "Steps")
        case .daily(metric: .walkingRunningDistance): return String(localized: "Walking and running")
        case .workouts(metric: .duration, _): return String(localized: "Workout minutes")
        case .workouts(metric: .calories, _): return String(localized: "Workout calories")
        case .workouts(metric: .distance, _): return String(localized: "Workout distance")
        }
    }

    /// "1 point a percent, up to 600 a day": one line for someone deciding whether to join.
    var summary: String {
        switch self {
        case let .rings(includedRings, minGoals, _):
            let limit = (dailyLimit ?? 0).formatted()
            var text = minGoals?.isEmpty ?? true
                ? String(localized: "1 point a percent, up to \(limit) a day", comment: "How Activity rings are scored. The number is the most points for one day.")
                : String(localized: "1 point a percent, up to \(limit) a day, with a goal floor", comment: "How Activity rings are scored. The number is the most points for one day.")
            if includedRings.count < ScoringRing.allCases.count {
                let names = ScoringRing.allCases.filter { includedRings.contains($0) }.map(\.displayName)
                let only = String(localized: "\(names.formatted(.list(type: .and))) only.", comment: "Which Activity rings count: 'Move and Stand only.'")
                text = "\(only) \(text)"
            }
            return text
        case .daily(metric: .steps): return String(localized: "Every step counts. Highest total wins.")
        case .daily(metric: .walkingRunningDistance): return String(localized: "Distance walked and run. Highest total wins.")
        case let .workouts(_, activityTypes): return Self.workoutTypesText(activityTypes, limit: 3)
        }
    }

    /// "Scored by miles walked and run", on a public competition.
    var scoredByText: String {
        let unit = ScoringValueFormatter.longUnitName(ScoringUnit.derive(from: self))
        switch self {
        case .rings: return String(localized: "Scored by activity rings")
        case .daily(metric: .steps): return String(localized: "Scored by steps")
        case .daily(metric: .walkingRunningDistance): return String(localized: "Scored by \(unit) walked and run", comment: "miles or kilometers")
        case .workouts: return String(localized: "Scored by workout \(unit)", comment: "minutes, calories, miles or kilometers")
        }
    }

    /// "Any workout you record", or "Running, Cycling and 2 more"
    static func workoutTypesText(_ activityTypes: [UInt]?, limit: Int) -> String {
        guard let activityTypes, !activityTypes.isEmpty else { return String(localized: "Any workout you record") }
        let known = Set(WorkoutActivityTypeCatalog.commonEntries.map(\.rawValue))
        let names = activityTypes.filter(known.contains).compactMap { WorkoutActivityTypeCatalog.displayName(for: $0) }
        let shown = Array(names.prefix(limit))
        let others = activityTypes.count - shown.count
        guard !shown.isEmpty else { return String(localized: "\(others) workout types") }
        return (shown + (others > 0 ? [String(localized: "\(others) more", comment: "At the end of a list: 'Running, Cycling and 2 more'")] : [])).formatted(.list(type: .and))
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
        if Calendar.current.isDateInToday(self) { return String(localized: "Today") }
        if Calendar.current.isDateInYesterday(self) { return String(localized: "Yesterday") }
        return fwfWeekdayMonthDay.startingWithCapital
    }
}
