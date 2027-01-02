//
//  ScoringRulesSheet.swift
//  FitWithFriends
//
//  "How scoring works" for one competition, with the user's own days as the example.
//

import SwiftUI

struct ScoringRulesSheet: View {
    let competition: CompetitionOverview
    let competitionManager: ICompetitionManager
    /// Nil for someone who isn't in the competition.
    let userId: String?

    @Environment(\.dismiss) private var dismiss
    @State private var ownDays: [DailySummary] = []

    private var explanation: ScoringExplanation {
        ScoringExplanation(rules: competition.scoringRules, unit: competition.scoringUnit, ownDays: ownDays)
    }

    var body: some View {
        FWFTaskSheet(title: "How scoring works", onClose: { dismiss() }) {
            FWFHeadline(first: .verbatim(explanation.headline.first), second: .verbatim(explanation.headline.second), style: .title)
                .accessibilityIdentifier("scoringRulesSheet")
            Text(explanation.detail)
                .fwfFont(.detail)
                .foregroundStyle(Color("InkSoft"))
                .fixedSize(horizontal: false, vertical: true)

            ScoringExampleCard(example: explanation.example)

            FWFSectionHeader("Rules in this competition")
            FWFGroup(dividerInset: 74) {
                ForEach(explanation.rules) { rule in
                    FWFRow(rule.title, subtitle: rule.detail) {
                        FWFIconTile(icon: rule.icon)
                    } trailing: {
                        if let value = rule.value {
                            Text(value)
                                .fwfFont(.detail, weight: .semibold)
                                .foregroundStyle(rule.isValueQuiet ? Color("InkSoft") : Color("Brand"))
                        }
                    }
                }
            }
        }
        .task {
            guard let userId, competition.standings(for: userId).you != nil else { return }
            // Without them the example uses made-up numbers
            ownDays = (try? await competitionManager.getUserCompetitionDetails(competitionId: competition.competitionId, userId: userId))?.dailySummaries ?? []
        }
    }
}

/// Numbers added up, like "Move 450 of 500 cal  90".
struct ScoringExampleCard: View {
    let example: ScoringExplanation.Example

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(example.title)
                .fwfFont(.detail)
                .foregroundStyle(Color("InkSoft"))
            ForEach(example.lines) { line in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    if let ring = line.ring {
                        Circle()
                            .fill(ring.color)
                            .frame(width: 9, height: 9)
                            .alignmentGuide(.firstTextBaseline) { $0[.bottom] - 1 }
                    }
                    (Text(line.label).fontWeight(.semibold).foregroundStyle(Color("Ink"))
                        + Text(verbatim: line.detail.map { " \($0)" } ?? "").foregroundStyle(Color("InkSoft")))
                        .fwfFont(.detail)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text(line.value)
                        .fwfFont(.body, weight: .semibold)
                        .monospacedDigit()
                }
                .accessibilityElement(children: .combine)
            }
            FWFDivider()
            HStack(alignment: .firstTextBaseline) {
                Text(example.totalLabel).fwfFont(.body, weight: .semibold)
                Spacer(minLength: 8)
                Text(example.total).fwfFont(.heading).monospacedDigit()
            }
            .accessibilityElement(children: .combine)
        }
        .foregroundStyle(Color("Ink"))
        .fwfCard()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("scoringExample")
    }
}

extension ScoringRing {
    var color: Color {
        switch self {
        case .calories: return FWFPalette.moveRing
        case .exercise: return FWFPalette.exerciseRing
        case .stand: return FWFPalette.standRing
        }
    }
}

#Preview {
    ScoringRulesSheet(competition: CompetitionOverview(scoringRules: .rings(includedRings: [.calories, .exercise], minGoals: RingMinGoals(calories: 500), dailyCap: 300)),
                      competitionManager: MockCompetitionManager(),
                      userId: nil)
}
