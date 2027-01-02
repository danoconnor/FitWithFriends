//
//  CompetitionsPagerView.swift
//  FitWithFriends Watch App
//
//  Created by Dan O'Connor on 4/14/26.
//

import SwiftUI

/// One page for each competition, turned with the Digital Crown. Tapping a page opens the standings.
struct CompetitionsPagerView: View {
    let overviews: [CompetitionOverview]
    let currentUserId: String?
    let competitionManager: ICompetitionManager
    var staleTime: String?
    let onRefresh: () async -> Void

    var body: some View {
        TabView {
            ForEach(overviews, id: \.competitionId) { overview in
                let summary = WatchCompetitionSummary(competition: overview, userId: currentUserId)
                NavigationLink {
                    WatchCompetitionDetailView(competition: overview, currentUserId: currentUserId, competitionManager: competitionManager)
                        .refreshable { await onRefresh() }
                } label: {
                    CompetitionCardView(summary: summary, staleTime: staleTime)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .watchBackground(summary.stage == .final ? WatchPalette.result : WatchPalette.race, isPage: true)
            }
        }
        #if os(watchOS)
        .tabViewStyle(.verticalPage)
        #else
        .tabViewStyle(.page)
        #endif
        .accessibilityIdentifier("competitionsPager")
    }
}
