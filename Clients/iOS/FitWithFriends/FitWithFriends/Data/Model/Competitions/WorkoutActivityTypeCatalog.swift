//
//  WorkoutActivityTypeCatalog.swift
//  FitWithFriends
//
//  Curated list of HKWorkoutActivityType values presented to users when configuring
//  a "Tracked Workouts" scoring rule. Values match HealthKit raw ints.
//

import Foundation
import HealthKit

public enum WorkoutActivityTypeCatalog {
    public enum Category: String, CaseIterable, Identifiable {
        case cardio
        case strength
        case outdoor
        case mindBody

        public var id: String { rawValue }

        public var displayName: String {
            switch self {
            case .cardio: return String(localized: "Cardio", comment: "A group of workout types")
            case .strength: return String(localized: "Strength")
            case .outdoor: return String(localized: "Outdoor", comment: "A group of workout types")
            case .mindBody: return String(localized: "Mind & Body", comment: "A group of workout types")
            }
        }
    }

    public struct Entry: Hashable, Identifiable {
        public let rawValue: UInt
        public let displayName: String
        public let category: Category
        public var id: UInt { rawValue }
    }

    /// Small curated list covering the common cases. Users needing an activity not listed here
    /// can leave the filter empty (counts all workouts).
    public static let commonEntries: [Entry] = [
        Entry(rawValue: UInt(HKWorkoutActivityType.running.rawValue),                       displayName: String(localized: "Running"),            category: .cardio),
        Entry(rawValue: UInt(HKWorkoutActivityType.walking.rawValue),                       displayName: String(localized: "Walking"),            category: .cardio),
        Entry(rawValue: UInt(HKWorkoutActivityType.cycling.rawValue),                       displayName: String(localized: "Cycling"),            category: .cardio),
        Entry(rawValue: UInt(HKWorkoutActivityType.swimming.rawValue),                      displayName: String(localized: "Swimming"),           category: .cardio),
        Entry(rawValue: UInt(HKWorkoutActivityType.rowing.rawValue),                        displayName: String(localized: "Rowing"),             category: .cardio),
        Entry(rawValue: UInt(HKWorkoutActivityType.elliptical.rawValue),                    displayName: String(localized: "Elliptical"),         category: .cardio),
        Entry(rawValue: UInt(HKWorkoutActivityType.stairClimbing.rawValue),                 displayName: String(localized: "Stair Climbing"),     category: .cardio),
        Entry(rawValue: UInt(HKWorkoutActivityType.highIntensityIntervalTraining.rawValue), displayName: String(localized: "HIIT"),               category: .cardio),

        Entry(rawValue: UInt(HKWorkoutActivityType.traditionalStrengthTraining.rawValue),   displayName: String(localized: "Strength"),           category: .strength),
        Entry(rawValue: UInt(HKWorkoutActivityType.functionalStrengthTraining.rawValue),    displayName: String(localized: "Functional Strength"), category: .strength),
        Entry(rawValue: UInt(HKWorkoutActivityType.coreTraining.rawValue),                  displayName: String(localized: "Core Training"),      category: .strength),

        Entry(rawValue: UInt(HKWorkoutActivityType.hiking.rawValue),                        displayName: String(localized: "Hiking"),             category: .outdoor),

        Entry(rawValue: UInt(HKWorkoutActivityType.yoga.rawValue),                          displayName: String(localized: "Yoga"),               category: .mindBody),
        Entry(rawValue: UInt(HKWorkoutActivityType.socialDance.rawValue),                   displayName: String(localized: "Dance"),              category: .mindBody),
        Entry(rawValue: UInt(HKWorkoutActivityType.martialArts.rawValue),                   displayName: String(localized: "Martial Arts"),       category: .mindBody),
    ]

    public static func entries(in category: Category) -> [Entry] {
        commonEntries.filter { $0.category == category }
    }

    public static func displayName(for rawValue: UInt) -> String? {
        if let match = commonEntries.first(where: { $0.rawValue == rawValue }) {
            return match.displayName
        }
        if let type = HKWorkoutActivityType(rawValue: rawValue) {
            return type.fallbackDisplayName
        }
        return nil
    }
}

private extension HKWorkoutActivityType {
    var fallbackDisplayName: String {
        return String(localized: "Workout \(Int(rawValue))", comment: "A workout type the app has no name for")
    }
}
