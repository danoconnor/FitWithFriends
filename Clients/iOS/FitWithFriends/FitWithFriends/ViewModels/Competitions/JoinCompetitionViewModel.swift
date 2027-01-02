//
//  JoinCompetitionViewModel.swift
//  FitWithFriends
//
//  Created by Dan O'Connor on 2/21/22.
//

import Combine
import Foundation

@MainActor
public class JoinCompetitionViewModel: ObservableObject {
    enum State {
        case loading
        case loaded(CompetitionDescription)
        case failed
    }

    enum MainAction: Equatable {
        case join
        /// Buys Pro, then joins.
        case goProAndJoin
        /// The user is already in it.
        case open
        /// It's over, or the user is in as many as Pro allows.
        case unavailable
    }

    @Published private(set) var state = State.loading
    @Published private(set) var limit: CompetitionLimit?
    @Published private(set) var isAlreadyIn = false
    @Published private(set) var isWorking = false
    @Published private(set) var errorMessage: String?

    private let appProtocolHandler: IAppProtocolHandler
    private let competitionManager: ICompetitionManager
    private let subscriptionManager: ISubscriptionManager
    private let homepageSheetViewModel: HomepageSheetViewModel
    /// The invite, kept here so a newer link can't change what the button joins.
    private let invite: JoinCompetitionProtocolData?

    init(appProtocolHandler: IAppProtocolHandler,
         competitionManager: ICompetitionManager,
         subscriptionManager: ISubscriptionManager,
         homepageSheetViewModel: HomepageSheetViewModel) {
        self.appProtocolHandler = appProtocolHandler
        self.competitionManager = competitionManager
        self.subscriptionManager = subscriptionManager
        self.homepageSheetViewModel = homepageSheetViewModel
        invite = appProtocolHandler.protocolData as? JoinCompetitionProtocolData

        let competitionId = invite?.competitionId
        competitionManager.competitionOverviewsPublisher
            .receive(on: DispatchQueue.main)
            .map { overviews in competitionId.map { overviews[$0] != nil } ?? false }
            .assign(to: &$isAlreadyIn)
        competitionManager.competitionOverviewsPublisher
            .combineLatest(subscriptionManager.isUserProPublisher)
            .receive(on: DispatchQueue.main)
            .map { CompetitionLimit(competitions: Array($0.values), isUserPro: $1) }
            .assign(to: &$limit)
    }

    func load() async {
        guard let invite else {
            state = .failed
            return
        }
        state = .loading
        do {
            state = .loaded(try await competitionManager.getCompetitionDescription(for: invite.competitionId,
                                                                                   competitionToken: invite.competitionToken))
        } catch {
            Logger.traceError(message: "Could not get competition description for \(invite.competitionId)", error: error)
            state = .failed
        }
    }

    // MARK: - What to show

    var description: CompetitionDescription? {
        if case let .loaded(description) = state { return description }
        return nil
    }

    var hasEnded: Bool { description.map { Date() >= $0.days.end } ?? false }

    var mainAction: MainAction {
        if isAlreadyIn { return .open }
        if hasEnded { return .unavailable }
        if let limit { return limit.canUpgrade ? .goProAndJoin : .unavailable }
        return .join
    }

    var inviter: (id: String, initials: String) {
        let name = description?.adminName ?? ""
        let parts = name.split(separator: " ").map(String.init)
        return (description?.adminUserId ?? name,
                Racer.initials(firstName: parts.first ?? "", lastName: parts.count > 1 ? parts.last ?? "" : ""))
    }

    /// The colors of the faces on this page.
    var colorIndexes: [String: Int] {
        FriendColors.indexes(userIds: [inviter.id] + (description?.members ?? []).map(\.userId))
    }

    /// "3 days, starts in 3 days"
    var lengthText: String {
        guard let days = description?.days else { return "" }
        if hasEnded { return "\(days.lengthText), ended" }
        return "\(days.lengthText), \(days.untilStart() > 0 ? "starts \(days.startsInText())" : days.progressText())"
    }

    /// "3 friends are in"
    var membersTitle: String {
        let count = description?.numMembers ?? 0
        return count == 1 ? "1 friend is in" : "\(count) friends are in"
    }

    /// "Alice, Marcus and Sarah", or "Alice, Marcus and 4 others". Nil when the server doesn't say.
    var membersText: String? {
        guard let description, let members = description.members, !members.isEmpty else { return nil }
        let total = max(Int(description.numMembers), members.count)
        let names = members.map(\.firstName)
        if total <= 3, names.count == total { return names.formatted(.list(type: .and).locale(Locale(identifier: "en_GB"))) }
        let shown = Array(names.prefix(2))
        let others = total - shown.count
        return "\(shown.joined(separator: ", ")) and \(others) \(others == 1 ? "other" : "others")"
    }

    /// What the others will see, before the user decides.
    var privacyText: String {
        switch description?.scoringRules?.kind {
        case nil, .rings: return "Everyone in it can see your points and your rings for each day of the competition."
        case .daily, .workouts: return "Everyone in it can see your activity for each day of the competition."
        }
    }

    // MARK: - Actions

    func performMainAction() async {
        guard !isWorking else { return }
        isWorking = true
        errorMessage = nil
        defer { isWorking = false }

        switch mainAction {
        case .join: await join()
        case .goProAndJoin: if await buyPro() { await join() }
        case .open:
            close()
            if let invite { homepageSheetViewModel.open(.competition(invite.competitionId)) }
        case .unavailable: break
        }
    }

    /// Forgets the invite, so it doesn't come back the next time the app starts.
    func close() {
        appProtocolHandler.clearProtocolData()
        homepageSheetViewModel.updateState(sheet: .joinCompetition, state: false)
    }

    private func join() async {
        guard let invite else { return }
        do {
            try await competitionManager.joinCompetition(competitionId: invite.competitionId,
                                                         competitionToken: invite.competitionToken)
            Logger.traceInfo(message: "Successfully joined competition \(invite.competitionId)")
            await competitionManager.refreshCompetitionOverviews()
            close()
        } catch {
            Logger.traceError(message: "Failed to join competition \(invite.competitionId)", error: error)
            if (error as? ErrorWithDetails)?.errorDetails?.fwfErrorCode == .tooManyActiveCompetitions {
                limit = CompetitionLimit(reachedBy: Array(competitionManager.competitionOverviews.values),
                                         isUserPro: subscriptionManager.isUserPro)
            } else {
                errorMessage = "You're not in yet. Check your connection and try again."
            }
        }
    }

    /// - Returns: true when the user now has Pro.
    private func buyPro() async -> Bool {
        do {
            try await subscriptionManager.purchaseProSubscription()
            return subscriptionManager.isUserPro
        } catch SubscriptionError.userCancelled {
            return false
        } catch SubscriptionError.purchasePending {
            errorMessage = "Your purchase is waiting for approval. Pro starts as soon as it's approved."
        } catch {
            Logger.traceError(message: "Pro purchase failed", error: error)
            errorMessage = "The purchase didn't go through. Try again."
        }
        return false
    }
}
