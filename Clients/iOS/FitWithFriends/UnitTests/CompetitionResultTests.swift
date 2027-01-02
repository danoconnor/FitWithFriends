//
//  CompetitionResultTests.swift
//  FitWithFriends
//
//  How a finished competition is described and shared.
//

import SwiftUI
import XCTest
@testable import Fit_with_Friends

/// People with these scores. The test user is "Jordan".
private func makeCompetition(_ scores: [(name: String, score: Double)],
                             name: String = "Step Showdown",
                             state: CompetitionState = .archived,
                             rules: ScoringRules = .default,
                             endedDaysAgo: Double = 2,
                             isUserAdmin: Bool = false) -> CompetitionOverview {
    CompetitionOverview(name: name,
                        start: Date(timeIntervalSinceNow: -86_400 * (endedDaysAgo + 6)),
                        end: Date(timeIntervalSinceNow: -86_400 * endedDaysAgo),
                        currentResults: scores.map {
                            UserCompetitionPoints(userId: $0.name, firstName: $0.name, lastName: "Lee", total: $0.score, today: 0)
                        },
                        isUserAdmin: isUserAdmin,
                        competitionState: state,
                        scoringRules: rules)
}

private func makeResult(_ scores: [(name: String, score: Double)],
                        state: CompetitionState = .archived,
                        rules: ScoringRules = .default,
                        userId: String = "Jordan") -> CompetitionResult {
    CompetitionResult(competition: makeCompetition(scores, state: state, rules: rules), userId: userId)
}

final class CompetitionResultTests: XCTestCase {
    private let friends: [(name: String, score: Double)] = [("Alice", 4060), ("Marcus", 3690), ("Sarah", 2875), ("James", 2010)]

    private func result(jordan: Double, state: CompetitionState = .archived) -> CompetitionResult {
        makeResult(friends + [("Jordan", jordan)], state: state)
    }

    // MARK: - Headline and line under it

    func test_win() {
        let result = result(jordan: 4115)
        XCTAssertEqual(result.outcome, .won)
        XCTAssertEqual(result.headline, "You won.")
        XCTAssertEqual(result.subline, "55 points ahead of Alice")
        XCTAssertEqual(result.recapSubtitle, "Won by 55 · ended \(result.competition.days.lastDay.fwfMonthDay)")
        XCTAssertEqual(result.rematchTitle, "Defend your title")
    }

    func test_winByOnePoint_isOnePoint() {
        XCTAssertEqual(result(jordan: 4061).subline, "1 point ahead of Alice")
    }

    func test_secondPlace_saysHowFarFromFirst() {
        let result = result(jordan: 4000)
        XCTAssertEqual(result.headline, "On the podium.")
        XCTAssertEqual(result.subline, "2nd of 5 · 60 behind Alice")
        XCTAssertEqual(result.rematchTitle, "Demand a rematch")
    }

    func test_offThePodium_saysHowFarFromIt() {
        let result = result(jordan: 2585)
        XCTAssertEqual(result.headline, "Strong showing.")
        XCTAssertEqual(result.subline, "4th of 5 · 290 from the podium")
    }

    func test_lastPlace() {
        let result = result(jordan: 100)
        XCTAssertEqual(result.outcome, .last)
        XCTAssertEqual(result.headline, "Every day counts.")
        XCTAssertEqual(result.subline, "5th of 5 · 2,775 from the podium")
    }

    func test_otherUnitsKeepTheirUnit() {
        let steps = makeResult([("Alice", 40_000), ("Jordan", 41_930)], rules: .daily(metric: .steps))
        XCTAssertEqual(steps.subline, "1,930 steps ahead of Alice")
    }

    // MARK: - Ties, nobody scored, alone

    func test_tieForFirst_isAWinForBoth() {
        for userId in ["Jordan", "Alice"] {
            let result = makeResult([("Alice", 500), ("Jordan", 500), ("Marcus", 200)], userId: userId)
            XCTAssertTrue(result.won)
            XCTAssertEqual(result.headline, "You tied for 1st.")
            XCTAssertEqual(result.subline, "Tied with \(userId == "Jordan" ? "Alice" : "Jordan")")
            XCTAssertTrue(result.recapSubtitle.hasPrefix("You tied for 1st · ended "), result.recapSubtitle)
            XCTAssertEqual(result.rematchTitle, "Demand a rematch")
        }
    }

    func test_threeWayTieForFirst_namesBothOthers() {
        XCTAssertEqual(makeResult([("Alice", 500), ("Jordan", 500), ("Marcus", 500)]).subline, "Tied with Alice and Marcus")
    }

    func test_tieForLast_isLast() {
        XCTAssertEqual(makeResult([("Alice", 500), ("Jordan", 100), ("Marcus", 100)]).outcome, .last)
    }

    func test_podiumPlacesAreShared() {
        let result = makeResult([("Alice", 500), ("Jordan", 400), ("Marcus", 400)])
        XCTAssertEqual(result.podiumEntries.map(\.position), [1, 2, 3])
        XCTAssertEqual(result.podiumEntries.map(\.place), [1, 2, 2])
    }

    func test_nobodyScored_nobodyWins() {
        let result = makeResult([("Alice", 0), ("Jordan", 0)])
        XCTAssertFalse(result.won)
        XCTAssertEqual(result.headline, "Nobody scored.")
        XCTAssertEqual(result.subline, "No activity came in for anyone.")
    }

    func test_onlyOnePerson() {
        let result = makeResult([("Jordan", 300)])
        XCTAssertEqual(result.headline, "You won.")
        XCTAssertEqual(result.subline, "You had it to yourself")
    }

    func test_notInTheResults() {
        let result = makeResult(friends, userId: "someone_else")
        XCTAssertEqual(result.headline, "It's over.")
        XCTAssertTrue(result.rowSubtitle.hasPrefix("Ended "), result.rowSubtitle)
        XCTAssertFalse(result.isUserOnPodium)
    }

    // MARK: - Podium

    func test_podium_isAlwaysTheRealTopThree() {
        let result = result(jordan: 2585)
        XCTAssertEqual(result.podiumEntries.map(\.racer.shortName), ["Alice", "Marcus", "Sarah"])
        XCTAssertEqual(result.podiumEntries.map(\.score), ["4,060", "3,690", "2,875"])
        XCTAssertFalse(result.isUserOnPodium)
        XCTAssertTrue(self.result(jordan: 3000).isUserOnPodium)
    }

    // MARK: - Lists

    func test_rowSubtitle() {
        let ended = "ended \(result(jordan: 4115).competition.days.lastDay.fwfMonthDay)"
        XCTAssertEqual(result(jordan: 4115).rowSubtitle, "You won · \(ended)")
        XCTAssertEqual(result(jordan: 3000).rowSubtitle, "3rd of 5 · \(ended)")
        XCTAssertEqual(result(jordan: 4115).spokenDescription, "Step Showdown. You finished 1st of 5 with 4,115 pts, \(ended).")
    }

    /// Covers both the gap before the server notices a competition ended, and the day it then
    /// spends waiting for late activity.
    func test_notFinal_nobodyHasWonYet() {
        for state in [CompetitionState.notStartedOrActive, .processingResults] {
            let first = result(jordan: 4115, state: state)
            XCTAssertFalse(first.won)
            XCTAssertEqual(first.outcome, .mid)
            XCTAssertEqual(first.headline, "In the lead.")
            XCTAssertTrue(first.rowSubtitle.hasPrefix("1st of 5 so far · ended "), first.rowSubtitle)
            XCTAssertEqual(first.standingsTitle, "Standings so far")
            XCTAssertEqual(first.rematchTitle, "Start a rematch")
            XCTAssertFalse(first.shareText.contains("finished"), first.shareText)
            XCTAssertEqual(first.shareHeadline, "1st of 5 so far.")

            XCTAssertEqual(result(jordan: 4000, state: state).headline, "On the podium.")
        }
    }

    // MARK: - Sharing

    func test_sharePicture_usesTheNameInsteadOfYou() {
        let won = result(jordan: 4115)
        XCTAssertEqual(won.shareHeadline, "Jordan won.")
        XCTAssertEqual(won.shareSubline, "55 points ahead of Alice")
        XCTAssertEqual(won.podiumEntries.map(won.shareName), ["Jordan", "Alice", "Marcus"])

        let lost = result(jordan: 2585)
        XCTAssertEqual(lost.shareHeadline, "4th of 5.")
        XCTAssertEqual(lost.shareSubline, "Jordan · 2,585 points")
    }

    func test_shareText_trophyOnlyForAWin() {
        XCTAssertEqual(result(jordan: 4115).shareText, "🏆 I finished 1st of 5 in Step Showdown on Fit with Friends!")
        XCTAssertEqual(result(jordan: 3000).shareText, "I finished 3rd of 5 in Step Showdown on Fit with Friends. 💪")
        XCTAssertEqual(result(jordan: 100).shareText, "I logged 7 days in Step Showdown on Fit with Friends and never quit. 💪")
    }

    @MainActor
    func test_sharePicture_renders() {
        for result in [result(jordan: 4115), result(jordan: 100), result(jordan: 4000, state: .processingResults), makeResult([("Jordan", 0)])] {
            let picture = result.sharePicture(displayScale: 2)
            XCTAssertEqual(picture?.size, CompetitionShareCardView.size)
        }
    }
}

// MARK: - Share on a competition's own page

@MainActor
final class CompetitionDetailViewModelTests: XCTestCase {
    private var competitionManager: MockCompetitionManager!
    private var authenticationManager: MockAuthenticationManager!

    override func setUp() {
        super.setUp()
        competitionManager = MockCompetitionManager()
        // The invite is there to be had, so a test fails if a finished competition offers it
        competitionManager.return_competitionAdminDetail = CompetitionAdminDetails(competitionAccessToken: "INVITE_TOKEN")
        authenticationManager = MockAuthenticationManager()
        authenticationManager.loggedInUserId = "Jordan"
    }

    private func makeViewModel(_ competition: CompetitionOverview) -> CompetitionDetailViewModel {
        competitionManager.return_competitionOverviews = [competition.competitionId: competition]
        return CompetitionDetailViewModel(competitionId: competition.competitionId,
                                          authenticationManager: authenticationManager,
                                          competitionManager: competitionManager,
                                          serverEnvironmentManager: MockServerEnvironmentManager())
    }

    private func finished(isUserAdmin: Bool = false, state: CompetitionState = .archived) -> CompetitionOverview {
        makeCompetition([("Alice", 400), ("Jordan", 300), ("Marcus", 200)], state: state, isUserAdmin: isUserAdmin)
    }

    private func running(isUserAdmin: Bool) -> CompetitionOverview {
        makeCompetition([("Alice", 400), ("Jordan", 300)], state: .notStartedOrActive, endedDaysAgo: -3, isUserAdmin: isUserAdmin)
    }

    func test_finished_everyoneSharesTheResultAndNeverAnInvite() async throws {
        for isUserAdmin in [true, false] {
            let viewModel = makeViewModel(finished(isUserAdmin: isUserAdmin))
            XCTAssertTrue(viewModel.canShare)
            await viewModel.share(displayScale: 2)

            let items = try XCTUnwrap(viewModel.shareContent?.items)
            XCTAssertEqual(items.compactMap { $0 as? UIImage }.count, 1, "Expected the picture")
            XCTAssertEqual(items.compactMap { $0 as? String }, ["I finished 2nd of 3 in Step Showdown on Fit with Friends. 💪"])
            XCTAssertEqual(items.compactMap { $0 as? URL }, [AppStoreLink.url])
        }
        XCTAssertEqual(competitionManager.getCompetitionAdminDetailCallCount, 0)
    }

    func test_running_creatorSharesTheInvite() async throws {
        let viewModel = makeViewModel(running(isUserAdmin: true))
        XCTAssertTrue(viewModel.canInvite)
        await viewModel.share(displayScale: 2)

        let items = try XCTUnwrap(viewModel.shareContent?.items)
        XCTAssertEqual(items.count, 1)
        XCTAssertTrue(try XCTUnwrap(items.first as? URL).absoluteString.contains("INVITE_TOKEN"))
    }

    func test_running_othersCannotInvite() {
        XCTAssertFalse(makeViewModel(running(isUserAdmin: false)).canInvite)
    }

    func test_running_failedInviteSaysSo() async {
        competitionManager.return_competitionAdminDetail = nil
        let viewModel = makeViewModel(running(isUserAdmin: true))
        await viewModel.share(displayScale: 2)

        XCTAssertNil(viewModel.shareContent)
        XCTAssertNotNil(viewModel.errorMessage)
    }

    // MARK: Removing people

    func test_removing_isOnlyForWhoeverStartedIt_andNeverThemselves() {
        XCTAssertEqual(makeViewModel(running(isUserAdmin: true)).removablePeople.map(\.userId), ["Alice"])
        XCTAssertTrue(makeViewModel(running(isUserAdmin: false)).removablePeople.isEmpty)
        XCTAssertTrue(makeViewModel(finished(isUserAdmin: true)).removablePeople.isEmpty, "Results don't change once it's over")
    }

    func test_removing_takesThemOutAndRefreshes() async throws {
        let competition = running(isUserAdmin: true)
        let viewModel = makeViewModel(competition)
        let alice = try XCTUnwrap(viewModel.removablePeople.first)
        XCTAssertEqual(viewModel.scoreText(for: alice), "1st · 400")
        let refreshes = competitionManager.refreshCompetitionOverviewsCallCount

        await viewModel.remove(alice)

        XCTAssertEqual(competitionManager.param_removeUserFromCompetition_competitionId, competition.competitionId)
        XCTAssertEqual(competitionManager.param_removeUserFromCompetition_targetUser, "Alice")
        XCTAssertEqual(competitionManager.refreshCompetitionOverviewsCallCount, refreshes + 1)
        XCTAssertTrue(viewModel.removablePeople.isEmpty, "Gone from the list even before new scores come in")
        XCTAssertNil(viewModel.removingUserId)
        XCTAssertNil(viewModel.removalErrorMessage)
    }

    func test_removing_failureKeepsThemAndSaysSo() async throws {
        competitionManager.return_removeUserFromCompetition_error = HttpError.generic
        let viewModel = makeViewModel(running(isUserAdmin: true))
        await viewModel.remove(try XCTUnwrap(viewModel.removablePeople.first))

        XCTAssertEqual(viewModel.removablePeople.map(\.userId), ["Alice"])
        XCTAssertEqual(viewModel.removalErrorMessage, "We couldn't remove Alice. Check your connection and try again.")
    }

    /// The server changes the link when somebody is removed, so it has to be asked for each time.
    func test_sharingAfterRemoving_usesTheNewInviteLink() async throws {
        let viewModel = makeViewModel(running(isUserAdmin: true))
        await viewModel.share(displayScale: 2)
        await viewModel.remove(try XCTUnwrap(viewModel.removablePeople.first))
        competitionManager.return_competitionAdminDetail = CompetitionAdminDetails(competitionAccessToken: "NEW_TOKEN")
        await viewModel.share(displayScale: 2)

        XCTAssertTrue(try XCTUnwrap(viewModel.shareContent?.items.first as? URL).absoluteString.contains("NEW_TOKEN"))
    }

    func test_followsNewScores_andNoticesWhenItIsGone() async {
        let competition = running(isUserAdmin: false)
        let viewModel = makeViewModel(competition)
        XCTAssertFalse(viewModel.isGone)

        competitionManager.return_competitionOverviews = [:]
        try? await Task.sleep(for: .milliseconds(100))
        XCTAssertTrue(viewModel.isGone)
        XCTAssertNotNil(viewModel.competition, "The page keeps its content while it closes")
    }

    func test_leaving_closesThePage() async {
        let viewModel = makeViewModel(running(isUserAdmin: false))
        await viewModel.leaveOrDelete()
        XCTAssertTrue(viewModel.isGone)
        XCTAssertNil(viewModel.errorMessage)
    }
}
