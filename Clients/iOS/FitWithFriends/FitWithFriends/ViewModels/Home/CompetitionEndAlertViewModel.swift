//
//  CompetitionEndAlertViewModel.swift
//  FitWithFriends
//

import Combine
import Foundation
import SwiftUI

@MainActor
class CompetitionEndAlertViewModel: ObservableObject {
    /// How long after a competition ends its results are still worth popping up. Older ones
    /// (e.g. on a new phone, which has no record of what was already seen) just stay in the
    /// list of finished competitions.
    static let maxResultAgeInDays = 30

    /// True while the results sheet should be on screen.
    @Published private(set) var isPresentingResults: Bool = false

    /// Every result announced by the current sheet: wins first, then the most recently ended.
    /// More than one is shown as a recap list; a single one goes straight to its podium.
    @Published private(set) var recapCompetitions: [CompetitionOverview] = []

    /// How many unseen results were left out of the recap for being too old.
    @Published private(set) var olderResultsCount: Int = 0

    /// The competition whose podium is showing. `nil` while the recap list is showing.
    @Published private(set) var currentEndCompetition: CompetitionOverview?
    @Published var shouldShowConfetti: Bool = false
    @Published var dailySummaries: [DailySummary] = []
    @Published var isLoadingSummaries: Bool = false

    /// Goes up by one each time the user finishes with their results and nothing else is on
    /// screen, which is when the view asks for an App Store rating. iOS decides whether its
    /// prompt really appears (at most three times a year per user).
    @Published private(set) var ratingRequestCount = 0

    private var latestOverviews: [UUID: CompetitionOverview] = [:]
    private var cancellable: AnyCancellable?
    private var presentationBlockerCancellable: AnyCancellable?
    private let authenticationManager: IAuthenticationManager
    private let competitionManager: ICompetitionManager?
    private let userDefaults: UserDefaults
    private let presentationBlocker: IPresentationBlocker?

    /// Pause between the results sheet closing and the rating request, so the home screen is
    /// back before iOS shows its prompt.
    private let ratingRequestDelay: TimeInterval

    /// True while another screen (e.g. the health access prompt) is up. Results wait until
    /// it's gone, because presenting the results sheet would make SwiftUI dismiss that screen
    /// before the user can use it.
    private(set) var isPresentationBlocked: Bool

    /// True during the confetti lead-in, before the sheet is presented.
    private var isLeadInScheduled = false

    /// True from when the sheet is told to close until SwiftUI reports it's gone. Presenting
    /// again before then gets dropped, or closes the new sheet along with the old one.
    private var isWaitingForDismissal = false

    /// True from when the user closes their results until the sheet is gone. Stays false when a
    /// recap only closes to make room for full standings, since it's coming back.
    private var hasFinishedWithResults = false

    /// Wins that already got their confetti, so coming back to the recap doesn't replay it.
    private var celebratedCompetitionIds = Set<UUID>()

    init(competitionManager: ICompetitionManager,
         authenticationManager: IAuthenticationManager,
         userDefaults: UserDefaults = .standard,
         presentationBlocker: IPresentationBlocker? = nil,
         ratingRequestDelay: TimeInterval = 1) {
        self.authenticationManager = authenticationManager
        self.competitionManager = competitionManager
        self.userDefaults = userDefaults
        self.presentationBlocker = presentationBlocker
        self.ratingRequestDelay = ratingRequestDelay
        // Read synchronously so results that arrive right away can't slip in front of a
        // sheet that was requested at launch (the health access prompt is).
        self.isPresentationBlocked = presentationBlocker?.isBlockingPresentation ?? false

        // Subscribe before the overviews so a blocker change queued on the main thread is
        // handled before overviews queued after it.
        presentationBlockerCancellable = presentationBlocker?.isBlockingPresentationPublisher
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.presentResultsIfNeeded()
            }

        cancellable = competitionManager.competitionOverviewsPublisher
            .receive(on: DispatchQueue.main)
            .sink { [weak self] overviews in
                self?.latestOverviews = overviews
                self?.presentResultsIfNeeded()
            }
    }

    // MARK: - Presenting

    /// Re-reads the blocker rather than trusting a delivered value: a dismiss immediately
    /// followed by a new sheet request sends false then true, and only the latest state matters.
    private func refreshPresentationBlocked() {
        isPresentationBlocked = presentationBlocker?.isBlockingPresentation ?? false
    }

    /// Ended competitions the user hasn't seen the results of, split by whether they ended
    /// recently enough to announce.
    private func unseenResults() -> (recent: [CompetitionOverview], older: [CompetitionOverview]) {
        let unseen = latestOverviews.values
            .filter { $0.competitionState == .archived }
            .filter { !userDefaults.bool(forKey: seenKey(for: $0.competitionId)) }

        let cutoff = Calendar.current.date(byAdding: .day, value: -Self.maxResultAgeInDays, to: Date()) ?? .distantPast
        let recent = unseen
            .filter { $0.endDate >= cutoff }
            .sorted { lhs, rhs in
                let lhsWon = result(for: lhs).won
                let rhsWon = result(for: rhs).won
                if lhsWon != rhsWon { return lhsWon }
                if lhs.endDate != rhs.endDate { return lhs.endDate > rhs.endDate }
                return lhs.competitionName < rhs.competitionName
            }
        return (recent, unseen.filter { $0.endDate < cutoff })
    }

    private func presentResultsIfNeeded() {
        guard isScreenFree() else { return }

        let (recent, older) = unseenResults()
        guard !recent.isEmpty else {
            // Nothing worth interrupting for. Remember the old ones so they aren't counted
            // again alongside the next result.
            markSeen(older)
            return
        }

        let hasNewWin = recent.contains {
            result(for: $0).won && !celebratedCompetitionIds.contains($0.competitionId)
        }
        guard hasNewWin else {
            present(recent, older: older)
            return
        }

        // Confetti celebrates a win only, once per popup however many wins are in it. Start it
        // first so particles are already in motion when the sheet appears.
        shouldShowConfetti = true
        isLeadInScheduled = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
            guard let self else { return }
            self.isLeadInScheduled = false

            // A homepage sheet was requested during the lead-in; the results come back once
            // that sheet is gone.
            self.refreshPresentationBlocked()
            guard !self.isPresentationBlocked else {
                self.shouldShowConfetti = false
                return
            }

            // Look again, in case more results arrived during the lead-in.
            let (recent, older) = self.unseenResults()
            guard !recent.isEmpty else {
                self.shouldShowConfetti = false
                return
            }
            self.present(recent, older: older)
        }
    }

    private func present(_ results: [CompetitionOverview], older: [CompetitionOverview]) {
        recapCompetitions = results
        olderResultsCount = older.count
        for competition in results where result(for: competition).won {
            celebratedCompetitionIds.insert(competition.competitionId)
        }

        // The user is about to see these final results, so tell the server to suppress the
        // fallback pushes for them.
        markNotificationsSeen(for: results.map { $0.competitionId })

        if results.count == 1 {
            showPodium(for: results[0])
        }
        isPresentingResults = true
    }

    // MARK: - Recap navigation

    /// True when several competitions ended, so the sheet has a list to go back to.
    var isRecap: Bool { recapCompetitions.count > 1 }

    /// Opens one competition's podium from the recap list.
    func showPodium(for competition: CompetitionOverview) {
        currentEndCompetition = competition
        dailySummaries = []
        loadSummaries()
    }

    func returnToRecap() {
        guard isRecap else { return }
        currentEndCompetition = nil
        dailySummaries = []
    }

    // MARK: - Dismissing

    /// Closes the results sheet and marks everything it announced as seen. Safe to call again
    /// while it's closing: SwiftUI also reports the dismissal through the sheet's binding.
    func dismissCurrent() {
        guard isPresentingResults else { return }
        markSeen(recapCompetitions)
        markSeen(unseenResults().older)
        hasFinishedWithResults = true
        closeSheet()
    }

    /// Closes the results sheet to make room for one competition's full standings. A recap
    /// isn't finished yet, so its results stay unseen and it comes back afterwards.
    func closeForStandings() {
        guard isPresentingResults else { return }
        if isRecap {
            closeSheet()
        } else {
            dismissCurrent()
        }
    }

    private func closeSheet() {
        isWaitingForDismissal = true
        shouldShowConfetti = false
        isPresentingResults = false
    }

    /// Call from the results sheet's `onDismiss`, after requesting any follow-on sheet, so
    /// remaining results wait for that sheet instead of competing with it.
    func resultsSheetDidDismiss() {
        isWaitingForDismissal = false
        // Cleared only now so the sheet keeps its content while it animates out.
        currentEndCompetition = nil
        recapCompetitions = []
        olderResultsCount = 0
        dailySummaries = []
        presentResultsIfNeeded()

        if hasFinishedWithResults {
            hasFinishedWithResults = false
            requestRatingIfNothingElseIsShowing()
        }
    }

    // MARK: - App Store rating

    /// Skips the request, rather than saving it for later, when another sheet is up or on its
    /// way (e.g. the user tapped Rematch): the next finished competition is another chance.
    private func requestRatingIfNothingElseIsShowing() {
        guard isScreenFree() else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + ratingRequestDelay) { [weak self] in
            guard let self, self.isScreenFree() else { return }
            self.ratingRequestCount += 1
        }
    }

    /// Checks again whether another screen is up, so call it right before presenting.
    private func isScreenFree() -> Bool {
        refreshPresentationBlocked()
        return !isPresentingResults
            && !isLeadInScheduled
            && !isWaitingForDismissal
            && !isPresentationBlocked
    }

    private func markSeen(_ competitions: [CompetitionOverview]) {
        for competition in competitions {
            userDefaults.set(true, forKey: seenKey(for: competition.competitionId))
        }
    }

    private func loadSummaries() {
        guard let competition = currentEndCompetition,
              let userId = authenticationManager.loggedInUserId,
              let manager = competitionManager else { return }

        isLoadingSummaries = true
        Task { @MainActor in
            do {
                let details = try await manager.getUserCompetitionDetails(competitionId: competition.competitionId, userId: userId)
                // The user may have moved on to another podium while this was loading.
                if self.currentEndCompetition?.competitionId == competition.competitionId {
                    self.dailySummaries = details.dailySummaries.sorted { $0.date > $1.date }
                }
            } catch {
                Logger.traceError(message: "Failed to load daily summaries for ended competition", error: error)
            }
            self.isLoadingSummaries = false
        }
    }

    // MARK: - What the results say

    private func result(for competition: CompetitionOverview) -> CompetitionResult {
        CompetitionResult(competition: competition, userId: authenticationManager.loggedInUserId)
    }

    /// The result of the competition whose podium is showing.
    var currentResult: CompetitionResult? { currentEndCompetition.map(result) }

    var recapResults: [CompetitionResult] { recapCompetitions.map(result) }

    var recapHasWin: Bool { recapResults.contains(where: \.won) }

    private var finishedCount: Int { recapCompetitions.count + olderResultsCount }

    /// "3 competitions finished."
    var recapHeadline: String { String(localized: "\(finishedCount) competitions finished.", comment: "Always 2 or more") }

    /// The same for very large text, where the long word doesn't fit on a line.
    var shortRecapHeadline: String { String(localized: "\(finishedCount) finished.", comment: "A number of competitions, always 2 or more") }

    /// The second line of the recap headline, about the best thing that happened.
    var recapAccent: String {
        let results = recapResults
        let wins = results.filter(\.won).count
        if wins > 0 { return String(localized: "You won \(Self.spelledOut(wins)).", comment: "How many competitions the user won. The number is a word only in English: 'You won two.'") }

        // Third of three isn't something to cheer about
        let podiums = results.filter { $0.isOnPodium && $0.outcome == .mid && $0.standings.hasScores }.count
        if podiums > 0 {
            let word = Self.spelledOut(podiums)
            let count = word.prefix(1).uppercased() + word.dropFirst()
            return podiums == 1
                ? String(localized: "\(count) podium finish.", comment: "Places in the top three. The number is 1, as a word only in English: 'One podium finish.'")
                : String(localized: "\(count) podium finishes.", comment: "Places in the top three. The number is 2 or more, as a word only in English: 'Two podium finishes.'")
        }
        return String(localized: "Every day counts.")
    }

    /// Points to the results that were too old to list, or nil when there are none.
    var olderResultsNote: String? {
        olderResultsCount == 0
            ? nil
            : String(localized: "\(olderResultsCount) older results are under Finished on your home screen.", comment: "'Finished' is a heading on the home screen")
    }

    /// "two" in English. In other languages the word can depend on what's counted, so they get "2".
    private static func spelledOut(_ number: Int) -> String {
        guard AppLanguage.isEnglish else { return number.formatted() }
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "en_US")
        formatter.numberStyle = .spellOut
        return formatter.string(from: NSNumber(value: number)) ?? "\(number)"
    }

    /// The three numbers under the podium, once the user's days have loaded. The user's total
    /// is left out when it's already on the podium or in their own row.
    var resultTexts: [StatText]? {
        guard let result = currentResult, let you = result.standings.you, !dailySummaries.isEmpty else { return nil }
        return DailyStats(summaries: dailySummaries, dayCount: result.competition.days.count)
            .resultTexts(rules: result.competition.scoringRules,
                         unit: result.competition.scoringUnit,
                         total: you.score,
                         showsTotal: result.won)
    }

    // MARK: - Helpers

    private func markNotificationsSeen(for competitionIds: [UUID]) {
        guard let manager = competitionManager else { return }
        Task.detached {
            for competitionId in competitionIds {
                do {
                    try await manager.markCompetitionNotificationsSeen(competitionId: competitionId)
                } catch {
                    Logger.traceWarning(message: "Failed to mark competition notifications seen: \(error)")
                }
            }
        }
    }

    private func seenKey(for competitionId: UUID) -> String {
        "hasSeenCompetitionEndAlert_\(competitionId.uuidString)"
    }
}
