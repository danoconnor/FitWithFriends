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
        return compact ? number : "\(number) \(unitName(unit, for: shown))"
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
    static func difference(_ displayDifference: Double, unit: ScoringUnit) -> String {
        let number: String
        if isZero(displayDifference, unit: unit) {
            number = unit == .meters ? "Under \(formatNumber(0.1, unit: unit))" : "Under 1"
        } else {
            number = formatNumber(displayDifference, unit: unit)
        }
        return unit == .points ? number : "\(number) \(unitName(unit, for: displayDifference))"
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

    /// The unit as people read it: "pts", "steps", "cal", "min", "mi" or "km".
    static func unitName(_ unit: ScoringUnit, for displayValue: Double = 2) -> String {
        switch unit {
        case .points: return "pts"
        case .steps: return displayValue == 1 ? "step" : "steps"
        case .kcal: return "cal"
        case .minutes: return "min"
        case .meters: return usesMiles ? "mi" : "km"
        }
    }

    /// The unit in full, for a heading or a sentence: "points", "steps", "calories", "minutes", "miles".
    static func longUnitName(_ unit: ScoringUnit) -> String {
        switch unit {
        case .points: return "points"
        case .steps: return "steps"
        case .kcal: return "calories"
        case .minutes: return "minutes"
        case .meters: return usesMiles ? "miles" : "kilometers"
        }
    }

    private static var usesMiles: Bool { Locale.current.measurementSystem != .metric }

    private static var metersPerDistanceUnit: Double { usesMiles ? 1609.344 : 1000 }

    private static func formatNumber(_ value: Double, unit: ScoringUnit) -> String {
        let digits = unit == .meters ? 1 : 0
        return value.formatted(.number.precision(.fractionLength(digits)))
    }
}
