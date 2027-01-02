//
//  PermissionPromptView.swift
//  FitWithFriends
//
//  Created by Dan O'Connor on 6/26/22.
//

import HealthKit
import SwiftUI

/// Explains what the app reads before Apple's own Health access screen comes up.
struct PermissionPromptView: View {
    private let viewModel: PermissionPromptViewModel
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    init(homepageSheetViewModel: HomepageSheetViewModel, objectGraph: IObjectGraph) {
        viewModel = PermissionPromptViewModel(healthKitManager: objectGraph.healthKitManager,
                                              homepageSheetViewModel: homepageSheetViewModel)
    }

    private static let sampleRings = ActivitySummaryDTO(date: Date(),
                                                        activeEnergyBurned: 420,
                                                        activeEnergyBurnedGoal: 500,
                                                        appleExerciseTime: 35,
                                                        appleExerciseTimeGoal: 30,
                                                        appleStandHours: 8,
                                                        appleStandHoursGoal: 12).hkActivitySummary

    var body: some View {
        FWFTaskSheet(onClose: { viewModel.dismiss() }) {
            VStack(alignment: dynamicTypeSize.isAccessibilitySize ? .leading : .center, spacing: 12) {
                // Large text needs the room more than the picture does
                if !dynamicTypeSize.isAccessibilitySize {
                    ActivityRingView(activitySummary: Self.sampleRings)
                        .frame(width: 124, height: 124)
                        .padding(.bottom, 12)
                        .accessibilityHidden(true)
                }
                FWFHeadline(first: "Your rings",
                            second: "keep the score.",
                            style: .title,
                            alignment: dynamicTypeSize.isAccessibilitySize ? .leading : .center)
                    .accessibilityIdentifier("healthPromptScreen")
                Text("We read these from Apple Health to count your points.")
                    .fwfFont(.body)
                    .foregroundStyle(Color("InkSoft"))
                    .multilineTextAlignment(dynamicTypeSize.isAccessibilitySize ? .leading : .center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: dynamicTypeSize.isAccessibilitySize ? .leading : .center)
            .padding(.bottom, 8)

            FWFGroup {
                row("Activity rings", detail: "Move, Exercise and Stand", icon: "circle.circle")
                row("Steps and distance", detail: "For step and distance competitions", icon: "shoeprints.fill")
                row("Workouts", detail: "Type, time, distance and calories", icon: "dumbbell")
            }

            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "lock")
                    .fwfScaledFont(size: 15, weight: .semibold)
                    .accessibilityHidden(true)
                Text("People in your competitions see your totals, and public standings are open to everyone in the app. Nothing is shared with advertisers.")
                    .fwfFont(.detail)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(Color("InkSoft"))
            .padding(.horizontal, 4)
        } footer: {
            FWFButton("Continue") { viewModel.requestHealthPermission() }
                .accessibilityIdentifier("healthPromptContinueButton")
            Text("On the next screen, tap Turn On All.")
                .fwfFont(.caption)
                .foregroundStyle(Color("InkSoft"))
                .multilineTextAlignment(.center)
        }
    }

    private func row(_ title: LocalizedStringResource, detail: LocalizedStringResource, icon: String) -> some View {
        FWFRow(String(localized: title), subtitle: String(localized: detail)) { FWFIconTile(icon: icon) }
            .accessibilityElement(children: .combine)
    }
}

#Preview {
    PermissionPromptView(homepageSheetViewModel: HomepageSheetViewModel(appProtocolHandler: MockAppProtocolHandler(),
                                                                        healthKitManager: MockHealthKitManager()),
                         objectGraph: MockObjectGraph())
}
