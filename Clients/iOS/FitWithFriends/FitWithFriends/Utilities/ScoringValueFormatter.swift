//
//  ScoringValueFormatter.swift
//  FitWithFriends
//
//  Formats numeric scores for display using the unit the competition's scoring rule expects.
//  Distance ('meters') is localised to miles or kilometres based on the user's locale.
//

import Foundation

public enum ScoringValueFormatter {

    /// Format a value for compact leaderboard display (no unit suffix when space is tight).
    public static func formatCompact(_ value: Double, unit: ScoringUnit) -> String {
        return format(value, unit: unit, compact: true)
    }

    /// Format a value with its unit for detail / descriptive contexts.
    public static func format(_ value: Double, unit: ScoringUnit, compact: Bool = false) -> String {
        let shown = displayValue(value, unit: unit)
        let number = formatNumber(shown, unit: unit)
        return compact ? number : withUnit(number, unit: unit, for: shown)
    }

    /// A number that `displayValue` already converted.
    static func formatDisplayValue(_ value: Double, unit: ScoringUnit) -> String {
        formatNumber(value, unit: unit)
    }

    /// The value as people see it: rounded, with distances in miles or kilometres.
    static func displayValue(_ value: Double, unit: ScoringUnit) -> Double {
        switch unit {
        case .points, .steps, .kcal, .minutes: return value.rounded()
        case .meters: return (value / metersPerDistanceUnit * 10).rounded() / 10
        }
    }

    /// A gap between two display values. Points go without a unit: "145", "17 min", "1,930 steps".
    /// Scores that differ but look the same when rounded are "less than" the smallest step.
    static func difference(_ displayDifference: Double, unit: ScoringUnit, showsUnit: Bool = true) -> String {
        let number: String
        if isZero(displayDifference, unit: unit) {
            number = String(localized: "Under \(formatNumber(unit == .meters ? 0.1 : 1, unit: unit))", comment: "A gap too small to show as a number: 'Under 1'")
        } else {
            number = formatNumber(displayDifference, unit: unit)
        }
        return unit == .points || !showsUnit ? number : withUnit(number, unit: unit, for: displayDifference)
    }

    /// A gap as a bare number that fits under a face: "145", "1,930", "12.3K".
    static func shortDifference(_ displayDifference: Double, unit: ScoringUnit) -> String {
        if isZero(displayDifference, unit: unit) { return unit == .meters ? "<\(formatNumber(0.1, unit: unit))" : "<1" }
        return shortNumber(displayDifference, unit: unit)
    }

    /// A number that fits in a narrow space: "1,930", "12.3K".
    static func shortNumber(_ displayValue: Double, unit: ScoringUnit) -> String {
        guard displayValue >= 10_000 else { return formatNumber(displayValue, unit: unit) }
        return displayValue.formatted(.number.notation(.compactName).precision(.fractionLength(0...1)))
    }

    static func isZero(_ displayDifference: Double, unit: ScoringUnit) -> Bool {
        abs(displayDifference) < (unit == .meters ? 0.05 : 0.5)
    }

    /// A number with its unit as people read it: "145 pts", "1,930 steps", "17 min", "3.2 mi".
    static func withUnit(_ number: String, unit: ScoringUnit, for displayValue: Double = 2) -> String {
        switch unit {
        case .points: return String(localized: "\(number) pts", comment: "Points, shortened")
        case .steps:
            return displayValue == 1
                ? String(localized: "\(number) step", comment: "The number is 1")
                : String(localized: "\(number) steps")
        case .kcal: return String(localized: "\(number) cal", comment: "Kilocalories, shortened")
        case .minutes: return String(localized: "\(number) min", comment: "Minutes, shortened")
        case .meters:
            return usesMiles
                ? String(localized: "\(number) mi", comment: "Miles, shortened")
                : String(localized: "\(number) km")
        }
    }

    /// A number with its unit in full: "145 points", "3.2 miles".
    static func withLongUnit(_ number: String, unit: ScoringUnit) -> String {
        switch unit {
        case .points: return String(localized: "\(number) points")
        case .steps: return String(localized: "\(number) steps")
        case .kcal: return String(localized: "\(number) calories")
        case .minutes: return String(localized: "\(number) minutes")
        case .meters: return usesMiles ? String(localized: "\(number) miles") : String(localized: "\(number) kilometers")
        }
    }

    /// What someone scored today: "+24 today", "+1,930 steps today".
    static func todayText(_ value: Double, unit: ScoringUnit, showsUnit: Bool = true) -> String {
        let amount = format(value, unit: unit, compact: unit == .points || !showsUnit)
        return String(localized: "+\(amount) today", comment: "What someone scored today: '+24 today', '+1,930 steps today'")
    }

    /// The unit on its own, as people read it: "steps", "cal", "min", "mi" or "km".
    static func unitName(_ unit: ScoringUnit) -> String {
        switch unit {
        case .points: return String(localized: "pts", comment: "Points, shortened, without a number")
        case .steps: return longUnitName(unit)
        case .kcal: return String(localized: "cal", comment: "Kilocalories, shortened, without a number")
        case .minutes: return String(localized: "min", comment: "Minutes, shortened, without a number")
        case .meters:
            return usesMiles
                ? String(localized: "mi", comment: "Miles, shortened, without a number")
                : String(localized: "km", comment: "Kilometers, shortened, without a number")
        }
    }

    /// The unit in full and on its own, for under a number: "points", "steps", "calories", "minutes", "miles".
    static func longUnitName(_ unit: ScoringUnit) -> String {
        switch unit {
        case .points: return String(localized: "points", comment: "A unit, under or after a number")
        case .steps: return String(localized: "steps", comment: "A unit, under or after a number")
        case .kcal: return String(localized: "calories", comment: "A unit, under or after a number")
        case .minutes: return String(localized: "minutes", comment: "A unit, under or after a number")
        case .meters:
            return usesMiles
                ? String(localized: "miles", comment: "A unit, under or after a number")
                : String(localized: "kilometers", comment: "A unit, under or after a number")
        }
    }

    /// Distances are in miles rather than kilometres.
    static var usesMiles: Bool { Locale.current.measurementSystem != .metric }

    private static var metersPerDistanceUnit: Double { usesMiles ? 1609.344 : 1000 }

    private static func formatNumber(_ value: Double, unit: ScoringUnit) -> String {
        let digits = unit == .meters ? 1 : 0
        return value.formatted(.number.precision(.fractionLength(digits)))
    }
}
