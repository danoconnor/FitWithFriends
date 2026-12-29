//
//  WorkoutSampleDTO.swift
//  FitWithFriends
//
//  Created by Dan O'Connor on 4/6/24.
//

import Foundation
import HealthKit

public struct WorkoutSampleDTO {
    public let startDate: Date
    public let duration: TimeInterval
    public let caloriesBurned: Double
    public let activityType: HKWorkoutActivityType
    public let distance: Double?
    public let unit: Unit

    public init(workout: HKWorkout) {
        startDate = workout.startDate
        caloriesBurned = round(workout.statistics(for: HKQuantityType(.activeEnergyBurned))?.sumQuantity()?.doubleValue(for: .largeCalorie()) ?? 0)
        duration = round(workout.duration)
        activityType = workout.workoutActivityType

        let recorded = WorkoutSampleDTO.recordedDistance(
            activityType: workout.workoutActivityType,
            totalDistance: workout.totalDistance,
            sumForType: { workout.statistics(for: $0)?.sumQuantity() })
        distance = recorded.distance
        unit = recorded.unit
    }

    /// Every kind of distance that Health can attach to a workout
    public static let distanceTypes: [HKQuantityTypeIdentifier] = [
        .distanceWalkingRunning,
        .distanceCycling,
        .distanceSwimming,
        .distanceWheelchair,
        .distanceDownhillSnowSports,
        .distanceCrossCountrySkiing,
        .distancePaddleSports,
        .distanceRowing,
        .distanceSkatingSports
    ]

    /// The distance to report for a workout of any type, in miles.
    ///
    /// The workout's own total wins. Some workouts (e.g. HIIT from other apps) have no total and only
    /// have distance samples attached, so then we add those up. The two are never added together,
    /// because the total already includes the samples.
    ///
    /// Stair workouts without a distance report flights climbed. Any other workout without
    /// a distance reports none.
    public static func recordedDistance(activityType: HKWorkoutActivityType,
                                        totalDistance: HKQuantity?,
                                        sumForType: (HKQuantityType) -> HKQuantity?) -> (distance: Double?, unit: Unit) {
        let totalMiles = totalDistance?.doubleValue(for: .mile()) ?? 0
        if totalMiles > 0 {
            return (totalMiles, .mile)
        }

        let sampleMiles = distanceTypes.reduce(0.0) { miles, type in
            miles + (sumForType(HKQuantityType(type))?.doubleValue(for: .mile()) ?? 0)
        }
        if sampleMiles > 0 {
            return (sampleMiles, .mile)
        }

        switch activityType {
        case .stairs, .stairClimbing:
            return (sumForType(HKQuantityType(.flightsClimbed))?.doubleValue(for: .count()) ?? 0, .count)
        default:
            return (nil, .none)
        }
    }

    /// Initializer for unit tests, not used in production code
    public init(startDate: Date, 
                duration: TimeInterval,
                caloriesBurned: Double,
                activityType: HKWorkoutActivityType,
                distance: Double?,
                unit: Unit) {
        self.startDate = startDate
        self.duration = duration
        self.caloriesBurned = caloriesBurned
        self.activityType = activityType
        self.distance = distance
        self.unit = unit
    }
}
