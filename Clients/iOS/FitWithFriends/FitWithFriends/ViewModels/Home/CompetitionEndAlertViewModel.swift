//
//  CompetitionEndAlertViewModel.swift
//  FitWithFriends
//

import Combine
import Foundation
import SwiftUI

@MainActor
class CompetitionEndAlertViewModel: ObservableObject {
    /// Variants drive the end-of-competition celebration screen — the lower the
    /// finish, the more the design shrinks the rank chrome and grows the
    /// personal stats. Last place should be all personal.
    enum EndVariant {
        case won
        case silver
        case bronze
        case midPack
        case last
    }

    /// How long after a competition ends its results are still worth popping up. Older ones
    /// (e.g. on a new phone, which has no record of what was already seen) just stay in the
    /// home screen's "Completed" drawer.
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
                let lhsWon = userPosition(in: lhs) == 1
                let rhsWon = userPosition(in: rhs) == 1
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
            userPosition(in: $0) == 1 && !celebratedCompetitionIds.contains($0.competitionId)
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
        for result in results where userPosition(in: result) == 1 {
            celebratedCompetitionIds.insert(result.competitionId)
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

    // MARK: - Recap list presentation model

    /// One competition in the recap list.
    struct RecapRow: Identifiable {
        let competition: CompetitionOverview
        let placement: Int?
        /// "1st", or nil when the user isn't in the results.
        let ordinal: String?
        /// "You won · ended Dec 20" / "3rd of 8 · ended Dec 18"
        let detail: String
        /// The whole result as one sentence for VoiceOver.
        let accessibilityLabel: String

        var id: UUID { competition.competitionId }
        var won: Bool { placement == 1 }
    }

    var recapRows: [RecapRow] {
        recapCompetitions.map { competition in
            let ended = "ended \(MedalPalette.shortMonthDay(competition.endDate))"
            guard let placement = userPosition(in: competition) else {
                return RecapRow(competition: competition,
                                placement: nil,
                                ordinal: nil,
                                detail: ended.prefix(1).uppercased() + ended.dropFirst(),
                                accessibilityLabel: "\(competition.competitionName), \(ended).")
            }

            let ordinal = CompetitionOverviewViewModel.ordinal(placement)
            let place = "\(ordinal) of \(competition.currentResults.count)"
            var spoken = "\(competition.competitionName). You finished \(place)"
            if let total = competition.currentResults.sorted()[placement - 1].totalPoints {
                spoken += " with \(ScoringValueFormatter.format(total, unit: competition.scoringUnit))"
            }
            return RecapRow(competition: competition,
                            placement: placement,
                            ordinal: ordinal,
                            detail: "\(placement == 1 ? "You won" : place) · \(ended)",
                            accessibilityLabel: "\(spoken), \(ended).")
        }
    }

    var recapHasWin: Bool {
        recapCompetitions.contains { userPosition(in: $0) == 1 }
    }

    /// "3 competitions finished."
    var recapHeadline: String {
        "\(recapCompetitions.count + olderResultsCount) competitions finished."
    }

    /// Italic accent under the recap headline, about the best thing that happened.
    var recapAccent: String {
        let positions = recapCompetitions.compactMap { competition in
            userPosition(in: competition).map { (place: $0, total: competition.currentResults.count) }
        }
        let wins = positions.filter { $0.place == 1 }.count
        if wins > 0 { return "You won \(Self.spelledOut(wins))." }

        let podiums = positions.filter { $0.place <= 3 && $0.place < $0.total }.count
        if podiums > 0 {
            let count = Self.spelledOut(podiums)
            return "\(count.prefix(1).uppercased() + count.dropFirst()) podium finish\(podiums == 1 ? "" : "es")."
        }
        return "Every day counts."
    }

    /// Points to the results that were too old to list, or nil when there are none.
    var olderResultsNote: String? {
        switch olderResultsCount {
        case 0: return nil
        case 1: return "1 older result is in Completed on your home screen."
        default: return "\(olderResultsCount) older results are in Completed on your home screen."
        }
    }

    private static func spelledOut(_ number: Int) -> String {
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "en_US")
        formatter.numberStyle = .spellOut
        return formatter.string(from: NSNumber(value: number)) ?? "\(number)"
    }

    // MARK: - Computed properties for the end view

    var endVariant: EndVariant {
        guard let competition = currentEndCompetition,
              let position = userPosition(in: competition) else {
            return .midPack
        }
        let total = competition.currentResults.count
        switch position {
        case 1: return .won
        case 2: return .silver
        case 3: return .bronze
        default:
            return position == total ? .last : .midPack
        }
    }

    /// "1st", "2nd", etc. — nil when the user wasn't in the competition.
    var userPositionOrdinal: String? {
        guard let competition = currentEndCompetition,
              let position = userPosition(in: competition) else { return nil }
        return CompetitionOverviewViewModel.ordinal(position)
    }

    // MARK: - Podium sheet (Direction B) presentation model

    /// Three-way outcome that drives the podium sheet's gradient, confetti, and copy.
    /// `won` (1st) is the loud, celebratory state; `last` (finished dead last) is the
    /// gracious state; everyone in between is `mid`.
    enum EndOutcome {
        case won
        case mid
        case last
    }

    /// The result of the competition whose podium is showing.
    var currentResult: CompetitionResult? {
        currentEndCompetition.map {
            CompetitionResult(competition: $0, userId: authenticationManager.loggedInUserId)
        }
    }

    var endOutcome: EndOutcome { currentResult?.outcome ?? .mid }

    /// The current user's 1-based final placement, or `nil` when they weren't in the results.
    var userPlacement: Int? { currentResult?.placement }

    /// Whether the user landed on the podium (top 3) — drives the highlighted pedestal.
    var isUserOnPodium: Bool { currentResult?.isOnPodium ?? false }

    /// Total number of competitors.
    var memberCount: Int { currentResult?.memberCount ?? 0 }

    /// Italic serif accent rendered on the second line of the headline.
    var headlineAccent: String { currentResult?.headlineAccent ?? "" }

    /// "You finished 3rd of 8"
    var finishedTitle: String { currentResult?.finishedTitle ?? "Competition complete" }

    /// One-line subline under the "You finished" title.
    var outcomeSubline: String { currentResult?.subline ?? "" }

    /// One podium slot for the top-3 visualization.
    struct PodiumEntry: Identifiable {
        let id = UUID()
        let position: Int
        let firstName: String
        let displayName: String
        let points: Double?
        let isCurrentUser: Bool
    }

    /// The competition's actual top three, ordered 1 → 3.
    var podiumEntries: [PodiumEntry] { currentResult?.podiumEntries ?? [] }

    /// The user's total score, formatted compactly without a unit suffix.
    var userScoreValue: String { currentResult?.scoreValue ?? "—" }

    /// App Store listing for Fit with Friends — the payload attached to a shared result so
    /// recipients can download the app.
    static let appStoreURL = "https://apps.apple.com/app/id1620795451"

    /// Hype-friend result sentence that accompanies the shared result card.
    var shareText: String { currentResult?.shareText ?? "" }

    /// Short, uppercase unit tag shown beside the user's score ("PTS", "STEPS", "KCAL", …).
    var unitTagText: String { currentResult?.unitTag ?? "PTS" }

    /// Number of days where the user closed all three Apple Activity rings.
    var daysClosedAllRings: Int {
        dailySummaries.filter { Self.closedAllRings($0) }.count
    }

    /// Longest consecutive run of days where the user closed their Move ring.
    /// Strict "Move ring streak" definition — never use the looser "days logged".
    var moveRingStreak: Int {
        let chronological = dailySummaries.sorted { $0.date < $1.date }
        var best = 0
        var current = 0
        for summary in chronological {
            if summary.caloriesGoal > 0 && summary.caloriesBurned >= summary.caloriesGoal {
                current += 1
                best = max(best, current)
            } else {
                current = 0
            }
        }
        return best
    }

    /// The day where the user earned the highest score.
    var bestDay: (date: Date, points: Double)? {
        guard let top = dailySummaries.max(by: { $0.points < $1.points }) else { return nil }
        return (top.date, top.points)
    }

    /// Total points across all days, in the competition's scoring unit.
    var totalPoints: Double {
        dailySummaries.reduce(0) { $0 + $1.points }
    }

    /// Display string for total in the comp's native unit, falling back to the
    /// user's row on the competition overview when daily summaries haven't
    /// finished loading yet.
    var totalDisplay: String {
        if let competition = currentEndCompetition {
            let unit = competition.scoringUnit
            if totalPoints > 0 {
                return ScoringValueFormatter.format(totalPoints, unit: unit)
            }
            if let myRow = competition.currentResults.first(where: { $0.userId == authenticationManager.loggedInUserId }),
               let total = myRow.totalPoints {
                return ScoringValueFormatter.format(total, unit: unit)
            }
        }
        return "—"
    }

    /// First-place finisher in the current competition (used by the silver variant).
    var winner: UserCompetitionPoints? {
        guard let competition = currentEndCompetition else { return nil }
        return competition.currentResults.sorted().first
    }

    /// "60 points behind Alice"
    var gapToFirst: String? {
        guard let competition = currentEndCompetition,
              let winner = winner,
              let userRow = competition.currentResults.first(where: { $0.userId == authenticationManager.loggedInUserId }),
              let winnerTotal = winner.totalPoints,
              let userTotal = userRow.totalPoints,
              winnerTotal > userTotal else { return nil }
        let formatted = ScoringValueFormatter.format(winnerTotal - userTotal, unit: competition.scoringUnit)
        return formatted
    }

    private func userPosition(in competition: CompetitionOverview) -> Int? {
        guard let userId = authenticationManager.loggedInUserId else { return nil }
        let sorted = competition.currentResults.sorted()
        guard let idx = sorted.firstIndex(where: { $0.userId == userId }) else { return nil }
        return idx + 1
    }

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

    private static func closedAllRings(_ summary: DailySummary) -> Bool {
        guard summary.caloriesGoal > 0 else { return false }
        let move = summary.caloriesBurned >= summary.caloriesGoal
        let exercise = summary.exerciseTimeGoal == 0 || summary.exerciseTime >= summary.exerciseTimeGoal
        let stand = summary.standTimeGoal == 0 || summary.standTime >= summary.standTimeGoal
        return move && exercise && stand
    }

    // MARK: - Back-compat (so existing call sites that read alertTitle/alertMessage compile)

    var currentAlertCompetition: CompetitionOverview? { isPresentingResults ? currentEndCompetition : nil }
    var alertTitle: String {
        guard let competition = currentEndCompetition else { return "" }
        return "\(competition.competitionName) has ended!"
    }
    var alertMessage: String {
        guard let ord = userPositionOrdinal else { return "The competition has ended." }
        return "You finished in \(ord) place."
    }
    func alertDismissed() { dismissCurrent() }
}

// MARK: - One competition's result

/// How an ended competition turned out for one user. Used by the results popup, the home feed's
/// "Completed" rows, a finished competition's own page and the shared card, so they all describe
/// a result the same way.
struct CompetitionResult {
    typealias Outcome = CompetitionEndAlertViewModel.EndOutcome
    typealias PodiumEntry = CompetitionEndAlertViewModel.PodiumEntry

    let competition: CompetitionOverview
    let userId: String?

    /// Until the results are final, nothing here claims a final place or a win. (The results
    /// popup only ever shows competitions whose results are final.)
    var isFinal: Bool { competition.areResultsFinal }

    /// The user's 1-based placement, or `nil` when they aren't in the results.
    var placement: Int? { competition.finalPlacement(for: userId) }

    var memberCount: Int { competition.currentResults.count }

    var isOnPodium: Bool { (placement ?? .max) <= 3 }

    var outcome: Outcome {
        guard isFinal, let placement else { return .mid }
        if placement == 1 { return .won }
        return placement == memberCount ? .last : .mid
    }

    var won: Bool { outcome == .won }

    private var ordinal: String? {
        placement.map { CompetitionOverviewViewModel.ordinal($0) }
    }

    /// Small label at the top of the share card.
    var eyebrow: String { isFinal ? "Final results" : "Results so far" }

    /// Italic serif accent on the second line of the headline.
    var headlineAccent: String {
        switch outcome {
        case .won:  return "You won."
        case .mid:
            if !isFinal && placement == 1 { return "In the lead." }
            return isOnPodium ? "On the podium." : "Strong showing."
        case .last: return "Every day counts."
        }
    }

    /// "You finished 3rd of 8"
    var finishedTitle: String {
        guard let ordinal else { return "Competition complete" }
        return isFinal ? "You finished \(ordinal) of \(memberCount)" : "\(ordinal) of \(memberCount) so far"
    }

    /// One-line subline under the "You finished" title.
    var subline: String {
        guard isFinal else { return "The final scores are still coming in." }
        switch outcome {
        case .won:
            return "First place is yours. Nobody closed more."
        case .mid:
            return midPackSubline
        case .last:
            return "You logged \(dayCount) days and never quit. That's the whole point."
        }
    }

    /// How close the user came to the next step up: the winner for 2nd place, the podium for
    /// everyone below it.
    private var midPackSubline: String {
        guard let placement else { return "The final results are in." }
        if placement == 3 { return "You earned that spot." }

        let sorted = competition.currentResults.sorted()
        let target = sorted[placement == 2 ? 0 : 2]
        guard let targetTotal = target.totalPoints,
              let userTotal = sorted[placement - 1].totalPoints,
              targetTotal > userTotal else {
            return placement == 2 ? "Neck and neck for first." : "Right in the hunt."
        }
        let gap = ScoringValueFormatter.format(targetTotal - userTotal, unit: competition.scoringUnit)
        return placement == 2 ? "\(gap) behind \(target.firstName)." : "\(gap) from the podium."
    }

    /// Whole calendar days the competition spanned (inclusive), floored at 1. Derived from the
    /// date range so it's available immediately, without waiting on the daily-summary load.
    private var dayCount: Int {
        let days = Calendar.current.dateComponents([.day], from: competition.startDate, to: competition.endDate).day ?? 0
        return max(1, days)
    }

    /// The competition's actual top three, ordered 1 → 3. Always the real top 3 — when the user
    /// finished mid-pack or last they won't appear here, only in the "You finished" row below.
    var podiumEntries: [PodiumEntry] {
        competition.currentResults.sorted().prefix(3).enumerated().map { index, points in
            PodiumEntry(position: index + 1,
                        firstName: points.firstName,
                        displayName: points.displayName,
                        points: points.totalPoints,
                        isCurrentUser: points.userId == userId)
        }
    }

    /// The user's total score, formatted compactly without a unit suffix (the row shows a
    /// separate "PTS"/"STEPS"/… tag beside it).
    var scoreValue: String {
        guard let row = competition.currentResults.first(where: { $0.userId == userId }),
              let total = row.totalPoints else { return "—" }
        return ScoringValueFormatter.formatCompact(total, unit: competition.scoringUnit)
    }

    /// Short, uppercase unit tag shown beside the user's score ("PTS", "STEPS", "KCAL", …).
    var unitTag: String {
        switch competition.scoringUnit {
        case .points:  return "PTS"
        case .steps:   return "STEPS"
        case .kcal:    return "KCAL"
        case .minutes: return "MIN"
        case .meters:  return Locale.current.measurementSystem == .metric ? "KM" : "MI"
        }
    }

    // MARK: Wording on the home feed and the competition's own page

    /// "You won · Ended Dec 20" / "3rd of 8 · Ended Dec 20" / "1st of 8 so far · Ended Dec 20"
    var rowSubtitle: String {
        let ended = "Ended \(MedalPalette.shortMonthDay(competition.endDate))"
        guard let ordinal else { return ended }
        if won { return "You won · \(ended)" }
        return "\(ordinal) of \(memberCount)\(isFinal ? "" : " so far") · \(ended)"
    }

    var resultTitle: String { isFinal ? "Your final result" : "Your result so far" }
    var totalLabel: String { isFinal ? "Final total" : "Total so far" }
    var firstPlaceLabel: String { isFinal ? "Winner" : "Leader" }
    var standingsTitle: String { isFinal ? "Final standings" : "Standings so far" }

    var rematchTitle: String {
        guard isFinal else { return "Start a rematch" }
        return won ? "Defend your title" : "Demand a rematch"
    }

    var shareTitle: String { won ? "Share your win" : "Share recap" }

    /// Hype-friend result sentence that accompanies the shared result card. Trophy emoji is
    /// earned only on a win, matching the rest of the design's voice.
    var shareText: String {
        guard let ordinal else { return "Check out my results on Fit with Friends!" }
        let name = competition.competitionName
        guard isFinal else {
            return "I'm \(ordinal) of \(memberCount) in \(name) on Fit with Friends, with the final scores still coming in. 💪"
        }
        switch outcome {
        case .won:
            return "🏆 I finished \(ordinal) of \(memberCount) in \(name) on Fit with Friends!"
        case .mid:
            return "I finished \(ordinal) of \(memberCount) in \(name) on Fit with Friends. 💪"
        case .last:
            return "I logged \(dayCount) days in \(name) on Fit with Friends and never quit. 💪"
        }
    }
}
