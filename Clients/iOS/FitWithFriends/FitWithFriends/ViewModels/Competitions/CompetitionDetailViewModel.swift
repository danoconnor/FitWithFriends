//
//  CompetitionDetailViewModel.swift
//  FitWithFriends
//
//  Created by Dan O'Connor on 3/5/22.
//

import Foundation

@MainActor
final class CompetitionDetailViewModel: ObservableObject {
    /// Set to present the share sheet.
    @Published var shareContent: ShareContent?

    private let authenticationManager: IAuthenticationManager
    private let competitionManager: ICompetitionManager
    private let serverEnvironmentManager: IServerEnvironmentManager

    init(authenticationManager: IAuthenticationManager,
         competitionManager: ICompetitionManager,
         serverEnvironmentManager: IServerEnvironmentManager) {
        self.authenticationManager = authenticationManager
        self.competitionManager = competitionManager
        self.serverEnvironmentManager = serverEnvironmentManager
    }

    /// Shares the results of a finished competition, or an invite to one that isn't over yet.
    /// Anyone in a competition can share its results. Only its creator can invite people, since
    /// the server gives the invite token to nobody else.
    func share(_ competitionOverview: CompetitionOverview, displayScale: CGFloat) async {
        if competitionOverview.bucket == .completed {
            let result = CompetitionResult(competition: competitionOverview,
                                           userId: authenticationManager.loggedInUserId)
            shareContent = result.shareContent(displayScale: displayScale)
        } else {
            await shareInvite(to: competitionOverview.competitionId)
        }
    }

    private func shareInvite(to competitionId: UUID) async {
        do {
            let adminDetail = try await competitionManager.getCompetitionAdminDetail(for: competitionId)
            let url = JoinCompetitionProtocolData.createWebsiteUrl(
                serverBaseUrl: serverEnvironmentManager.baseUrl,
                competitionId: adminDetail.competitionId,
                competitionToken: adminDetail.competitionAccessToken
            )
            shareContent = ShareContent(items: [url])
        } catch {
            Logger.traceError(message: "Failed to get admin details for \(competitionId)", error: error)
        }
    }
}
