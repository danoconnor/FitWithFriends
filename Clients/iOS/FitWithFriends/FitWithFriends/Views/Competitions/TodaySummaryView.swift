//
//  TodaySummaryView.swift
//  FitWithFriends
//
//  Created by Dan O'Connor on 1/23/22.
//

import SwiftUI
import HealthKit

/// Today's rings and the numbers behind them.
struct TodaySummaryView: View {
    let activitySummary: ActivitySummary
    let headline: HomepageViewModel.TodayRingsHeadline
    let stripItems: [HomepageViewModel.ActivityStripItem]

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var headlineText: String {
        headline.accent.isEmpty ? headline.prefix : "\(headline.prefix)\n\(headline.accent)"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            FWFAdaptiveStack(spacing: 16, stackedSpacing: 14) {
                ActivityRingView(activitySummary: activitySummary.hkActivitySummary)
                    .frame(width: ringSize, height: ringSize)
                    .accessibilityHidden(true)

                Text(headlineText)
                    .fwfFont(.name)
                    .foregroundStyle(Color("Ink"))
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 12) { numbers }
            } else {
                HStack(alignment: .top, spacing: 6) { numbers }
            }
        }
        .fwfCard(padding: 18)
    }

    private var ringSize: CGFloat { dynamicTypeSize.isAccessibilitySize ? 110 : 66 }

    private var numbers: some View {
        ForEach(stripItems) { item in
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    Circle()
                        .fill(item.color)
                        .frame(width: 8, height: 8)
                    Text(item.label)
                        .fwfFont(.caption, weight: .medium)
                        .foregroundStyle(Color("InkSoft"))
                }
                Text(item.value)
                    .fwfFont(.heading)
                    .monospacedDigit()
                    .foregroundStyle(Color("Ink"))
                if let goalDescription = item.goalDescription {
                    Text(goalDescription)
                        .fwfFont(.caption)
                        .foregroundStyle(Color("InkMute"))
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
        }
    }
}

struct TodaySummaryView_Previews: PreviewProvider {
    private static var activitySummary: ActivitySummary {
        let summaryDTO = ActivitySummaryDTO(date: Date(),
                                            activeEnergyBurned: 420,
                                            activeEnergyBurnedGoal: 500,
                                            appleExerciseTime: 35,
                                            appleExerciseTimeGoal: 30,
                                            appleStandHours: 8,
                                            appleStandHoursGoal: 12)
        return ActivitySummary(activitySummary: summaryDTO)
    }

    static var previews: some View {
        TodaySummaryView(
            activitySummary: activitySummary,
            headline: .init(prefix: "1 ring closed,", accent: "keep pushing.", isCelebration: false),
            stripItems: [
                .init(id: "move", label: "Move", value: "420", goalDescription: "of 500 cal", color: FWFPalette.moveRing),
                .init(id: "exercise", label: "Exercise", value: "35", goalDescription: "of 30 min", color: FWFPalette.exerciseRing),
                .init(id: "stand", label: "Stand", value: "8", goalDescription: "of 12 hr", color: FWFPalette.standRing),
                .init(id: "steps", label: "Steps", value: "6,240", goalDescription: "today", color: Color("InkMute")),
            ]
        )
        .padding(20)
        .background(Color("Bg"))
    }
}
