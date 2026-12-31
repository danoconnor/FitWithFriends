//
//  CompetitionEndAlertViewModelTests.swift
//  FitWithFriends
//

import Combine
import SwiftUI
import XCTest
@testable import Fit_with_Friends

@MainActor
final class CompetitionEndAlertViewModelTests: XCTestCase {
    private var mockCompetitionManager: MockCompetitionManager!
    private var mockAuthManager: MockAuthenticationManager!
    private var testUserDefaults: UserDefaults!
    private var testSuiteName: String!

    override func setUp() {
        super.setUp()
        mockCompetitionManager = MockCompetitionManager()
        mockAuthManager = MockAuthenticationManager()
        testSuiteName = UUID().uuidString
        testUserDefaults = UserDefaults(suiteName: testSuiteName)!
        // Start with empty overviews so the default mock data doesn't interfere
        mockCompetitionManager.return_competitionOverviews = [:]
    }

    override func tearDown() {
        testUserDefaults.removeSuite(named: testSuiteName)
        testUserDefaults = nil
        mockCompetitionManager = nil
        mockAuthManager = nil
        super.tearDown()
    }

    // MARK: - Helpers

    private func makeVM() -> CompetitionEndAlertViewModel {
        mockAuthManager.loggedInUserId = "test_user"
        return CompetitionEndAlertViewModel(
            competitionManager: mockCompetitionManager,
            authenticationManager: mockAuthManager,
            userDefaults: testUserDefaults
        )
    }

    /// Makes a CompetitionOverview where the test user is at `userPosition` (1-indexed).
    /// Other users fill the remaining slots with descending points so sorted order is deterministic.
    private func makeArchivedCompetition(id: UUID = UUID(),
                                          name: String = "Test Competition",
                                          userPosition: Int,
                                          totalUsers: Int = 5,
                                          endedDaysAgo: Double = 1) -> CompetitionOverview {
        var results: [UserCompetitionPoints] = []
        for i in 0..<totalUsers {
            let isTestUser = (i == userPosition - 1)
            let points = Double(totalUsers - i) * 100
            results.append(UserCompetitionPoints(
                userId: isTestUser ? "test_user" : "other_user_\(i)",
                firstName: "User", lastName: "\(i)",
                total: points, today: 0
            ))
        }
        return CompetitionOverview(
            id: id, name: name,
            start: Date(timeIntervalSinceNow: -86400 * (endedDaysAgo + 7)),
            end: Date(timeIntervalSinceNow: -86400 * endedDaysAgo),
            currentResults: results,
            competitionState: .archived
        )
    }

    private func makeCompetition(state: CompetitionState) -> CompetitionOverview {
        let result = UserCompetitionPoints(userId: "test_user", firstName: "Test", lastName: "User", total: 100, today: 0)
        return CompetitionOverview(
            id: UUID(), name: "Competition",
            start: Date(timeIntervalSinceNow: -86400 * 8),
            end: Date(timeIntervalSinceNow: -86400),
            currentResults: [result],
            competitionState: state
        )
    }

    private func publish(_ competitions: [CompetitionOverview]) {
        mockCompetitionManager.return_competitionOverviews = Dictionary(
            uniqueKeysWithValues: competitions.map { ($0.competitionId, $0) })
    }

    private func isSeen(_ competition: CompetitionOverview) -> Bool {
        testUserDefaults.bool(forKey: "hasSeenCompetitionEndAlert_\(competition.competitionId.uuidString)")
    }

    /// Closes the results sheet the way SwiftUI does: told to close, then reported gone.
    private func dismissAndFinish(_ vm: CompetitionEndAlertViewModel) {
        vm.dismissCurrent()
        vm.resultsSheetDidDismiss()
    }

    /// Polls `condition` every 50 ms until it returns `true` or `timeout` seconds elapse.
    /// Always waits at least one poll interval before checking, so async work (Combine pipeline
    /// delivery, the 0.8 s confetti delay, etc.) has time to execute.
    private func waitUntil(_ condition: @autoclosure () -> Bool, timeout: TimeInterval = 2.0) async {
        let pollIntervalNs: UInt64 = 50_000_000 // 50 ms
        let deadline = Date().addingTimeInterval(timeout)
        repeat {
            try? await Task.sleep(nanoseconds: pollIntervalNs)
        } while !condition() && Date() < deadline
    }

    // MARK: - Alert Trigger Tests

    func test_archivedCompetition_showsAlert() async {
        let vm = makeVM()
        let competition = makeArchivedCompetition(userPosition: 1)

        mockCompetitionManager.return_competitionOverviews = [competition.competitionId: competition]
        await waitUntil(vm.currentAlertCompetition != nil)

        XCTAssertNotNil(vm.currentAlertCompetition)
    }

    func test_archivedCompetition_marksNotificationsSeen() async {
        let vm = makeVM()
        let competition = makeArchivedCompetition(userPosition: 1)

        mockCompetitionManager.return_competitionOverviews = [competition.competitionId: competition]
        await waitUntil(vm.currentAlertCompetition != nil)
        // The mark-seen call is fire-and-forget in a detached Task
        await waitUntil(mockCompetitionManager.markCompetitionNotificationsSeenCallCount > 0)

        XCTAssertEqual(mockCompetitionManager.markCompetitionNotificationsSeenCallCount, 1)
        XCTAssertEqual(mockCompetitionManager.param_markCompetitionNotificationsSeen_competitionId, competition.competitionId)
    }

    func test_nonArchivedCompetition_doesNotMarkNotificationsSeen() async {
        let vm = makeVM()
        let competition = makeCompetition(state: .processingResults)

        mockCompetitionManager.return_competitionOverviews = [competition.competitionId: competition]
        await waitUntil(vm.shouldShowConfetti == false)

        XCTAssertEqual(mockCompetitionManager.markCompetitionNotificationsSeenCallCount, 0)
    }

    func test_notStartedOrActiveCompetition_doesNotShowAlert() async {
        let vm = makeVM()
        let competition = makeCompetition(state: .notStartedOrActive)

        mockCompetitionManager.return_competitionOverviews = [competition.competitionId: competition]
        // Poll until the Combine pipeline has had a chance to deliver; no async delay applies for
        // non-archived state, so we wait for shouldShowConfetti to remain false (confirming delivery).
        await waitUntil(vm.shouldShowConfetti == false)

        XCTAssertNil(vm.currentAlertCompetition)
    }

    func test_processingResultsCompetition_doesNotShowAlert() async {
        let vm = makeVM()
        let competition = makeCompetition(state: .processingResults)

        mockCompetitionManager.return_competitionOverviews = [competition.competitionId: competition]
        await waitUntil(vm.shouldShowConfetti == false)

        XCTAssertNil(vm.currentAlertCompetition)
    }

    func test_alreadySeenCompetition_doesNotShowAlert() async {
        let vm = makeVM()
        let competition = makeArchivedCompetition(userPosition: 1)
        testUserDefaults.set(true, forKey: "hasSeenCompetitionEndAlert_\(competition.competitionId.uuidString)")

        mockCompetitionManager.return_competitionOverviews = [competition.competitionId: competition]
        await waitUntil(vm.shouldShowConfetti == false)

        XCTAssertNil(vm.currentAlertCompetition)
    }

    // MARK: - Confetti Tests

    func test_userInFirstPlace_showsConfetti() async {
        let vm = makeVM()
        let competition = makeArchivedCompetition(userPosition: 1)

        mockCompetitionManager.return_competitionOverviews = [competition.competitionId: competition]
        await waitUntil(vm.shouldShowConfetti)

        XCTAssertTrue(vm.shouldShowConfetti)
    }

    func test_userInThirdPlace_noConfetti() async {
        // The podium sheet celebrates a win only — confetti no longer fires for podium
        // finishes (2nd/3rd), only for 1st.
        let vm = makeVM()
        let competition = makeArchivedCompetition(userPosition: 3)

        mockCompetitionManager.return_competitionOverviews = [competition.competitionId: competition]
        await waitUntil(vm.currentAlertCompetition != nil)

        XCTAssertFalse(vm.shouldShowConfetti)
    }

    func test_userInSecondPlace_noConfetti() async {
        let vm = makeVM()
        let competition = makeArchivedCompetition(userPosition: 2)

        mockCompetitionManager.return_competitionOverviews = [competition.competitionId: competition]
        await waitUntil(vm.currentAlertCompetition != nil)

        XCTAssertFalse(vm.shouldShowConfetti)
    }

    func test_userInFourthPlace_noConfetti() async {
        let vm = makeVM()
        let competition = makeArchivedCompetition(userPosition: 4)

        mockCompetitionManager.return_competitionOverviews = [competition.competitionId: competition]
        await waitUntil(vm.currentAlertCompetition != nil)

        XCTAssertFalse(vm.shouldShowConfetti)
    }

    func test_userNotInResults_noConfetti_fallbackMessage() async {
        mockAuthManager.loggedInUserId = "unknown_user"
        let vm = CompetitionEndAlertViewModel(
            competitionManager: mockCompetitionManager,
            authenticationManager: mockAuthManager,
            userDefaults: testUserDefaults
        )
        let competition = makeArchivedCompetition(userPosition: 1) // "test_user" is in results, but VM uses "unknown_user"

        mockCompetitionManager.return_competitionOverviews = [competition.competitionId: competition]
        await waitUntil(vm.currentAlertCompetition != nil)

        XCTAssertFalse(vm.shouldShowConfetti)
        XCTAssertEqual(vm.alertMessage, "The competition has ended.")
    }

    // MARK: - Alert Message Tests

    func test_alertMessage_firstPlace_correctOrdinal() async {
        let vm = makeVM()
        let competition = makeArchivedCompetition(userPosition: 1)

        mockCompetitionManager.return_competitionOverviews = [competition.competitionId: competition]
        await waitUntil(vm.currentAlertCompetition != nil)

        XCTAssertTrue(vm.alertMessage.contains("1st"), "Expected '1st' in '\(vm.alertMessage)'")
    }

    func test_alertMessage_secondPlace_correctOrdinal() async {
        let vm = makeVM()
        let competition = makeArchivedCompetition(userPosition: 2)

        mockCompetitionManager.return_competitionOverviews = [competition.competitionId: competition]
        await waitUntil(vm.currentAlertCompetition != nil)

        XCTAssertTrue(vm.alertMessage.contains("2nd"), "Expected '2nd' in '\(vm.alertMessage)'")
    }

    func test_alertMessage_thirdPlace_correctOrdinal() async {
        let vm = makeVM()
        let competition = makeArchivedCompetition(userPosition: 3)

        mockCompetitionManager.return_competitionOverviews = [competition.competitionId: competition]
        await waitUntil(vm.currentAlertCompetition != nil)

        XCTAssertTrue(vm.alertMessage.contains("3rd"), "Expected '3rd' in '\(vm.alertMessage)'")
    }

    func test_alertMessage_fourthPlace_correctOrdinal() async {
        let vm = makeVM()
        let competition = makeArchivedCompetition(userPosition: 4)

        mockCompetitionManager.return_competitionOverviews = [competition.competitionId: competition]
        await waitUntil(vm.currentAlertCompetition != nil)

        XCTAssertTrue(vm.alertMessage.contains("4th"), "Expected '4th' in '\(vm.alertMessage)'")
    }

    func test_alertTitle_containsCompetitionName() async {
        let vm = makeVM()
        let competition = makeArchivedCompetition(userPosition: 1)
        // The makeArchivedCompetition helper uses name: "Test Competition" by default

        mockCompetitionManager.return_competitionOverviews = [competition.competitionId: competition]
        await waitUntil(vm.currentAlertCompetition != nil)

        XCTAssertTrue(vm.alertTitle.contains("Test Competition"))
        XCTAssertTrue(vm.alertTitle.contains("ended"))
    }

    // MARK: - Dismiss Tests

    func test_alertDismissed_writesUserDefaultsKey() async {
        let vm = makeVM()
        let competition = makeArchivedCompetition(userPosition: 1)

        mockCompetitionManager.return_competitionOverviews = [competition.competitionId: competition]
        await waitUntil(vm.currentAlertCompetition != nil)

        let competitionId = competition.competitionId
        vm.alertDismissed()

        XCTAssertTrue(testUserDefaults.bool(forKey: "hasSeenCompetitionEndAlert_\(competitionId.uuidString)"))
    }

    func test_alertDismissed_clearsCurrentAlert() async {
        let vm = makeVM()
        let competition = makeArchivedCompetition(userPosition: 1)

        mockCompetitionManager.return_competitionOverviews = [competition.competitionId: competition]
        await waitUntil(vm.currentAlertCompetition != nil)

        vm.alertDismissed()
        XCTAssertNil(vm.currentAlertCompetition)
    }

    func test_alertDismissed_clearsConfetti() async {
        let vm = makeVM()
        let competition = makeArchivedCompetition(userPosition: 1)

        mockCompetitionManager.return_competitionOverviews = [competition.competitionId: competition]
        await waitUntil(vm.isPresentingResults)
        XCTAssertTrue(vm.shouldShowConfetti)

        vm.alertDismissed()
        XCTAssertFalse(vm.shouldShowConfetti)
    }

    // MARK: - Recap Tests

    func test_singleResult_goesStraightToPodium() async {
        let vm = makeVM()
        let competition = makeArchivedCompetition(userPosition: 2)

        publish([competition])
        await waitUntil(vm.isPresentingResults)

        XCTAssertFalse(vm.isRecap)
        XCTAssertEqual(vm.currentEndCompetition?.competitionId, competition.competitionId)
    }

    func test_multipleResults_shownInOnePopup() async {
        let vm = makeVM()
        let comp1 = makeArchivedCompetition(name: "First", userPosition: 2)
        let comp2 = makeArchivedCompetition(name: "Second", userPosition: 3)
        let comp3 = makeArchivedCompetition(name: "Third", userPosition: 4)

        publish([comp1, comp2, comp3])
        await waitUntil(vm.isPresentingResults)

        XCTAssertTrue(vm.isRecap)
        XCTAssertNil(vm.currentEndCompetition, "Several results start on the list")
        XCTAssertEqual(vm.recapCompetitions.count, 3)

        dismissAndFinish(vm)
        XCTAssertTrue(isSeen(comp1))
        XCTAssertTrue(isSeen(comp2))
        XCTAssertTrue(isSeen(comp3))

        // A refresh doesn't bring any of them back
        publish([comp1, comp2, comp3])
        await waitUntil(vm.isPresentingResults, timeout: 0.5)
        XCTAssertFalse(vm.isPresentingResults)
    }

    func test_recap_ordersWinsFirstThenMostRecent() async {
        let vm = makeVM()
        let oldWin = makeArchivedCompetition(name: "Old win", userPosition: 1, endedDaysAgo: 9)
        let newest = makeArchivedCompetition(name: "Newest", userPosition: 4, endedDaysAgo: 1)
        let middle = makeArchivedCompetition(name: "Middle", userPosition: 2, endedDaysAgo: 5)

        publish([middle, newest, oldWin])
        await waitUntil(vm.isPresentingResults)

        XCTAssertEqual(vm.recapRows.map { $0.competition.competitionName }, ["Old win", "Newest", "Middle"])
        XCTAssertEqual(vm.recapRows.map { $0.won }, [true, false, false])
    }

    func test_recap_marksNotificationsSeenForEveryResult() async {
        let vm = makeVM()
        publish([makeArchivedCompetition(userPosition: 2),
                 makeArchivedCompetition(userPosition: 3),
                 makeArchivedCompetition(userPosition: 4)])
        await waitUntil(vm.isPresentingResults)
        await waitUntil(mockCompetitionManager.markCompetitionNotificationsSeenCallCount == 3)

        XCTAssertEqual(mockCompetitionManager.markCompetitionNotificationsSeenCallCount, 3)
    }

    func test_recap_openPodiumAndGoBack() async {
        let vm = makeVM()
        let comp1 = makeArchivedCompetition(name: "First", userPosition: 2)
        let comp2 = makeArchivedCompetition(name: "Second", userPosition: 3)
        publish([comp1, comp2])
        await waitUntil(vm.isPresentingResults)

        vm.showPodium(for: comp2)
        XCTAssertEqual(vm.currentEndCompetition?.competitionId, comp2.competitionId)
        XCTAssertEqual(vm.userPlacement, 3)

        vm.returnToRecap()
        XCTAssertNil(vm.currentEndCompetition)
        XCTAssertTrue(vm.isPresentingResults, "Going back stays in the same popup")
    }

    func test_repeatedDismissCalls_doNotSkipLaterResults() async {
        // Closing a sheet can report twice: once from the button, once from SwiftUI's binding.
        // The second call must not swallow a result that arrived while the sheet was up.
        let vm = makeVM()
        let comp1 = makeArchivedCompetition(name: "First", userPosition: 2)
        let comp2 = makeArchivedCompetition(name: "Second", userPosition: 3)
        publish([comp1])
        await waitUntil(vm.isPresentingResults)
        publish([comp1, comp2])
        await waitUntil(false, timeout: 0.2)

        vm.dismissCurrent()
        vm.dismissCurrent()
        XCTAssertFalse(vm.isPresentingResults, "Nothing new is presented while the sheet is closing")
        XCTAssertFalse(isSeen(comp2))

        vm.resultsSheetDidDismiss()
        XCTAssertTrue(vm.isPresentingResults)
        XCTAssertEqual(vm.currentEndCompetition?.competitionId, comp2.competitionId)
    }

    func test_recap_confettiPlaysForAnyWin() async {
        let vm = makeVM()
        publish([makeArchivedCompetition(userPosition: 4), makeArchivedCompetition(userPosition: 1)])
        await waitUntil(vm.shouldShowConfetti)

        XCTAssertTrue(vm.shouldShowConfetti)
        await waitUntil(vm.isPresentingResults)
        XCTAssertTrue(vm.recapHasWin)
    }

    func test_recap_noWin_noConfetti() async {
        let vm = makeVM()
        publish([makeArchivedCompetition(userPosition: 4), makeArchivedCompetition(userPosition: 2)])
        await waitUntil(vm.isPresentingResults)

        XCTAssertFalse(vm.shouldShowConfetti)
        XCTAssertFalse(vm.recapHasWin)
    }

    func test_recap_headlineAndAccent() async {
        let cases: [(positions: [Int], accent: String)] = [
            ([1, 3, 4], "You won one."),
            ([1, 1, 4], "You won two."),
            ([2, 4, 5], "One podium finish."),
            ([2, 3, 4], "Two podium finishes."),
            ([4, 5, 5], "Every day counts."),
        ]
        for testCase in cases {
            publish([]) // A new view model starts from whatever was last published
            let vm = makeVM()
            publish(testCase.positions.map { makeArchivedCompetition(userPosition: $0) })
            await waitUntil(vm.isPresentingResults)

            XCTAssertEqual(vm.recapHeadline, "3 competitions finished.")
            XCTAssertEqual(vm.recapAccent, testCase.accent)
        }
    }

    func test_recapRow_describesResult() async {
        let vm = makeVM()
        let win = makeArchivedCompetition(name: "Step Showdown", userPosition: 1, totalUsers: 6)
        let mid = makeArchivedCompetition(name: "Ring Rumble", userPosition: 3, totalUsers: 8)
        publish([win, mid])
        await waitUntil(vm.isPresentingResults)

        let ended = "ended \(MedalPalette.shortMonthDay(win.endDate))"
        XCTAssertEqual(vm.recapRows.first?.ordinal, "1st")
        XCTAssertEqual(vm.recapRows.first?.detail, "You won · \(ended)")
        XCTAssertEqual(vm.recapRows.first?.accessibilityLabel,
                       "Step Showdown. You finished 1st of 6 with 600 pts, \(ended).")
        XCTAssertEqual(vm.recapRows.last?.detail, "3rd of 8 · \(ended)")
    }

    // MARK: Old results

    func test_oldResultsOnly_neverPopUp() async {
        let vm = makeVM()
        let old = makeArchivedCompetition(userPosition: 1, endedDaysAgo: 40)

        publish([old])
        await waitUntil(vm.isPresentingResults, timeout: 0.6)

        XCTAssertFalse(vm.isPresentingResults)
        XCTAssertFalse(vm.shouldShowConfetti)
        XCTAssertTrue(isSeen(old))
        XCTAssertEqual(mockCompetitionManager.markCompetitionNotificationsSeenCallCount, 0)
    }

    func test_oldResults_areCountedNotListed() async {
        let vm = makeVM()
        let recent1 = makeArchivedCompetition(userPosition: 2, endedDaysAgo: 2)
        let recent2 = makeArchivedCompetition(userPosition: 3, endedDaysAgo: 29)
        let old1 = makeArchivedCompetition(userPosition: 1, endedDaysAgo: 31.5)
        let old2 = makeArchivedCompetition(userPosition: 1, endedDaysAgo: 400)

        publish([recent1, recent2, old1, old2])
        await waitUntil(vm.isPresentingResults)

        XCTAssertEqual(vm.recapCompetitions.map { $0.competitionId }, [recent1.competitionId, recent2.competitionId])
        XCTAssertEqual(vm.recapHeadline, "4 competitions finished.")
        XCTAssertEqual(vm.olderResultsNote, "2 older results are in Completed on your home screen.")

        dismissAndFinish(vm)
        XCTAssertTrue(isSeen(old1))
        XCTAssertTrue(isSeen(old2))
        XCTAssertFalse(vm.isPresentingResults)
    }

    // MARK: Full standings

    func test_standingsFromRecap_bringsRecapBackWithoutConfetti() async {
        let blocker = TestPresentationBlocker(blocked: false)
        let vm = makeVM(blocker: blocker)
        let win = makeArchivedCompetition(name: "Win", userPosition: 1)
        let mid = makeArchivedCompetition(name: "Mid", userPosition: 4)
        publish([win, mid])
        await waitUntil(vm.isPresentingResults)

        vm.showPodium(for: win)
        vm.closeForStandings()
        XCTAssertFalse(vm.isPresentingResults)
        XCTAssertFalse(isSeen(win))
        XCTAssertFalse(isSeen(mid))

        // The home screen requests the standings sheet, then reports the results sheet gone
        blocker.subject.send(true)
        vm.resultsSheetDidDismiss()
        await waitUntil(vm.isPresentingResults, timeout: 0.5)
        XCTAssertFalse(vm.isPresentingResults, "The recap must wait for the standings to close")

        blocker.subject.send(false)
        await waitUntil(vm.isPresentingResults)
        XCTAssertTrue(vm.isPresentingResults)
        XCTAssertEqual(vm.recapCompetitions.count, 2)
        XCTAssertNil(vm.currentEndCompetition, "It comes back to the list")
        XCTAssertFalse(vm.shouldShowConfetti, "The win was already celebrated")
    }

    func test_standingsFromSingleResult_marksSeen() async {
        let vm = makeVM()
        let competition = makeArchivedCompetition(userPosition: 2)
        publish([competition])
        await waitUntil(vm.isPresentingResults)

        vm.closeForStandings()
        vm.resultsSheetDidDismiss()

        XCTAssertTrue(isSeen(competition))
        XCTAssertFalse(vm.isPresentingResults)
    }

    // MARK: - EndVariant tests (Phase 5 redesign)

    func test_endVariant_firstPlace_won() async {
        let vm = makeVM()
        let competition = makeArchivedCompetition(userPosition: 1, totalUsers: 8)

        mockCompetitionManager.return_competitionOverviews = [competition.competitionId: competition]
        await waitUntil(vm.currentAlertCompetition != nil)

        XCTAssertEqual(vm.endVariant, .won)
    }

    func test_endVariant_secondPlace_silver() async {
        let vm = makeVM()
        let competition = makeArchivedCompetition(userPosition: 2, totalUsers: 8)

        mockCompetitionManager.return_competitionOverviews = [competition.competitionId: competition]
        await waitUntil(vm.currentAlertCompetition != nil)

        XCTAssertEqual(vm.endVariant, .silver)
    }

    func test_endVariant_thirdPlace_bronze() async {
        let vm = makeVM()
        let competition = makeArchivedCompetition(userPosition: 3, totalUsers: 8)

        mockCompetitionManager.return_competitionOverviews = [competition.competitionId: competition]
        await waitUntil(vm.currentAlertCompetition != nil)

        XCTAssertEqual(vm.endVariant, .bronze)
    }

    func test_endVariant_midPack() async {
        let vm = makeVM()
        let competition = makeArchivedCompetition(userPosition: 5, totalUsers: 8)

        mockCompetitionManager.return_competitionOverviews = [competition.competitionId: competition]
        await waitUntil(vm.currentAlertCompetition != nil)

        XCTAssertEqual(vm.endVariant, .midPack)
    }

    func test_endVariant_lastPlace() async {
        let vm = makeVM()
        let competition = makeArchivedCompetition(userPosition: 8, totalUsers: 8)

        mockCompetitionManager.return_competitionOverviews = [competition.competitionId: competition]
        await waitUntil(vm.currentAlertCompetition != nil)

        XCTAssertEqual(vm.endVariant, .last)
    }

    func test_userPositionOrdinal_correctFormat() async {
        let vm = makeVM()
        let competition = makeArchivedCompetition(userPosition: 2, totalUsers: 5)

        mockCompetitionManager.return_competitionOverviews = [competition.competitionId: competition]
        await waitUntil(vm.currentAlertCompetition != nil)

        XCTAssertEqual(vm.userPositionOrdinal, "2nd")
    }

    // MARK: - Derived stats (daily summaries)

    /// Seeds daily summaries on the mock and triggers the loader. The VM fetches
    /// summaries inside `showNextIfNeeded` via an unawaited Task, so we poll until
    /// it lands.
    private func seedSummariesAndShow(_ summaries: [DailySummary], userPosition: Int = 5, totalUsers: Int = 8) async -> CompetitionEndAlertViewModel {
        let details = UserCompetitionDailyDetails(
            userId: "test_user",
            competitionId: UUID(),
            dailySummaries: summaries)
        mockCompetitionManager.return_getUserCompetitionDetails = details

        let vm = makeVM()
        let competition = makeArchivedCompetition(userPosition: userPosition, totalUsers: totalUsers)
        mockCompetitionManager.return_competitionOverviews = [competition.competitionId: competition]
        await waitUntil(vm.dailySummaries.count == summaries.count)
        return vm
    }

    func test_daysClosedAllRings_countsOnlyDaysWithAllRings() async {
        let summaries = [
            DailySummary(caloriesBurned: 500, caloriesGoal: 400,
                         exerciseTime: 40, exerciseTimeGoal: 30,
                         standTime: 12, standTimeGoal: 12, points: 300),
            DailySummary(caloriesBurned: 200, caloriesGoal: 400,
                         exerciseTime: 40, exerciseTimeGoal: 30,
                         standTime: 12, standTimeGoal: 12, points: 220),
            DailySummary(caloriesBurned: 500, caloriesGoal: 400,
                         exerciseTime: 40, exerciseTimeGoal: 30,
                         standTime: 12, standTimeGoal: 12, points: 300),
        ]
        let vm = await seedSummariesAndShow(summaries)

        XCTAssertEqual(vm.daysClosedAllRings, 2)
    }

    func test_moveRingStreak_findsLongestConsecutiveRun() async {
        let day = TimeInterval(86_400)
        let summaries = [
            // chronological: closed, closed, missed, closed, closed, closed → streak 3
            DailySummary(date: Date().addingTimeInterval(-day * 5),
                         caloriesBurned: 500, caloriesGoal: 400, points: 100),
            DailySummary(date: Date().addingTimeInterval(-day * 4),
                         caloriesBurned: 500, caloriesGoal: 400, points: 100),
            DailySummary(date: Date().addingTimeInterval(-day * 3),
                         caloriesBurned: 200, caloriesGoal: 400, points: 50),
            DailySummary(date: Date().addingTimeInterval(-day * 2),
                         caloriesBurned: 500, caloriesGoal: 400, points: 100),
            DailySummary(date: Date().addingTimeInterval(-day),
                         caloriesBurned: 500, caloriesGoal: 400, points: 100),
            DailySummary(date: Date(),
                         caloriesBurned: 500, caloriesGoal: 400, points: 100),
        ]
        let vm = await seedSummariesAndShow(summaries)

        XCTAssertEqual(vm.moveRingStreak, 3)
    }

    func test_moveRingStreak_zeroWhenNoClosures() async {
        let summaries = [
            DailySummary(caloriesBurned: 100, caloriesGoal: 400, points: 50),
            DailySummary(caloriesBurned: 200, caloriesGoal: 400, points: 80),
        ]
        let vm = await seedSummariesAndShow(summaries)

        XCTAssertEqual(vm.moveRingStreak, 0)
    }

    func test_bestDay_returnsHighestPointsDay() async {
        let topDate = Date().addingTimeInterval(-86_400)
        let summaries = [
            DailySummary(date: Date(), points: 100),
            DailySummary(date: topDate, points: 400),
            DailySummary(date: Date().addingTimeInterval(-86_400 * 2), points: 250),
        ]
        let vm = await seedSummariesAndShow(summaries)

        XCTAssertNotNil(vm.bestDay)
        XCTAssertEqual(vm.bestDay?.date, topDate)
        XCTAssertEqual(vm.bestDay?.points, 400)
    }

    func test_bestDay_nilWhenNoSummaries() async {
        let vm = makeVM()
        XCTAssertNil(vm.bestDay)
    }

    func test_winner_returnsFirstPlaceFinisher() async {
        let vm = makeVM()
        let competition = makeArchivedCompetition(userPosition: 3, totalUsers: 5)
        mockCompetitionManager.return_competitionOverviews = [competition.competitionId: competition]
        await waitUntil(vm.currentAlertCompetition != nil)

        let winner = vm.winner
        XCTAssertNotNil(winner)
        // makeArchivedCompetition assigns descending points by index (totalUsers - i) * 100,
        // so user_0 has the highest score.
        XCTAssertEqual(winner?.userId, "other_user_0")
    }

    func test_gapToFirst_formatsPointsBehindWinner() async {
        let vm = makeVM()
        let competition = makeArchivedCompetition(userPosition: 2, totalUsers: 5)
        mockCompetitionManager.return_competitionOverviews = [competition.competitionId: competition]
        await waitUntil(vm.currentAlertCompetition != nil)

        // Winner has (5-0)*100=500, position 2 has (5-1)*100=400 → gap is 100
        XCTAssertEqual(vm.gapToFirst, "100 pts")
    }

    func test_gapToFirst_nilWhenUserIsWinner() async {
        let vm = makeVM()
        let competition = makeArchivedCompetition(userPosition: 1, totalUsers: 5)
        mockCompetitionManager.return_competitionOverviews = [competition.competitionId: competition]
        await waitUntil(vm.currentAlertCompetition != nil)

        XCTAssertNil(vm.gapToFirst)
    }

    func test_totalDisplay_fallsBackToCompetitionRowWhenSummariesEmpty() async {
        let vm = makeVM()
        let competition = makeArchivedCompetition(userPosition: 2, totalUsers: 5)
        mockCompetitionManager.return_competitionOverviews = [competition.competitionId: competition]
        await waitUntil(vm.currentAlertCompetition != nil)

        // No summaries seeded → loader will error from the mock and dailySummaries stays empty.
        // The fallback path reads from currentResults: user at position 2 has 400 points.
        XCTAssertEqual(vm.totalDisplay, "400 pts")
    }

    func test_totalDisplay_dashWhenNoData() async {
        mockAuthManager.loggedInUserId = "unknown_user"
        let vm = CompetitionEndAlertViewModel(
            competitionManager: mockCompetitionManager,
            authenticationManager: mockAuthManager,
            userDefaults: testUserDefaults
        )
        let competition = makeArchivedCompetition(userPosition: 1, totalUsers: 5)
        mockCompetitionManager.return_competitionOverviews = [competition.competitionId: competition]
        await waitUntil(vm.currentAlertCompetition != nil)

        XCTAssertEqual(vm.totalDisplay, "—")
    }

    func test_publisherUpdate_whileAlertShowing_doesNotOverwrite() async {
        let vm = makeVM()
        let comp1 = makeArchivedCompetition(id: UUID(), name: "First", userPosition: 1)

        mockCompetitionManager.return_competitionOverviews = [comp1.competitionId: comp1]
        await waitUntil(vm.currentAlertCompetition != nil)
        XCTAssertNotNil(vm.currentAlertCompetition)
        let firstCompetitionId = vm.currentAlertCompetition?.competitionId

        // Emit a new value while the first alert is still showing
        let comp2 = makeArchivedCompetition(id: UUID(), name: "Second", userPosition: 2)
        mockCompetitionManager.return_competitionOverviews = [
            comp1.competitionId: comp1,
            comp2.competitionId: comp2
        ]
        // Poll until the pipeline has delivered the second update (at which point the VM will
        // have returned early, leaving comp1 as the active alert).
        await waitUntil(vm.currentAlertCompetition?.competitionId == firstCompetitionId)

        // Current alert should not have changed
        XCTAssertEqual(vm.currentAlertCompetition?.competitionId, firstCompetitionId)
    }

    // MARK: - Podium sheet (Direction B) presentation model

    func test_endOutcome_firstPlace_won() async {
        let vm = makeVM()
        let competition = makeArchivedCompetition(userPosition: 1, totalUsers: 6)
        mockCompetitionManager.return_competitionOverviews = [competition.competitionId: competition]
        await waitUntil(vm.currentAlertCompetition != nil)

        XCTAssertEqual(vm.endOutcome, .won)
    }

    func test_endOutcome_midPack_mid() async {
        let vm = makeVM()
        let competition = makeArchivedCompetition(userPosition: 2, totalUsers: 6)
        mockCompetitionManager.return_competitionOverviews = [competition.competitionId: competition]
        await waitUntil(vm.currentAlertCompetition != nil)

        // 2nd of 6 is neither first nor last → mid.
        XCTAssertEqual(vm.endOutcome, .mid)
    }

    func test_endOutcome_lastPlace_last() async {
        let vm = makeVM()
        let competition = makeArchivedCompetition(userPosition: 6, totalUsers: 6)
        mockCompetitionManager.return_competitionOverviews = [competition.competitionId: competition]
        await waitUntil(vm.currentAlertCompetition != nil)

        XCTAssertEqual(vm.endOutcome, .last)
    }

    func test_userPlacementAndMemberCount() async {
        let vm = makeVM()
        let competition = makeArchivedCompetition(userPosition: 4, totalUsers: 6)
        mockCompetitionManager.return_competitionOverviews = [competition.competitionId: competition]
        await waitUntil(vm.currentAlertCompetition != nil)

        XCTAssertEqual(vm.userPlacement, 4)
        XCTAssertEqual(vm.memberCount, 6)
    }

    func test_isUserOnPodium_trueForTopThree() async {
        let vm = makeVM()
        let competition = makeArchivedCompetition(userPosition: 3, totalUsers: 6)
        mockCompetitionManager.return_competitionOverviews = [competition.competitionId: competition]
        await waitUntil(vm.currentAlertCompetition != nil)

        XCTAssertTrue(vm.isUserOnPodium)
    }

    func test_isUserOnPodium_falseForMidPack() async {
        let vm = makeVM()
        let competition = makeArchivedCompetition(userPosition: 4, totalUsers: 6)
        mockCompetitionManager.return_competitionOverviews = [competition.competitionId: competition]
        await waitUntil(vm.currentAlertCompetition != nil)

        XCTAssertFalse(vm.isUserOnPodium)
    }

    func test_headlineAccent_perOutcome() async {
        let vm = makeVM()

        let won = makeArchivedCompetition(id: UUID(), name: "A", userPosition: 1, totalUsers: 6)
        mockCompetitionManager.return_competitionOverviews = [won.competitionId: won]
        await waitUntil(vm.currentAlertCompetition != nil)
        XCTAssertEqual(vm.headlineAccent, "You won.")
        dismissAndFinish(vm)

        let mid = makeArchivedCompetition(id: UUID(), name: "B", userPosition: 3, totalUsers: 6)
        mockCompetitionManager.return_competitionOverviews = [mid.competitionId: mid]
        await waitUntil(vm.currentAlertCompetition != nil)
        XCTAssertEqual(vm.headlineAccent, "On the podium.")
        dismissAndFinish(vm)

        let lower = makeArchivedCompetition(id: UUID(), name: "D", userPosition: 4, totalUsers: 6)
        mockCompetitionManager.return_competitionOverviews = [lower.competitionId: lower]
        await waitUntil(vm.currentAlertCompetition != nil)
        XCTAssertEqual(vm.headlineAccent, "Strong showing.")
        dismissAndFinish(vm)

        let last = makeArchivedCompetition(id: UUID(), name: "C", userPosition: 6, totalUsers: 6)
        mockCompetitionManager.return_competitionOverviews = [last.competitionId: last]
        await waitUntil(vm.currentAlertCompetition != nil)
        XCTAssertEqual(vm.headlineAccent, "Every day counts.")
    }

    func test_outcomeSubline_lastIncludesDayCount() async {
        let vm = makeVM()
        // Competition spans 7 days (start -8d, end -1d).
        let competition = makeArchivedCompetition(userPosition: 6, totalUsers: 6)
        mockCompetitionManager.return_competitionOverviews = [competition.competitionId: competition]
        await waitUntil(vm.currentAlertCompetition != nil)

        XCTAssertTrue(vm.outcomeSubline.contains("7 days"), "Expected day count in '\(vm.outcomeSubline)'")
        XCTAssertTrue(vm.outcomeSubline.contains("never quit"))
    }

    func test_outcomeSubline_midPack_saysHowCloseItWas() async {
        // 8 users score 800, 700, ... 100.
        let cases: [(position: Int, subline: String)] = [
            (2, "100 pts behind User."),
            (3, "You earned that spot."),
            (6, "300 pts from the podium."),
        ]
        for testCase in cases {
            publish([]) // A new view model starts from whatever was last published
            let vm = makeVM()
            publish([makeArchivedCompetition(userPosition: testCase.position, totalUsers: 8)])
            await waitUntil(vm.isPresentingResults)
            XCTAssertEqual(vm.outcomeSubline, testCase.subline)
        }
    }

    func test_podiumEntries_returnsTopThreeInOrder() async {
        let vm = makeVM()
        // User is 4th, so they should NOT appear in the podium (top 3 only).
        let competition = makeArchivedCompetition(userPosition: 4, totalUsers: 6)
        mockCompetitionManager.return_competitionOverviews = [competition.competitionId: competition]
        await waitUntil(vm.currentAlertCompetition != nil)

        let podium = vm.podiumEntries
        XCTAssertEqual(podium.count, 3)
        XCTAssertEqual(podium.map { $0.position }, [1, 2, 3])
        // Descending points: (6-0)*100=600, 500, 400.
        XCTAssertEqual(podium.map { $0.points }, [600, 500, 400])
        XCTAssertFalse(podium.contains { $0.isCurrentUser })
    }

    func test_podiumEntries_flagsCurrentUserWhenOnPodium() async {
        let vm = makeVM()
        let competition = makeArchivedCompetition(userPosition: 1, totalUsers: 6)
        mockCompetitionManager.return_competitionOverviews = [competition.competitionId: competition]
        await waitUntil(vm.currentAlertCompetition != nil)

        let podium = vm.podiumEntries
        XCTAssertEqual(podium.first(where: { $0.isCurrentUser })?.position, 1)
    }

    func test_userScoreValue_formatsPointsWithoutSuffix() async {
        let vm = makeVM()
        let competition = makeArchivedCompetition(userPosition: 2, totalUsers: 6)
        mockCompetitionManager.return_competitionOverviews = [competition.competitionId: competition]
        await waitUntil(vm.currentAlertCompetition != nil)

        // Position 2 of 6 → (6-1)*100 = 500, no unit suffix.
        XCTAssertEqual(vm.userScoreValue, "500")
    }

    func test_unitTagText_defaultsToPTS() async {
        let vm = makeVM()
        let competition = makeArchivedCompetition(userPosition: 1, totalUsers: 6)
        mockCompetitionManager.return_competitionOverviews = [competition.competitionId: competition]
        await waitUntil(vm.currentAlertCompetition != nil)

        XCTAssertEqual(vm.unitTagText, "PTS")
    }

    // MARK: - Share

    func test_shareText_win_includesTrophyAndPlacement() async {
        let vm = makeVM()
        let competition = makeArchivedCompetition(name: "Step Showdown", userPosition: 1, totalUsers: 6)
        mockCompetitionManager.return_competitionOverviews = [competition.competitionId: competition]
        await waitUntil(vm.currentAlertCompetition != nil)

        let text = vm.shareText
        XCTAssertTrue(text.contains("🏆"), "Expected trophy in '\(text)'")
        XCTAssertTrue(text.contains("1st of 6"))
        XCTAssertTrue(text.contains("Step Showdown"))
        XCTAssertTrue(text.contains("Fit with Friends"))
    }

    func test_shareText_midPack_noTrophy() async {
        let vm = makeVM()
        let competition = makeArchivedCompetition(name: "Step Showdown", userPosition: 3, totalUsers: 6)
        mockCompetitionManager.return_competitionOverviews = [competition.competitionId: competition]
        await waitUntil(vm.currentAlertCompetition != nil)

        let text = vm.shareText
        XCTAssertFalse(text.contains("🏆"))
        XCTAssertTrue(text.contains("3rd of 6"))
    }

    func test_shareText_last_includesDayCount() async {
        let vm = makeVM()
        let competition = makeArchivedCompetition(name: "Step Showdown", userPosition: 6, totalUsers: 6)
        mockCompetitionManager.return_competitionOverviews = [competition.competitionId: competition]
        await waitUntil(vm.currentAlertCompetition != nil)

        let text = vm.shareText
        XCTAssertTrue(text.contains("7 days"), "Expected day count in '\(text)'")
        XCTAssertTrue(text.contains("never quit"))
    }

    func test_appStoreURL_isValid() {
        XCTAssertNotNil(URL(string: CompetitionEndAlertViewModel.appStoreURL))
        XCTAssertTrue(CompetitionEndAlertViewModel.appStoreURL.contains("apps.apple.com"))
    }

    func test_shareCard_rendersNonNilImage() {
        // Smoke test: the share card builds and rasterizes via ImageRenderer for each outcome.
        let entries = [
            CompetitionEndAlertViewModel.PodiumEntry(position: 1, firstName: "You", displayName: "You", points: 612, isCurrentUser: true),
            CompetitionEndAlertViewModel.PodiumEntry(position: 2, firstName: "Alice", displayName: "Alice Chen", points: 580, isCurrentUser: false),
            CompetitionEndAlertViewModel.PodiumEntry(position: 3, firstName: "Marcus", displayName: "Marcus Lee", points: 512, isCurrentUser: false),
        ]
        for outcome in [CompetitionEndAlertViewModel.EndOutcome.won, .mid, .last] {
            let card = CompetitionShareCardView(
                outcome: outcome,
                competitionName: "Saturday Step Showdown",
                accent: "You won.",
                entries: entries,
                scoringUnit: .points,
                placement: 1,
                youFinishedTitle: "You finished 1st of 6",
                subline: "First place is yours.",
                score: "612",
                unitTag: "PTS"
            )
            let renderer = ImageRenderer(content: card.environment(\.colorScheme, .light))
            renderer.scale = 3
            XCTAssertNotNil(renderer.uiImage, "Share card failed to render for outcome \(outcome)")
        }
    }
}

// MARK: - Holding results while another sheet is up

/// Stand-in for the homepage sheets, so tests can say when a sheet is up.
private final class TestPresentationBlocker: IPresentationBlocker {
    let subject: CurrentValueSubject<Bool, Never>

    init(blocked: Bool) {
        subject = CurrentValueSubject(blocked)
    }

    var isBlockingPresentation: Bool { subject.value }
    var isBlockingPresentationPublisher: AnyPublisher<Bool, Never> { subject.eraseToAnyPublisher() }
}

extension CompetitionEndAlertViewModelTests {
    private func makeVM(blocker: IPresentationBlocker,
                        ratingRequestDelay: TimeInterval = 1) -> CompetitionEndAlertViewModel {
        mockAuthManager.loggedInUserId = "test_user"
        return CompetitionEndAlertViewModel(
            competitionManager: mockCompetitionManager,
            authenticationManager: mockAuthManager,
            userDefaults: testUserDefaults,
            presentationBlocker: blocker,
            ratingRequestDelay: ratingRequestDelay
        )
    }

    // MARK: Rating request

    /// Long enough for a request to have fired with the 0.1 s delay these tests use.
    private func waitPastRatingDelay() async {
        try? await Task.sleep(nanoseconds: 500_000_000)
    }

    func test_rating_requestedOnceAfterResultsAreGone() async {
        let vm = makeVM(blocker: TestPresentationBlocker(blocked: false), ratingRequestDelay: 0.1)
        publish([makeArchivedCompetition(userPosition: 3)])
        await waitUntil(vm.isPresentingResults)

        // Closing isn't enough: the sheet has to have finished animating out
        vm.dismissCurrent()
        await waitPastRatingDelay()
        XCTAssertEqual(vm.ratingRequestCount, 0)

        vm.resultsSheetDidDismiss()
        XCTAssertEqual(vm.ratingRequestCount, 0, "Waits for the home screen to be back")
        await waitUntil(vm.ratingRequestCount > 0)
        await waitPastRatingDelay()
        XCTAssertEqual(vm.ratingRequestCount, 1)
    }

    func test_rating_recapRequestsOnce() async {
        let vm = makeVM(blocker: TestPresentationBlocker(blocked: false), ratingRequestDelay: 0.1)
        publish([makeArchivedCompetition(userPosition: 1), makeArchivedCompetition(userPosition: 2)])
        await waitUntil(vm.isPresentingResults)

        dismissAndFinish(vm)
        await waitUntil(vm.ratingRequestCount > 0)
        await waitPastRatingDelay()
        XCTAssertEqual(vm.ratingRequestCount, 1)
    }

    func test_rating_notRequestedWithoutResults() async {
        let blocker = TestPresentationBlocker(blocked: true)
        let vm = makeVM(blocker: blocker, ratingRequestDelay: 0.1)
        publish([makeCompetition(state: .notStartedOrActive)])

        blocker.subject.send(false)
        await waitPastRatingDelay()
        XCTAssertEqual(vm.ratingRequestCount, 0)
    }

    /// Rematch and full standings ask for their sheet before the results sheet reports it's gone.
    func test_rating_skippedWhenAnotherSheetFollows() async {
        let blocker = TestPresentationBlocker(blocked: false)
        let vm = makeVM(blocker: blocker, ratingRequestDelay: 0.1)
        publish([makeArchivedCompetition(userPosition: 2)])
        await waitUntil(vm.isPresentingResults)

        vm.dismissCurrent()
        blocker.subject.send(true)
        vm.resultsSheetDidDismiss()
        await waitPastRatingDelay()
        XCTAssertEqual(vm.ratingRequestCount, 0)

        blocker.subject.send(false)
        await waitPastRatingDelay()
        XCTAssertEqual(vm.ratingRequestCount, 0, "Closing that sheet doesn't bring the request back")
    }

    func test_rating_skippedWhenASheetOpensDuringTheDelay() async {
        let blocker = TestPresentationBlocker(blocked: false)
        let vm = makeVM(blocker: blocker, ratingRequestDelay: 0.3)
        publish([makeArchivedCompetition(userPosition: 2)])
        await waitUntil(vm.isPresentingResults)

        dismissAndFinish(vm)
        blocker.subject.send(true)
        await waitPastRatingDelay()
        XCTAssertEqual(vm.ratingRequestCount, 0)
    }

    func test_rating_waitsForResultsThatArriveMeanwhile() async {
        let vm = makeVM(blocker: TestPresentationBlocker(blocked: false), ratingRequestDelay: 0.1)
        let first = makeArchivedCompetition(name: "First", userPosition: 2)
        let second = makeArchivedCompetition(name: "Second", userPosition: 3)
        publish([first])
        await waitUntil(vm.isPresentingResults)
        publish([first, second])
        await waitPastRatingDelay()

        // The second result takes over as soon as the first popup is gone
        dismissAndFinish(vm)
        XCTAssertTrue(vm.isPresentingResults)
        await waitPastRatingDelay()
        XCTAssertEqual(vm.ratingRequestCount, 0)

        dismissAndFinish(vm)
        await waitUntil(vm.ratingRequestCount > 0)
        XCTAssertEqual(vm.ratingRequestCount, 1)
    }

    func test_rating_recapThatClosesForStandingsWaitsForDone() async {
        let blocker = TestPresentationBlocker(blocked: false)
        let vm = makeVM(blocker: blocker, ratingRequestDelay: 0.1)
        publish([makeArchivedCompetition(userPosition: 2), makeArchivedCompetition(userPosition: 3)])
        await waitUntil(vm.isPresentingResults)

        vm.closeForStandings()
        blocker.subject.send(true)
        vm.resultsSheetDidDismiss()
        blocker.subject.send(false)
        await waitUntil(vm.isPresentingResults)
        await waitPastRatingDelay()
        XCTAssertTrue(vm.isPresentingResults, "The recap comes back")
        XCTAssertEqual(vm.ratingRequestCount, 0)

        dismissAndFinish(vm)
        await waitUntil(vm.ratingRequestCount > 0)
        XCTAssertEqual(vm.ratingRequestCount, 1)
    }

    func test_blockedAtLaunch_holdsResultsUntilUnblocked() async {
        let blocker = TestPresentationBlocker(blocked: true)
        let vm = makeVM(blocker: blocker)
        let competition = makeArchivedCompetition(userPosition: 2)

        mockCompetitionManager.return_competitionOverviews = [competition.competitionId: competition]
        await waitUntil(vm.currentEndCompetition != nil, timeout: 0.5)
        XCTAssertNil(vm.currentEndCompetition, "Results must not be presented over another sheet")

        blocker.subject.send(false)
        await waitUntil(vm.currentEndCompetition != nil)
        XCTAssertEqual(vm.currentEndCompetition?.competitionId, competition.competitionId)
    }

    func test_blockedAfterFirstResult_holdsNextResultUntilUnblocked() async {
        let blocker = TestPresentationBlocker(blocked: false)
        let vm = makeVM(blocker: blocker)
        let comp1 = makeArchivedCompetition(name: "First", userPosition: 2)
        let comp2 = makeArchivedCompetition(name: "Second", userPosition: 3)

        publish([comp1])
        await waitUntil(vm.isPresentingResults)
        XCTAssertTrue(vm.isPresentingResults)

        blocker.subject.send(true)
        await waitUntil(vm.isPresentationBlocked)
        publish([comp1, comp2])
        dismissAndFinish(vm)
        XCTAssertFalse(vm.isPresentingResults)

        await waitUntil(vm.isPresentingResults, timeout: 0.5)
        XCTAssertFalse(vm.isPresentingResults)

        blocker.subject.send(false)
        await waitUntil(vm.isPresentingResults)
        XCTAssertEqual(vm.currentEndCompetition?.competitionId, comp2.competitionId)
    }

    func test_blockedAtLaunch_severalResults_showOneRecapOnceUnblocked() async {
        let blocker = TestPresentationBlocker(blocked: true)
        let vm = makeVM(blocker: blocker)
        publish([makeArchivedCompetition(userPosition: 1),
                 makeArchivedCompetition(userPosition: 3),
                 makeArchivedCompetition(userPosition: 4)])
        await waitUntil(vm.isPresentingResults, timeout: 0.6)
        XCTAssertFalse(vm.isPresentingResults, "Results must not be presented over another sheet")
        XCTAssertFalse(vm.shouldShowConfetti)

        blocker.subject.send(false)
        await waitUntil(vm.isPresentingResults)
        XCTAssertEqual(vm.recapCompetitions.count, 3)
    }

    func test_repeatedPublishesWhileBlocked_queueEachResultOnce() async {
        let blocker = TestPresentationBlocker(blocked: true)
        let vm = makeVM(blocker: blocker)
        let competition = makeArchivedCompetition(userPosition: 2)

        // Overviews get re-published on every refresh (for example each time the app comes forward)
        mockCompetitionManager.return_competitionOverviews = [competition.competitionId: competition]
        mockCompetitionManager.return_competitionOverviews = [competition.competitionId: competition]
        mockCompetitionManager.return_competitionOverviews = [competition.competitionId: competition]
        await waitUntil(false, timeout: 0.3)

        blocker.subject.send(false)
        await waitUntil(vm.currentEndCompetition != nil)
        XCTAssertNotNil(vm.currentEndCompetition)

        dismissAndFinish(vm)
        await waitUntil(vm.currentEndCompetition != nil, timeout: 0.5)
        XCTAssertNil(vm.currentEndCompetition, "The same competition should only be shown once")
    }

    func test_blockedDuringConfettiLeadIn_waitsAndThenShows() async {
        let blocker = TestPresentationBlocker(blocked: false)
        let vm = makeVM(blocker: blocker)
        let competition = makeArchivedCompetition(userPosition: 1)

        mockCompetitionManager.return_competitionOverviews = [competition.competitionId: competition]
        await waitUntil(vm.shouldShowConfetti)
        XCTAssertNil(vm.currentEndCompetition, "Still in the confetti lead-in")

        blocker.subject.send(true)
        await waitUntil(vm.currentEndCompetition != nil, timeout: 0.8)
        XCTAssertNil(vm.currentEndCompetition)
        XCTAssertFalse(vm.shouldShowConfetti)

        blocker.subject.send(false)
        await waitUntil(vm.currentEndCompetition != nil)
        XCTAssertEqual(vm.currentEndCompetition?.competitionId, competition.competitionId)
    }

    // MARK: Health access prompt (real homepage sheet view model)

    func test_healthPromptAtLaunch_holdsResultsUntilPromptFinishesDismissing() async {
        let healthKitManager = MockHealthKitManager()
        healthKitManager.shouldPromptUser = true
        let sheetViewModel = HomepageSheetViewModel(appProtocolHandler: MockAppProtocolHandler(),
                                                    healthKitManager: healthKitManager)
        let vm = makeVM(blocker: sheetViewModel)
        let competition = makeArchivedCompetition(userPosition: 2)

        mockCompetitionManager.return_competitionOverviews = [competition.competitionId: competition]
        await waitUntil(vm.currentEndCompetition != nil, timeout: 0.5)
        XCTAssertNil(vm.currentEndCompetition, "Old results must not knock the health access prompt off screen")

        // The user grants access: the prompt is told to close but is still animating out
        sheetViewModel.updateState(sheet: .permissionPrompt, state: false)
        await waitUntil(vm.currentEndCompetition != nil, timeout: 0.5)
        XCTAssertNil(vm.currentEndCompetition, "Wait until the prompt has fully dismissed")

        // SwiftUI calls the sheet's onDismiss once it's gone
        sheetViewModel.dismissCurrentSheet()
        await waitUntil(vm.currentEndCompetition != nil)
        XCTAssertEqual(vm.currentEndCompetition?.competitionId, competition.competitionId)
    }

    func test_noHealthPrompt_resultsShowRightAway() async {
        let sheetViewModel = HomepageSheetViewModel(appProtocolHandler: MockAppProtocolHandler(),
                                                    healthKitManager: MockHealthKitManager())
        let vm = makeVM(blocker: sheetViewModel)
        let competition = makeArchivedCompetition(userPosition: 2)

        mockCompetitionManager.return_competitionOverviews = [competition.competitionId: competition]
        await waitUntil(vm.currentEndCompetition != nil)
        XCTAssertEqual(vm.currentEndCompetition?.competitionId, competition.competitionId)
    }

    func test_dismissThenShowAnotherSheet_keepsResultsHeld() async {
        let sheetViewModel = HomepageSheetViewModel(appProtocolHandler: MockAppProtocolHandler(),
                                                    healthKitManager: MockHealthKitManager())
        sheetViewModel.updateState(sheet: .settings, state: true)
        XCTAssertTrue(sheetViewModel.isBlockingPresentation)

        sheetViewModel.dismissCurrentSheet(thenShow: .createCompetition)
        XCTAssertTrue(sheetViewModel.isBlockingPresentation)

        sheetViewModel.dismissCurrentSheet()
        XCTAssertFalse(sheetViewModel.isBlockingPresentation)
    }
}

// MARK: - Share on a competition's own page

@MainActor
final class CompetitionDetailShareTests: XCTestCase {
    private var mockCompetitionManager: MockCompetitionManager!
    private var viewModel: CompetitionDetailViewModel!

    override func setUp() {
        super.setUp()
        mockCompetitionManager = MockCompetitionManager()
        // The invite is there to be had, so a test fails if a finished competition offers it.
        mockCompetitionManager.return_competitionAdminDetail = CompetitionAdminDetails(competitionAccessToken: "INVITE_TOKEN")
        let mockAuthManager = MockAuthenticationManager()
        mockAuthManager.loggedInUserId = "test_user"
        viewModel = CompetitionDetailViewModel(authenticationManager: mockAuthManager,
                                               competitionManager: mockCompetitionManager,
                                               serverEnvironmentManager: MockServerEnvironmentManager())
    }

    override func tearDown() {
        viewModel = nil
        mockCompetitionManager = nil
        super.tearDown()
    }

    /// Three people, with the test user in second place unless they lead.
    private func makeCompetition(endsInDays: Double,
                                 state: CompetitionState,
                                 isUserAdmin: Bool,
                                 userLeads: Bool = false) -> CompetitionOverview {
        CompetitionOverview(
            name: "Step Showdown",
            start: Date(timeIntervalSinceNow: 86400 * (endsInDays - 7)),
            end: Date(timeIntervalSinceNow: 86400 * endsInDays),
            currentResults: [
                UserCompetitionPoints(userId: "test_user", firstName: "Test", lastName: "User", total: userLeads ? 500 : 300, today: 0),
                UserCompetitionPoints(userId: "other_1", firstName: "Alice", lastName: "Chen", total: 400, today: 0),
                UserCompetitionPoints(userId: "other_2", firstName: "Marcus", lastName: "Lee", total: 200, today: 0)
            ],
            isUserAdmin: isUserAdmin,
            competitionState: state
        )
    }

    private func assertSharesResults(isUserAdmin: Bool, file: StaticString = #filePath, line: UInt = #line) async throws {
        let competition = makeCompetition(endsInDays: -3, state: .archived, isUserAdmin: isUserAdmin)

        await viewModel.share(competition, displayScale: 2)

        let items = try XCTUnwrap(viewModel.shareContent?.items, "Share offered nothing", file: file, line: line)
        XCTAssertEqual(items.compactMap { $0 as? UIImage }.count, 1, "Expected the results card", file: file, line: line)
        XCTAssertEqual(items.compactMap { $0 as? String },
                       ["I finished 2nd of 3 in Step Showdown on Fit with Friends. 💪"], file: file, line: line)
        XCTAssertEqual(items.compactMap { ($0 as? URL)?.absoluteString },
                       [CompetitionEndAlertViewModel.appStoreURL], "Expected no invite link", file: file, line: line)
        XCTAssertEqual(mockCompetitionManager.getCompetitionAdminDetailCallCount, 0, file: file, line: line)
    }

    func test_finishedCompetition_memberSharesResults() async throws {
        try await assertSharesResults(isUserAdmin: false)
    }

    func test_finishedCompetition_creatorSharesResultsNotInvite() async throws {
        try await assertSharesResults(isUserAdmin: true)
    }

    func test_finishedCompetition_sharesSameTextAsPopup() async throws {
        let competition = makeCompetition(endsInDays: -3, state: .archived, isUserAdmin: false, userLeads: true)

        await viewModel.share(competition, displayScale: 2)

        let text = viewModel.shareContent?.items.compactMap { $0 as? String }.first
        XCTAssertEqual(text, "🏆 I finished 1st of 3 in Step Showdown on Fit with Friends!")
    }

    func test_runningCompetition_creatorStillSharesInvite() async throws {
        let competition = makeCompetition(endsInDays: 3, state: .notStartedOrActive, isUserAdmin: true)

        await viewModel.share(competition, displayScale: 2)

        let items = try XCTUnwrap(viewModel.shareContent?.items)
        XCTAssertEqual(items.count, 1)
        let url = try XCTUnwrap(items.first as? URL)
        XCTAssertTrue(url.absoluteString.contains("INVITE_TOKEN"), "Expected the invite link, got \(url)")
        XCTAssertEqual(mockCompetitionManager.getCompetitionAdminDetailCallCount, 1)
    }

    func test_runningCompetition_failedInviteOpensNoShareSheet() async {
        mockCompetitionManager.return_competitionAdminDetail = nil
        let competition = makeCompetition(endsInDays: 3, state: .notStartedOrActive, isUserAdmin: true)

        await viewModel.share(competition, displayScale: 2)

        XCTAssertNil(viewModel.shareContent)
    }

    /// Between the end date and the final scores the standings can still change.
    func test_finishedButNotFinal_doesNotClaimAWin() async throws {
        let competition = makeCompetition(endsInDays: -0.5, state: .processingResults, isUserAdmin: false, userLeads: true)
        let result = CompetitionResult(competition: competition, userId: "test_user")

        XCTAssertEqual(result.outcome, .mid)
        XCTAssertEqual(result.eyebrow, "Results so far")
        XCTAssertEqual(result.headlineAccent, "In the lead.")
        XCTAssertEqual(result.finishedTitle, "1st of 3 so far")

        await viewModel.share(competition, displayScale: 2)
        let items = try XCTUnwrap(viewModel.shareContent?.items)
        XCTAssertEqual(items.compactMap { $0 as? UIImage }.count, 1)
        let text = try XCTUnwrap(items.compactMap { $0 as? String }.first)
        XCTAssertFalse(text.contains("finished"), "Claimed a final place in '\(text)'")
        XCTAssertEqual(mockCompetitionManager.getCompetitionAdminDetailCallCount, 0)
    }
}

// MARK: - Wording before and after the results are final

final class CompetitionResultWordingTests: XCTestCase {
    private func makeResult(state: CompetitionState, userPlace: Int) -> CompetitionResult {
        let results = (1...4).map { place in
            UserCompetitionPoints(userId: place == userPlace ? "test_user" : "other_\(place)",
                                  firstName: "User", lastName: "\(place)",
                                  total: Double(500 - place * 100), today: 0)
        }
        let competition = CompetitionOverview(name: "Step Showdown",
                                              start: Date(timeIntervalSinceNow: -86400 * 9),
                                              end: Date(timeIntervalSinceNow: -86400 * 2),
                                              currentResults: results,
                                              competitionState: state)
        return CompetitionResult(competition: competition, userId: "test_user")
    }

    func test_final_firstPlaceIsAWin() {
        let result = makeResult(state: .archived, userPlace: 1)

        XCTAssertTrue(result.won)
        XCTAssertTrue(result.rowSubtitle.hasPrefix("You won · Ended "), result.rowSubtitle)
        XCTAssertEqual(result.resultTitle, "Your final result")
        XCTAssertEqual(result.totalLabel, "Final total")
        XCTAssertEqual(result.standingsTitle, "Final standings")
        XCTAssertEqual(result.rematchTitle, "Defend your title")
        XCTAssertEqual(result.shareTitle, "Share your win")
    }

    func test_final_otherPlacesNameAWinner() {
        let result = makeResult(state: .archived, userPlace: 2)

        XCTAssertFalse(result.won)
        XCTAssertTrue(result.rowSubtitle.hasPrefix("2nd of 4 · Ended "), result.rowSubtitle)
        XCTAssertEqual(result.firstPlaceLabel, "Winner")
        XCTAssertEqual(result.rematchTitle, "Demand a rematch")
        XCTAssertEqual(result.shareTitle, "Share recap")
    }

    /// Covers both the gap before the server notices a competition ended, and the day it then
    /// spends waiting for late activity.
    func test_notFinal_nobodyHasWonYet() {
        for state in [CompetitionState.notStartedOrActive, .processingResults] {
            for (place, ordinal) in [(1, "1st"), (2, "2nd")] {
                let result = makeResult(state: state, userPlace: place)

                XCTAssertFalse(result.won)
                XCTAssertTrue(result.rowSubtitle.hasPrefix("\(ordinal) of 4 so far · Ended "), result.rowSubtitle)
                XCTAssertEqual(result.resultTitle, "Your result so far")
                XCTAssertEqual(result.totalLabel, "Total so far")
                XCTAssertEqual(result.firstPlaceLabel, "Leader")
                XCTAssertEqual(result.standingsTitle, "Standings so far")
                XCTAssertEqual(result.rematchTitle, "Start a rematch")
                XCTAssertEqual(result.shareTitle, "Share recap")
                XCTAssertEqual(result.subline, "The final scores are still coming in.")
            }
        }
    }

    func test_rowSubtitle_withoutPlacement_onlySaysWhenItEnded() {
        let competition = makeResult(state: .archived, userPlace: 1).competition
        let result = CompetitionResult(competition: competition, userId: "someone_else")
        XCTAssertTrue(result.rowSubtitle.hasPrefix("Ended "), result.rowSubtitle)
    }
}
