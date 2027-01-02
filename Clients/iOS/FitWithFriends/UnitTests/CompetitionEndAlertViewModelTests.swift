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
        XCTAssertEqual(vm.currentResult?.headline, "It's over.")
    }

    // MARK: - Dismiss Tests

    func test_dismissed_writesUserDefaultsKey() async {
        let vm = makeVM()
        let competition = makeArchivedCompetition(userPosition: 1)

        mockCompetitionManager.return_competitionOverviews = [competition.competitionId: competition]
        await waitUntil(vm.currentAlertCompetition != nil)

        let competitionId = competition.competitionId
        vm.dismissCurrent()

        XCTAssertTrue(testUserDefaults.bool(forKey: "hasSeenCompetitionEndAlert_\(competitionId.uuidString)"))
    }

    func test_dismissed_clearsCurrentAlert() async {
        let vm = makeVM()
        let competition = makeArchivedCompetition(userPosition: 1)

        mockCompetitionManager.return_competitionOverviews = [competition.competitionId: competition]
        await waitUntil(vm.currentAlertCompetition != nil)

        vm.dismissCurrent()
        XCTAssertNil(vm.currentAlertCompetition)
    }

    func test_dismissed_clearsConfetti() async {
        let vm = makeVM()
        let competition = makeArchivedCompetition(userPosition: 1)

        mockCompetitionManager.return_competitionOverviews = [competition.competitionId: competition]
        await waitUntil(vm.isPresentingResults)
        XCTAssertTrue(vm.shouldShowConfetti)

        vm.dismissCurrent()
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

        XCTAssertEqual(vm.recapResults.map(\.competition.competitionName), ["Old win", "Newest", "Middle"])
        XCTAssertEqual(vm.recapResults.map(\.won), [true, false, false])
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
        XCTAssertEqual(vm.currentResult?.placement, 3)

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

    func test_recap_lastOfThreeIsNotAPodiumFinish() async {
        let vm = makeVM()
        publish([makeArchivedCompetition(userPosition: 3, totalUsers: 3), makeArchivedCompetition(userPosition: 5)])
        await waitUntil(vm.isPresentingResults)

        XCTAssertEqual(vm.recapAccent, "Every day counts.")
        XCTAssertEqual(vm.shortRecapHeadline, "2 finished.")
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
        XCTAssertEqual(vm.olderResultsNote, "2 older results are under Finished on your home screen.")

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

    // MARK: - The user's numbers

    private func showResult(userPosition: Int, summaries: [DailySummary]) async -> CompetitionEndAlertViewModel {
        mockCompetitionManager.return_getUserCompetitionDetails = UserCompetitionDailyDetails(
            userId: "test_user", competitionId: UUID(), dailySummaries: summaries)
        let vm = makeVM()
        publish([makeArchivedCompetition(userPosition: userPosition, totalUsers: 5)])
        await waitUntil(vm.resultTexts != nil)
        return vm
    }

    private let closedDay = DailySummary(date: Date().addingTimeInterval(-86_400 * 3),
                                         caloriesBurned: 500, caloriesGoal: 400,
                                         exerciseTime: 40, exerciseTimeGoal: 30,
                                         standTime: 12, standTimeGoal: 12, points: 300)

    func test_resultTexts_winShowsTheTotal() async {
        let vm = await showResult(userPosition: 1, summaries: [closedDay])
        XCTAssertEqual(vm.resultTexts?.map(\.value), ["500", "1 of 8", "300"])
    }

    func test_resultTexts_otherPlacesShowTheStreakInstead() async {
        // Their total is in the podium or in their own row already
        let vm = await showResult(userPosition: 4, summaries: [closedDay])
        XCTAssertEqual(vm.resultTexts?.map(\.value), ["1 of 8", "1 day", "300"])
    }

    func test_resultTexts_nilWhenTheDaysDidNotLoad() async {
        let vm = makeVM()
        publish([makeArchivedCompetition(userPosition: 1)])
        await waitUntil(vm.isPresentingResults)
        XCTAssertNil(vm.resultTexts)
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
}

// MARK: - Holding results while another sheet is up

private extension CompetitionEndAlertViewModel {
    /// The competition on screen.
    var currentAlertCompetition: CompetitionOverview? { isPresentingResults ? currentEndCompetition : nil }
}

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
        sheetViewModel.updateState(sheet: .proUpgrade, state: true)
        XCTAssertTrue(sheetViewModel.isBlockingPresentation)

        sheetViewModel.dismissCurrentSheet(thenShow: .createCompetition)
        XCTAssertTrue(sheetViewModel.isBlockingPresentation)

        sheetViewModel.dismissCurrentSheet()
        XCTAssertFalse(sheetViewModel.isBlockingPresentation)
    }
}
