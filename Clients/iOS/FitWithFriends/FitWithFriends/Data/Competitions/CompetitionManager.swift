//
//  CompetitionManager.swift
//  FitWithFriends
//
//  Created by Dan O'Connor on 12/28/20.
//

import Combine
import Foundation

public class CompetitionManager: ICompetitionManager, ObservableObject {
    private let authenticationManager: IAuthenticationManager
    private let competitionService: ICompetitionService
    private let savedCompetitions: ISavedCompetitionsStore?

    private var loginStateCancellable: AnyCancellable?

    /// Who the saved competitions belong to, until they log out.
    private var savedForUserId: String?

    @Published private(set) var competitionOverviews: [UUID: CompetitionOverview]
    var competitionOverviewsPublisher: Published<[UUID: CompetitionOverview]>.Publisher { $competitionOverviews }

    @Published private(set) var overviewsLoadState: OverviewsLoadState = .loading
    var overviewsLoadStatePublisher: Published<OverviewsLoadState>.Publisher { $overviewsLoadState }

    @Published private(set) var overviewsDate: Date?
    var overviewsDatePublisher: Published<Date?>.Publisher { $overviewsDate }

    @Published private(set) var publicCompetitions: [PublicCompetition] = []
    var publicCompetitionsPublisher: Published<[PublicCompetition]>.Publisher { $publicCompetitions }

    init(authenticationManager: IAuthenticationManager,
         competitionService: ICompetitionService,
         savedCompetitions: ISavedCompetitionsStore? = nil) {
        self.authenticationManager = authenticationManager
        self.competitionService = competitionService
        self.savedCompetitions = savedCompetitions

        competitionOverviews = [:]

        loginStateCancellable = authenticationManager.loginStatePublisher.sink { [weak self] state in
            switch state {
            case .loggedIn:
                // When the user logs in we want to begin fetching the latest state of their competitions
                guard let self = self else { return }
                Task.detached {
                    await self.showSavedCompetitions()
                    await self.refreshCompetitionOverviews()
                    await self.refreshPublicCompetitions()
                }
            case .notLoggedIn:
                self?.clearCompetitions()
            default:
                break
            }
        }
    }

    /// Shows the scores from the last time the app was open while the current ones load.
    private func showSavedCompetitions() async {
        guard let savedCompetitions, let userId = authenticationManager.loggedInUserId else { return }
        let saved = savedCompetitions.load(userId: userId)

        await MainActor.run {
            self.savedForUserId = userId
            guard let saved, self.competitionOverviews.isEmpty, self.overviewsLoadState == .loading,
                  self.authenticationManager.loggedInUserId == userId else { return }
            self.overviewsDate = saved.date
            self.competitionOverviews = Dictionary(saved.overviews.map { ($0.competitionId, $0) }, uniquingKeysWith: { $1 })
        }
    }

    /// Goes back to the state before the first load, so the next person to sign in doesn't see
    /// the last person's competitions, or "no competitions" before theirs have loaded.
    private func clearCompetitions() {
        let clear = { [weak self] in
            guard let self else { return }
            self.competitionOverviews = [:]
            self.publicCompetitions = []
            self.overviewsDate = nil
            self.overviewsLoadState = .loading

            // Not on launch, when nobody has logged in yet and the saved scores are still needed
            if self.savedForUserId != nil {
                self.savedForUserId = nil
                self.savedCompetitions?.clear()
            }
        }

        if Thread.isMainThread {
            clear()
        } else {
            DispatchQueue.main.async(execute: clear)
        }
    }

    func createCompetition(startDate: Date, endDate: Date, competitionName: String, scoringRules: ScoringRules) async throws {
        do {
            try await competitionService.createCompetition(startDate: startDate,
                                                           endDate: endDate,
                                                           competitionName: competitionName,
                                                           scoringRules: scoringRules)

            Logger.traceInfo(message: "Successfully created competition")

            // Fire-and-forget a task to refresh the competition data
            Task.detached {
                await self.refreshCompetitionOverviews()
            }

        } catch {
            Logger.traceError(message: "Failed to create competition", error: error)
            throw error
        }
    }

    func refreshCompetitionOverviews() async {
        guard let loggedInUserId = self.authenticationManager.loggedInUserId else {
            Logger.traceWarning(message: "Tried to refresh competition overviews without a logged in user ID")
            return
        }

        Logger.traceInfo(message: "Starting competition overview refresh")

        await MainActor.run {
            // Retrying after a failure with nothing to show, so go back to showing progress
            if self.overviewsLoadState == .failed, self.competitionOverviews.isEmpty {
                self.overviewsLoadState = .loading
            }
        }

        // Get the competitions that the user is a part of, then fetch the overviews for those competitions
        let competitionIds: [UUID]
        do {
            competitionIds = try await competitionService.getUsersCompetitions(userId: loggedInUserId)
        } catch {
            Logger.traceError(message: "Failed to fetch competitions for user \(loggedInUserId)", error: error)
            await MainActor.run {
                // Ignore the result if the user logged out in the meantime
                guard self.authenticationManager.loggedInUserId == loggedInUserId else { return }
                self.overviewsLoadState = .failed
            }
            return
        }

        let refreshedData = await withTaskGroup(of: (UUID, CompetitionOverview)?.self, returning: [UUID: CompetitionOverview].self) { group in
            for competitionId in competitionIds {
                group.addTask {
                    do {
                        let competitionOverview = try await self.competitionService.getCompetitionOverview(competitionId: competitionId)
                        return (competitionId, competitionOverview)
                    } catch {
                        Logger.traceError(message: "Failed to get competition overview for competition \(competitionId)", error: error)
                        return nil
                    }
                }
            }

            var results = [UUID: CompetitionOverview]()
            for await result in group {
                guard let result = result else { continue }
                results[result.0] = result.1
            }

            return results
        }

        await MainActor.run {
            // Ignore the result if the user logged out in the meantime
            guard self.authenticationManager.loggedInUserId == loggedInUserId else { return }

            // If a competition couldn't be refreshed, keep showing what we last knew about it
            var overviews = refreshedData
            for competitionId in competitionIds where overviews[competitionId] == nil {
                overviews[competitionId] = self.competitionOverviews[competitionId]
            }

            // The user is in some competitions but none of them loaded, which isn't the same
            // as having no competitions
            let allFailed = refreshedData.isEmpty && !competitionIds.isEmpty

            self.competitionOverviews = overviews
            self.overviewsLoadState = allFailed ? .failed : .loaded

            if !allFailed {
                let now = Date()
                self.overviewsDate = now
                self.savedForUserId = loggedInUserId
                self.savedCompetitions?.save(SavedCompetitions(userId: loggedInUserId, date: now, overviews: Array(overviews.values)))
            }
        }

        await refreshPublicCompetitions()
    }

    func joinCompetition(competitionId: UUID, competitionToken: String) async throws {
        try await competitionService.joinCompetition(competitionId: competitionId, competitionToken: competitionToken)
    }

    func leaveCompetition(competitionId: UUID) async throws {
        guard let currentUserId = authenticationManager.loggedInUserId else {
            Logger.traceWarning(message: "Tried to leave competition with no logged in user")
            throw TokenError.notFound
        }

        try await competitionService.removeUserFromCompetition(userId: currentUserId, competitionId: competitionId)
    }

    func removeUserFromCompetition(competitionId: UUID, targetUser: String) async throws {
        try await competitionService.removeUserFromCompetition(userId: targetUser, competitionId: competitionId)
    }

    func getCompetitionDescription(for competitionId: UUID, competitionToken: String) async throws -> CompetitionDescription {
        return try await competitionService.getCompetitionDescription(competitionId: competitionId, competitionToken: competitionToken)
    }

    func getCompetitionAdminDetail(for competitionId: UUID) async throws -> CompetitionAdminDetails {
        return try await competitionService.getCompetitionAdminDetails(competitionId: competitionId)
    }

    func deleteCompetition(competitionId: UUID) async throws {
        return try await competitionService.deleteCompetition(competitionId: competitionId)
    }

    func refreshPublicCompetitions() async {
        Logger.traceInfo(message: "Starting public competitions refresh")

        do {
            let response = try await competitionService.getPublicCompetitions()
            await MainActor.run {
                self.publicCompetitions = response.competitions
            }
        } catch {
            Logger.traceError(message: "Failed to fetch public competitions", error: error)
        }
    }

    func joinPublicCompetition(competitionId: UUID) async throws {
        try await competitionService.joinPublicCompetition(competitionId: competitionId)

        // Refresh both lists so the newly joined competition appears in the user's overviews
        // and the public list reflects the updated membership state
        Task.detached {
            await self.refreshCompetitionOverviews()
            await self.refreshPublicCompetitions()
        }
    }

    func getPublicCompetitionOverview(competitionId: UUID) async throws -> CompetitionOverview {
        return try await competitionService.getPublicCompetitionOverview(competitionId: competitionId)
    }

    func getUserCompetitionDetails(competitionId: UUID, userId: String) async throws -> UserCompetitionDailyDetails {
        return try await competitionService.getUserCompetitionDetails(competitionId: competitionId, userId: userId)
    }

    func markCompetitionNotificationsSeen(competitionId: UUID) async throws {
        try await competitionService.markCompetitionNotificationsSeen(competitionId: competitionId)
    }
}

#if !os(watchOS)
extension CompetitionManager: ActivityUpdateDelegate {
    public func activityDataUpdated() {
        // When we have new activity data in the service, re-fetch the competition data
        // so it is up-to-date
        Task.detached {
            await self.refreshCompetitionOverviews()
        }
    }
}
#endif
