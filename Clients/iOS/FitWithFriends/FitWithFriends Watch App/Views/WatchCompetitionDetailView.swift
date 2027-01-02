//
//  WatchCompetitionDetailView.swift
//  FitWithFriends Watch App
//
//  Created by Dan O'Connor on 4/14/26.
//

import SwiftUI

/// Everyone in a competition, best first.
struct WatchCompetitionDetailView: View {
    let competition: CompetitionOverview
    let currentUserId: String?
    let competitionManager: ICompetitionManager

    private var standings: Standings { competition.standings(for: currentUserId) }

    var body: some View {
        let standings = standings
        List {
            // Points need no explaining; "48,210" does
            Section {
                ForEach(standings.racers) { racer in
                    NavigationLink {
                        WatchPersonView(competitionId: competition.competitionId, racer: racer, currentUserId: currentUserId, competitionManager: competitionManager)
                    } label: {
                        WatchUserResultRow(racer: racer, unit: standings.unit, showsPlace: standings.hasScores)
                    }
                    .listRowBackground(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(racer.isYou ? FWFPalette.you : WatchPalette.row))
                }
            } header: {
                if standings.unit != .points {
                    Text("In \(ScoringValueFormatter.longUnitName(standings.unit))", comment: "What the scores below are counted in: 'In steps'")
                        .watchFont(15)
                        .foregroundStyle(WatchPalette.secondaryText)
                        .textCase(nil)
                }
            }
        }
        .watchTitle(String(localized: "Standings"))
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("competitionDetailView")
    }
}
