//
//  HomeRedesignViewModelTests.swift
//  FitWithFriends
//
//  Covers the pure derivations introduced by the home redesign:
//   - HomepageViewModel.todayRingsHeadline
//   - HomepageViewModel.todayActivityStrip
//   - HomepageViewModel.firstName (via competition roster lookup)
//   - HomepageViewModel.Sections
//

import SwiftUI
import XCTest
@testable import Fit_with_Friends

@MainActor
final class HomeRedesignViewModelTests: XCTestCase {
    private var mockCompetitionManager: MockCompetitionManager!
    private var mockAuthManager: MockAuthenticationManager!
    private var mockHealthKitManager: MockHealthKitManager!
    private var mockSubscriptionManager: MockSubscriptionManager!
    private var mockUserService: MockUserService!

    override func setUp() {
        super.setUp()
        mockCompetitionManager = MockCompetitionManager()
        mockCompetitionManager.return_competitionOverviews = [:]
        mockAuthManager = MockAuthenticationManager()
        mockHealthKitManager = MockHealthKitManager()
        mockSubscriptionManager = MockSubscriptionManager()
        mockUserService = MockUserService()
    }

    // MARK: - todayRingsHeadline

    func test_todayRingsHeadline_threeRingsClosed_celebrates() {
        let vm = makeHomepage()
        vm.todayActivitySummary = makeSummary(cal: 600, calGoal: 500, ex: 35, exGoal: 30, st: 12, stGoal: 12)

        XCTAssertTrue(vm.todayRingsHeadline.isCelebration)
        XCTAssertTrue(vm.todayRingsHeadline.prefix.contains("three"))
    }

    func test_todayRingsHeadline_twoRingsClosed_oneToGo() {
        let vm = makeHomepage()
        vm.todayActivitySummary = makeSummary(cal: 600, calGoal: 500, ex: 35, exGoal: 30, st: 4, stGoal: 12)

        XCTAssertTrue(vm.todayRingsHeadline.isCelebration)
        XCTAssertEqual(vm.todayRingsHeadline.prefix, "2 rings closed,")
    }

    func test_todayRingsHeadline_oneRingClosed_notCelebration() {
        let vm = makeHomepage()
        vm.todayActivitySummary = makeSummary(cal: 600, calGoal: 500, ex: 10, exGoal: 30, st: 4, stGoal: 12)

        XCTAssertFalse(vm.todayRingsHeadline.isCelebration)
    }

    func test_todayRingsHeadline_noRingsClosed_noneCelebration() {
        let vm = makeHomepage()
        vm.todayActivitySummary = makeSummary(cal: 100, calGoal: 500, ex: 5, exGoal: 30, st: 1, stGoal: 12)

        XCTAssertFalse(vm.todayRingsHeadline.isCelebration)
        XCTAssertTrue(vm.todayRingsHeadline.prefix.contains("No rings"))
    }

    func test_todayRingsHeadline_noSummary_safeFallback() {
        let vm = makeHomepage()
        vm.todayActivitySummary = nil

        XCTAssertFalse(vm.todayRingsHeadline.isCelebration)
        XCTAssertFalse(vm.todayRingsHeadline.prefix.isEmpty)
    }

    // MARK: - todayActivityStrip

    func test_todayActivityStrip_emptyWhenNoSummary() {
        let vm = makeHomepage()
        vm.todayActivitySummary = nil

        XCTAssertTrue(vm.todayActivityStrip.isEmpty)
    }

    func test_todayActivityStrip_hasRingItems() {
        let vm = makeHomepage()
        vm.todayActivitySummary = makeSummary(cal: 250, calGoal: 500, ex: 15, exGoal: 30, st: 6, stGoal: 12)

        let ids = vm.todayActivityStrip.map(\.id)
        XCTAssertEqual(ids, ["move", "exercise", "stand"])
    }

    func test_todayRingsProgress_readsTheRings() {
        let vm = makeHomepage()
        vm.todayActivitySummary = nil
        XCTAssertEqual(vm.todayRingsProgress, "")

        vm.todayActivitySummary = makeSummary(cal: 250, calGoal: 500, ex: 35, exGoal: 30, st: 6, stGoal: 12)
        XCTAssertEqual(vm.todayRingsProgress, "Move 250 of 500 cal, Exercise 35 of 30 min, Stand 6 of 12 hr")
    }

    // MARK: - firstName

    func test_firstName_pullsFromUserRowInCompetition() {
        mockAuthManager.loggedInUserId = "test_user"
        let competition = makeCompetitionWithUser(userId: "test_user", firstName: "Jordan")
        mockCompetitionManager.return_competitionOverviews = [competition.competitionId: competition]

        let vm = makeHomepage()
        vm.currentCompetitions = [competition]

        XCTAssertEqual(vm.firstName, "Jordan")
    }

    func test_firstName_nilWhenUserNotInAnyCompetition() {
        mockAuthManager.loggedInUserId = "test_user"
        let vm = makeHomepage()
        vm.currentCompetitions = []

        XCTAssertNil(vm.firstName)
    }

    // MARK: - HomepageViewModel.competitionsSection

    func test_competitionsSection_beforeFirstLoad_isLoading() async {
        mockCompetitionManager.overviewsLoadState = .loading
        let vm = makeHomepage()

        await deliverPublishedValues()
        XCTAssertEqual(vm.competitionsSection, .loading)
    }

    func test_competitionsSection_loadedWithNothing_isNoCompetitions() async {
        mockCompetitionManager.overviewsLoadState = .loaded
        let vm = makeHomepage()

        await deliverPublishedValues()
        XCTAssertEqual(vm.competitionsSection, .noCompetitions)
    }

    func test_competitionsSection_failedWithNothingToShow_isLoadFailed() async {
        mockCompetitionManager.overviewsLoadState = .failed
        let vm = makeHomepage()

        await deliverPublishedValues()
        XCTAssertEqual(vm.competitionsSection, .loadFailed)
    }

    func test_competitionsSection_failedWithEarlierCompetitions_keepsShowingThem() async {
        let comp = makeCompetitionWithUser(userId: "test_user", firstName: "Jordan")
        mockCompetitionManager.return_competitionOverviews = [comp.competitionId: comp]
        mockCompetitionManager.overviewsLoadState = .failed
        let vm = makeHomepage()

        await deliverPublishedValues()
        XCTAssertEqual(vm.competitionsSection, .competitions([comp]))
    }

    func test_competitionsSection_followsARetryThatWorks() async {
        mockCompetitionManager.overviewsLoadState = .failed
        let vm = makeHomepage()
        await deliverPublishedValues()
        XCTAssertEqual(vm.competitionsSection, .loadFailed)

        await vm.retryLoadingCompetitions()
        XCTAssertEqual(mockCompetitionManager.refreshCompetitionOverviewsCallCount, 1)

        mockCompetitionManager.overviewsLoadState = .loading
        await deliverPublishedValues()
        XCTAssertEqual(vm.competitionsSection, .loading)

        let comp = makeCompetitionWithUser(userId: "test_user", firstName: "Jordan")
        mockCompetitionManager.return_competitionOverviews = [comp.competitionId: comp]
        await deliverPublishedValues()
        XCTAssertEqual(vm.competitionsSection, .competitions([comp]))
    }

    /// Waits for values already published to reach the view model, which receives them on a
    /// later turn of the main queue.
    private func deliverPublishedValues() async {
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }
    }

    // MARK: - HomepageViewModel.greetingTitle / greetingSubtitle

    func test_greetingTitle_includesFirstNameWhenKnown() {
        mockAuthManager.loggedInUserId = "test_user"
        let comp = makeCompetitionWithUser(userId: "test_user", firstName: "Jordan")
        mockCompetitionManager.return_competitionOverviews = [comp.competitionId: comp]
        let vm = makeHomepage()
        vm.currentCompetitions = [comp]

        XCTAssertTrue(vm.greetingTitle.contains("Jordan"))
    }

    func test_greetingTitle_omitsNameWhenUnknown() {
        let vm = makeHomepage()
        vm.currentCompetitions = []

        // Greeting still has the salutation, just no name appended.
        XCTAssertFalse(vm.greetingTitle.contains(","))
    }

    func test_greetingSubtitle_isPrettyFormattedDate() {
        let vm = makeHomepage()
        let subtitle = vm.greetingSubtitle
        // Should contain the weekday and a 3-letter month abbreviation.
        XCTAssertFalse(subtitle.isEmpty)
        XCTAssertTrue(subtitle.contains(","))
    }

    // MARK: - CompetitionOverview.bucket

    func test_bucket_active_whenStartedAndNotEnded() {
        let comp = CompetitionOverview(start: Date().addingTimeInterval(-.xtDays(2)),
                                       end: Date().addingTimeInterval(.xtDays(2)))
        XCTAssertEqual(comp.bucket, .active)
    }

    func test_bucket_upcoming_whenNotStarted() {
        let comp = CompetitionOverview(start: Date().addingTimeInterval(.xtDays(2)),
                                       end: Date().addingTimeInterval(.xtDays(9)))
        XCTAssertEqual(comp.bucket, .upcoming)
    }

    func test_bucket_completed_whenEnded() {
        let comp = CompetitionOverview(start: Date().addingTimeInterval(-.xtDays(9)),
                                       end: Date().addingTimeInterval(-.xtDays(2)))
        XCTAssertEqual(comp.bucket, .completed)
    }

    // MARK: - Where competitions go

    private func competition(_ name: String, from start: Double, to end: Double) -> CompetitionOverview {
        CompetitionOverview(name: name, start: Date().addingTimeInterval(.xtDays(start)), end: Date().addingTimeInterval(.xtDays(end)))
    }

    func test_sections_everyActiveCompetitionIsABigCard_soonestToEndFirst() {
        let sections = HomepageViewModel.Sections(competitions: [
            competition("last", from: -2, to: 9), competition("soon", from: -2, to: 3), competition("middle", from: -5, to: 6),
            competition("next", from: 4, to: 9), competition("done", from: -9, to: -2)])
        XCTAssertEqual(sections.cards.map(\.competitionName), ["soon", "middle", "last"])
        XCTAssertEqual(sections.upcoming.map(\.competitionName), ["next"])
        XCTAssertEqual(sections.finished.map(\.competitionName), ["done"])
    }

    func test_sections_oneActive_isTheOnlyBigCard() {
        let sections = HomepageViewModel.Sections(competitions: [
            competition("next", from: 4, to: 9), competition("now", from: -2, to: 3)])
        XCTAssertEqual(sections.cards.map(\.competitionName), ["now"])
        XCTAssertEqual(sections.upcoming.map(\.competitionName), ["next"])
    }

    func test_sections_nothingRunning_onlyTheNextToStartIsABigCard() {
        let sections = HomepageViewModel.Sections(competitions: [
            competition("second", from: 8, to: 12), competition("first", from: 4, to: 9), competition("done", from: -9, to: -2)])
        XCTAssertEqual(sections.cards.map(\.competitionName), ["first"])
        XCTAssertEqual(sections.upcoming.map(\.competitionName), ["second"])
    }

    func test_sections_onlyFinished_hasNoBigCard() {
        XCTAssertTrue(HomepageViewModel.Sections(competitions: [competition("done", from: -9, to: -2)]).cards.isEmpty)
    }

    // MARK: - Old scores, name, deleting the account

    func test_staleScores_onlyAfterAFailure() async {
        let comp = makeCompetitionWithUser(userId: "test_user", firstName: "Jordan")
        mockCompetitionManager.return_competitionOverviews = [comp.competitionId: comp]
        mockCompetitionManager.overviewsLoadState = .loaded
        let vm = makeHomepage()
        await deliverPublishedValues()
        XCTAssertNil(vm.staleScoresTime)

        mockCompetitionManager.overviewsLoadState = .failed
        await deliverPublishedValues()
        XCTAssertNotNil(vm.staleScoresTime)
    }

    func test_initials_fromTheProfileWhenNotInACompetition() async {
        mockUserService.return_getCurrentUser = User(firstName: "Jordan", lastName: "Taylor")
        let vm = makeHomepage()
        vm.currentCompetitions = []
        try? await Task.sleep(for: .milliseconds(50))
        XCTAssertEqual(vm.initials, "JT")
        XCTAssertEqual(vm.displayName, "Jordan Taylor")
    }

    func test_deleteWarning_countsTheCompetitionsYouStarted() {
        let vm = makeHomepage()
        vm.currentCompetitions = [CompetitionOverview(isUserAdmin: false)]
        XCTAssertFalse(vm.accountDeletionWarning.contains("created"))
        vm.currentCompetitions = [CompetitionOverview(isUserAdmin: true), CompetitionOverview(isUserAdmin: true)]
        XCTAssertTrue(vm.accountDeletionWarning.contains("the 2 competitions you created"))
    }

    // MARK: - Helpers

    private func makeHomepage() -> HomepageViewModel {
        HomepageViewModel(
            authenticationManager: mockAuthManager,
            competitionManager: mockCompetitionManager,
            healthKitManager: mockHealthKitManager,
            subscriptionManager: mockSubscriptionManager,
            userService: mockUserService
        )
    }

    private func makeSummary(cal: UInt, calGoal: UInt, ex: UInt, exGoal: UInt, st: UInt, stGoal: UInt) -> ActivitySummary {
        let dto = ActivitySummaryDTO(date: Date(),
                                     activeEnergyBurned: cal,
                                     activeEnergyBurnedGoal: calGoal,
                                     appleExerciseTime: ex,
                                     appleExerciseTimeGoal: exGoal,
                                     appleStandHours: st,
                                     appleStandHoursGoal: stGoal)
        return ActivitySummary(activitySummary: dto)
    }

    private func makeCompetitionWithUser(userId: String, firstName: String) -> CompetitionOverview {
        let me = UserCompetitionPoints(userId: userId, firstName: firstName, lastName: "Doe", total: 100, today: 50)
        let other = UserCompetitionPoints(userId: "other", firstName: "Alice", lastName: "Chen", total: 80, today: 30)
        return CompetitionOverview(
            start: Date().addingTimeInterval(-86400 * 2),
            end: Date().addingTimeInterval(86400 * 5),
            currentResults: [me, other]
        )
    }
}
