//
//  AboutHealthDataView.swift
//  FitWithFriends
//
//  Created by Dan O'Connor on 10/29/22.
//

import SwiftUI

/// "My activity looks wrong"
struct AboutHealthDataView: View {
    private struct Step {
        let title: LocalizedStringResource
        let text: LocalizedStringResource?
    }

    // Apple's own names for these screens, in each language. Health moved under Apps in iOS 18.
    private let missingSteps = [
        Step(title: "Open Settings, then Apps, then Health", text: "On this iPhone, not in this app."),
        Step(title: "Tap Data Access & Devices, then Fit with Friends", text: "If it isn't there, open this app once and tap Continue."),
        Step(title: "Turn on everything", text: "Then close this app and open it again."),
    ]

    private let lateSteps = [
        Step(title: "Open Settings, then Apps, then Fit with Friends", text: nil),
        Step(title: "Turn on Background App Refresh", text: "Low Power Mode turns it off."),
    ]

    var body: some View {
        FWFPage {
            FWFPageTitle(title: "My activity looks wrong")
                .accessibilityIdentifier("aboutHealthDataScreen")
            Text("Your points come from Apple Health. Two switches decide what we can read.")
                .fwfFont(.body)
                .foregroundStyle(Color("InkSoft"))
                .fixedSize(horizontal: false, vertical: true)

            FWFSectionHeader("Points are missing")
            stepList(missingSteps)
            FWFSectionHeader("Points only move when I open the app")
            stepList(lateSteps)
        }
    }

    private func stepList(_ steps: [Step]) -> some View {
        FWFGroup(dividerInset: 64) {
            ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                HStack(alignment: .top, spacing: 14) {
                    StepNumber(number: index + 1)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(step.title)
                            .fwfFont(.body, weight: .semibold)
                            .foregroundStyle(Color("Ink"))
                        if let text = step.text {
                            Text(text)
                                .fwfFont(.detail)
                                .foregroundStyle(Color("InkSoft"))
                        }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 14)
                .accessibilityElement(children: .combine)
            }
        }
    }
}

private struct StepNumber: View {
    let number: Int
    @ScaledMetric(relativeTo: .body) private var size: CGFloat = 30

    var body: some View {
        Text(verbatim: "\(number)")
            .font(.system(size: size * 0.5, weight: .bold, design: .rounded))
            .foregroundStyle(Color("Brand"))
            .frame(width: size, height: size)
            .background(Circle().fill(Color("BrandSoft")))
    }
}

#Preview {
    AboutHealthDataView()
}
