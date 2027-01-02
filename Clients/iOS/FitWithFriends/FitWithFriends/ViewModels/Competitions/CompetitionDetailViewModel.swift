//
//  CompetitionDetailViewModel.swift
//  FitWithFriends
//
//  Backs a competition's own page, from before it starts to its final results.
//

import Combine
import SwiftUI

@MainActor
final class CompetitionDetailViewModel: ObservableObject {
    /// The competition with its latest scores. Keeps the last known one when the competition is
    /// gone, so the page doesn't go blank while it closes.
    @Published private(set) var competition: CompetitionOverview?
    /// The user left the competition, or somebody deleted it.
    @Published private(set) var isGone = false
    /// The user's own days, for the numbers on a finished competition.
    @Published private(set) var ownDays: [DailySummary]?
    /// The page does without the user's numbers then.
    @Published private(set) var failedToLoadOwnDays = false
    @Published private(set) var isLeaving = false
    /// The person being taken out of the competition right now.
    @Published private(set) var removingUserId: String?
    /// Taken out since the last scores came in, which still list them.
    @Published private var removedUserIds: Set<String> = []
    /// Removing somebody didn't work. Separate from the page's own, since it shows on top of another sheet.
    @Published var removalErrorMessage: String?
    /// Set to present the share sheet.
    @Published var shareContent: ShareContent?
    /// Something the user asked for didn't work.
    @Published var errorMessage: String?

    private let authenticationManager: IAuthenticationManager
    private let competitionManager: ICompetitionManager
    private let serverEnvironmentManager: IServerEnvironmentManager
    private var overviewListener: AnyCancellable?

    init(competitionId: UUID,
         authenticationManager: IAuthenticationManager,
         competitionManager: ICompetitionManager,
         serverEnvironmentManager: IServerEnvironmentManager) {
        self.authenticationManager = authenticationManager
        self.competitionManager = competitionManager
        self.serverEnvironmentManager = serverEnvironmentManager
        competition = competitionManager.competitionOverviews[competitionId]
        overviewListener = competitionManager.competitionOverviewsPublisher
            .receive(on: DispatchQueue.main)
            .sink { [weak self] overviews in
                guard let self else { return }
                if let competition = overviews[competitionId] {
                    self.competition = competition
                    self.removedUserIds = []
                    self.isGone = false
                } else {
                    self.isGone = true
                }
            }
    }

    var userId: String? { authenticationManager.loggedInUserId }

    var result: CompetitionResult? { competition.map { CompetitionResult(competition: $0, userId: userId) } }

    /// Only the person who started a competition can invite people to it: the server gives the
    /// invite link to nobody else.
    var canInvite: Bool {
        guard let competition else { return false }
        return competition.isUserAdmin && competition.bucket != .completed
    }

    /// Everyone can share how a finished competition went.
    var canShare: Bool { canInvite || competition?.bucket == .completed }

    /// Nil until the user's days are loaded.
    var resultTexts: [StatText]? {
        guard let competition, let result, let ownDays, let you = result.standings.you else { return nil }
        return DailyStats(summaries: ownDays, dayCount: competition.days.count)
            .resultTexts(rules: competition.scoringRules, unit: competition.scoringUnit, total: you.score, showsTotal: false)
    }

    func loadOwnDays() async {
        guard let competition, let userId else { return }
        failedToLoadOwnDays = false
        do {
            ownDays = try await competitionManager.getUserCompetitionDetails(competitionId: competition.competitionId, userId: userId).dailySummaries
        } catch {
            Logger.traceError(message: "Failed to load the user's days for \(competition.competitionId)", error: error)
            failedToLoadOwnDays = ownDays == nil
        }
    }

    /// Shares the results of a finished competition, or an invite to one that isn't over yet.
    func share(displayScale: CGFloat) async {
        guard let competition, let result else { return }
        if competition.bucket == .completed {
            shareContent = result.shareContent(displayScale: displayScale)
            return
        }

        do {
            let url = try await competitionManager.inviteUrl(for: competition.competitionId, serverBaseUrl: serverEnvironmentManager.baseUrl)
            shareContent = ShareContent(items: [url])
        } catch {
            Logger.traceError(message: "Failed to get admin details for \(competition.competitionId)", error: error)
            errorMessage = String(localized: "We couldn't get the invite link. Check your connection and try again.")
        }
    }

    // MARK: - Removing people

    /// Who the user can take out of the competition: everyone else, if they started it and it isn't over.
    var removablePeople: [Racer] {
        guard let competition, let result, competition.isUserAdmin, competition.bucket != .completed else { return [] }
        return result.standings.racers.filter { !$0.isYou && !removedUserIds.contains($0.userId) }
    }

    /// "2nd · 1,745". Nil before anybody has a place.
    func scoreText(for racer: Racer) -> String? {
        guard let standings = result?.standings, standings.hasScores else { return nil }
        return "\(Standings.ordinal(racer.place)) · \(ScoringValueFormatter.formatCompact(racer.score, unit: standings.unit))"
    }

    /// What happens when somebody is removed. The server makes a new invite link each time, so the
    /// old one can't bring them back.
    var removalWarning: String {
        competition?.isPublic == true
            ? String(localized: "They drop out of the standings. This one is open to anyone, so they can join again.", comment: "About one person who is removed from a competition")
            : String(localized: "They drop out of the standings and can't rejoin. The old invite link stops working, so share a new one with anyone else you're adding.", comment: "About one person who is removed from a competition")
    }

    func remove(_ racer: Racer) async {
        guard let competition, removingUserId == nil else { return }
        removingUserId = racer.userId
        defer { removingUserId = nil }
        do {
            try await competitionManager.removeUserFromCompetition(competitionId: competition.competitionId, targetUser: racer.userId)
        } catch {
            Logger.traceError(message: "Failed to remove a user from competition \(competition.competitionId)", error: error)
            removalErrorMessage = String(localized: "We couldn't remove \(racer.shortName). Check your connection and try again.")
            return
        }
        removedUserIds.insert(racer.userId)
        await competitionManager.refreshCompetitionOverviews()
    }

    // MARK: - Leaving

    /// Deletes the competition for everyone if the user started it, otherwise leaves it.
    func leaveOrDelete() async {
        guard let competition else { return }
        isLeaving = true
        defer { isLeaving = false }
        do {
            if competition.isUserAdmin {
                try await competitionManager.deleteCompetition(competitionId: competition.competitionId)
            } else {
                try await competitionManager.leaveCompetition(competitionId: competition.competitionId)
            }
            isGone = true
        } catch {
            Logger.traceError(message: "Failed to leave or delete competition \(competition.competitionId)", error: error)
            errorMessage = competition.isUserAdmin
                ? String(localized: "We couldn't delete it. Check your connection and try again.")
                : String(localized: "You're still in it. Check your connection and try again.", comment: "Leaving a competition didn't work")
            return
        }
        await competitionManager.refreshCompetitionOverviews()
    }
}

extension ICompetitionManager {
    /// The link that lets someone join. Only the person who started the competition can get it.
    func inviteUrl(for competitionId: UUID, serverBaseUrl: String) async throws -> URL {
        let adminDetail = try await getCompetitionAdminDetail(for: competitionId)
        return JoinCompetitionProtocolData.createWebsiteUrl(serverBaseUrl: serverBaseUrl,
                                                            competitionId: adminDetail.competitionId,
                                                            competitionToken: adminDetail.competitionAccessToken)
    }
}
