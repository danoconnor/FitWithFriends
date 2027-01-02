//
//  AboutCompetitionsView.swift
//  FitWithFriends
//
//  Created by Dan O'Connor on 10/29/22.
//

import SwiftUI

/// "How competitions work"
struct AboutCompetitionsView: View {
    private let steps: [(title: LocalizedStringResource, text: LocalizedStringResource)] = [
        ("Start one", "Tap the blue plus on the home screen, pick a name, a length and what counts, then send friends the link."),
        ("Join one", "Open a friend's invite link on this phone and tap Join. No app yet? The same link shows how to get it."),
        ("Score points", "You get 1 point for each percent of each ring. Passing a goal keeps counting, up to 600 points a day."),
        ("When it ends", "Late activity still counts for about a day. Then the results are final and everyone gets a notification."),
    ]

    private var example: ScoringExplanation.Example {
        ScoringExplanation(rules: .default, unit: .points).example
    }

    var body: some View {
        FWFPage {
            FWFPageTitle(title: "How competitions work")
                .accessibilityIdentifier("aboutCompetitionsScreen")
            FWFGroup(dividerInset: 20) {
                ForEach(steps, id: \.title.key) { step in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(step.title)
                            .fwfFont(.body, weight: .semibold)
                            .foregroundStyle(Color("Ink"))
                        Text(step.text)
                            .fwfFont(.detail)
                            .foregroundStyle(Color("InkSoft"))
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 14)
                    .accessibilityElement(children: .combine)
                }
            }
            ScoringExampleCard(example: example)
        }
    }
}

#Preview {
    AboutCompetitionsView()
}
