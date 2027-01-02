//
//  CreateCompetitionViewModelTests.swift
//  FitWithFriends
//

import XCTest
@testable import Fit_with_Friends

@MainActor
final class CreateCompetitionViewModelTests: XCTestCase {
    private var subscriptionManager: MockSubscriptionManager!
    private var competitionManager: MockCompetitionManager!
    private let calendar = Calendar.current

    override func setUp() {
        super.setUp()
        subscriptionManager = MockSubscriptionManager()
        competitionManager = MockCompetitionManager()
        competitionManager.return_competitionOverviews = [:]
        competitionManager.return_competitionAdminDetail = CompetitionAdminDetails(competitionAccessToken: "INVITE_TOKEN")
    }

    private func makeViewModel(isPro: Bool = false) async -> CreateCompetitionViewModel {
        subscriptionManager.return_isUserPro = isPro
        let viewModel = CreateCompetitionViewModel(authenticationManager: MockAuthenticationManager(),
                                                   competitionManager: competitionManager,
                                                   subscriptionManager: subscriptionManager,
                                                   serverEnvironmentManager: MockServerEnvironmentManager())
        await settle()
        return viewModel
    }

    /// Waits for published values, which arrive on a later turn of the main queue.
    private func settle() async {
        try? await Task.sleep(for: .milliseconds(50))
    }

    private func competition(_ name: String, endsInDays: Double = 5, isPublic: Bool = false, isUserAdmin: Bool = false) -> CompetitionOverview {
        CompetitionOverview(name: name,
                            start: Date(timeIntervalSinceNow: -86_400 * 2),
                            end: Date(timeIntervalSinceNow: 86_400 * endsInDays),
                            isUserAdmin: isUserAdmin,
                            isPublic: isPublic)
    }

    private func publish(_ competitions: [CompetitionOverview]) {
        competitionManager.return_competitionOverviews = Dictionary(uniqueKeysWithValues: competitions.map { ($0.competitionId, $0) })
    }

    // MARK: - Starting point

    func test_startsReadyToCreate() async {
        let viewModel = await makeViewModel()
        XCTAssertTrue(calendar.isDateInTomorrow(viewModel.startDate))
        XCTAssertEqual(viewModel.dayCount, 7)
        XCTAssertEqual(viewModel.selectedLength, 7)
        XCTAssertEqual(viewModel.name, "Friends Challenge")
        XCTAssertEqual(viewModel.rules, .default)
        XCTAssertEqual(viewModel.mainAction, .create)
        XCTAssertNil(viewModel.proNote)
    }

    // MARK: - Name

    func test_name_typedNameWins() async {
        let viewModel = await makeViewModel()
        viewModel.typedName = "  Turkey Trot  "
        XCTAssertEqual(viewModel.name, "Turkey Trot")
        viewModel.typedName = "   "
        XCTAssertEqual(viewModel.name, viewModel.suggestedName)
        viewModel.typedName = String(repeating: "a", count: 400)
        XCTAssertEqual(viewModel.name.count, 255)
    }

    func test_suggestedName_followsTheForm() async {
        let viewModel = await makeViewModel(isPro: true)
        viewModel.setLength(14)
        XCTAssertEqual(viewModel.suggestedName, "Ring Rumble")
        viewModel.ruleKind = .daily
        XCTAssertEqual(viewModel.suggestedName, "Step Streak")
        viewModel.ruleKind = .workouts
        XCTAssertEqual(viewModel.suggestedName, "Workout Wars")
    }

    // MARK: - Dates

    func test_movingTheStart_keepsTheLength() async {
        let viewModel = await makeViewModel()
        viewModel.setLength(14)
        viewModel.setStart(calendar.date(byAdding: .day, value: 40, to: Date())!)
        XCTAssertEqual(viewModel.dayCount, 14)
        XCTAssertEqual(viewModel.startDate, calendar.startOfDay(for: viewModel.startDate))
    }

    func test_end_staysWithinWhatTheServerTakes() async {
        let viewModel = await makeViewModel()
        viewModel.setEnd(calendar.date(byAdding: .day, value: 200, to: viewModel.startDate)!)
        XCTAssertEqual(viewModel.dayCount, 31)
        XCTAssertNil(viewModel.selectedLength)
        viewModel.setEnd(viewModel.startDate)
        XCTAssertEqual(viewModel.dayCount, 2)
    }

    // MARK: - Rules

    func test_rings_oneAlwaysCounts() async {
        let viewModel = await makeViewModel(isPro: true)
        viewModel.toggle(.exercise)
        viewModel.toggle(.stand)
        viewModel.toggle(.calories)
        XCTAssertEqual(viewModel.includedRings, [.calories])
        XCTAssertEqual(viewModel.ringsText, "1 point a percent, up to 200 a day")
    }

    func test_dailyLimit_neverMoreThanTheServerTakes() async {
        let viewModel = await makeViewModel(isPro: true)
        viewModel.hasDailyLimit = true
        XCTAssertEqual(viewModel.rules.dailyLimit, 400)
        viewModel.changeDailyLimit(by: 100)
        XCTAssertEqual(viewModel.dailyLimit, 600)
        XCTAssertFalse(viewModel.canRaiseDailyLimit)

        viewModel.toggle(.stand)
        XCTAssertEqual(viewModel.dailyLimit, 400)
        viewModel.changeDailyLimit(by: -100)
        XCTAssertEqual(viewModel.dailyLimit, 100)
        XCTAssertFalse(viewModel.canLowerDailyLimit)
    }

    func test_goalFloor_onlyForRingsThatCount() async {
        let viewModel = await makeViewModel(isPro: true)
        viewModel.toggle(.exercise)
        viewModel.hasGoalFloor = true
        viewModel.moveFloor = 650
        guard case let .rings(rings, minGoals, _) = viewModel.rules else { return XCTFail("Expected rings") }
        XCTAssertEqual(rings, [.calories, .stand])
        XCTAssertEqual(minGoals?.floor(for: .calories), 650)
        XCTAssertNil(minGoals?.floor(for: .exercise))
        XCTAssertEqual(minGoals?.floor(for: .stand), 12)
        XCTAssertEqual(CreateCompetitionViewModel.standFloorRange, 6 ... 24)
    }

    func test_workoutTypes() async {
        let viewModel = await makeViewModel(isPro: true)
        viewModel.ruleKind = .workouts
        XCTAssertEqual(viewModel.rules, .workouts(metric: .duration, activityTypes: nil))
        XCTAssertEqual(viewModel.workoutTypesText, "Any")
        viewModel.toggle(workoutType: 37)
        XCTAssertEqual(viewModel.workoutTypesText, "Running")
        viewModel.toggle(workoutType: 13)
        XCTAssertEqual(viewModel.rules, .workouts(metric: .duration, activityTypes: [13, 37]))
        XCTAssertEqual(viewModel.workoutTypesText, "2 types")
    }

    // MARK: - Pro

    func test_everythingButPlainRingsNeedsPro() async {
        let viewModel = await makeViewModel()
        viewModel.ruleKind = .daily
        XCTAssertEqual(viewModel.mainAction, .startProAndCreate)
        XCTAssertEqual(viewModel.proNote, "Steps need Pro, $2.99 a month. Rings are free.")
        viewModel.ruleKind = .workouts
        XCTAssertEqual(viewModel.proFeature, .workouts)
        viewModel.ruleKind = .rings
        viewModel.hasGoalFloor = true
        XCTAssertEqual(viewModel.proFeature, .extraRules)
        viewModel.hasGoalFloor = false
        viewModel.toggle(.stand)
        XCTAssertEqual(viewModel.proFeature, .someRings)
        viewModel.toggle(.stand)
        XCTAssertNil(viewModel.proFeature)
    }

    func test_buyingPro_createsRightAfter() async {
        let viewModel = await makeViewModel()
        viewModel.ruleKind = .daily
        await viewModel.performMainAction()
        XCTAssertEqual(subscriptionManager.purchaseProSubscriptionCallCount, 1)
        XCTAssertEqual(competitionManager.param_createCompetition_scoringRules, .daily(metric: .steps))
        XCTAssertNotNil(viewModel.created)
    }

    func test_cancelledPurchase_changesNothing() async {
        subscriptionManager.return_purchaseProSubscription_error = SubscriptionError.userCancelled
        let viewModel = await makeViewModel()
        viewModel.ruleKind = .daily
        await viewModel.performMainAction()
        XCTAssertEqual(competitionManager.createCompetitionCallCount, 0)
        XCTAssertNil(viewModel.errorMessage)
    }

    func test_failedPurchase_saysSo() async {
        subscriptionManager.return_purchaseProSubscription_error = SubscriptionError.unknown
        let viewModel = await makeViewModel()
        viewModel.ruleKind = .daily
        await viewModel.performMainAction()
        XCTAssertEqual(competitionManager.createCompetitionCallCount, 0)
        XCTAssertEqual(viewModel.errorMessage, "The purchase didn't go through. Try again.")
    }

    // MARK: - Limit

    func test_freeUserWithOneRunning_isOfferedPro() async {
        let running = competition("Move More, Win More")
        publish([running, competition("Public one", isPublic: true)])
        let viewModel = await makeViewModel()
        XCTAssertEqual(viewModel.mainAction, .goPro)
        XCTAssertEqual(viewModel.limit?.title, "You already have one running")
        XCTAssertEqual(viewModel.limit?.message, "Free runs one at a time. Move More, Win More ends \(running.days.lastDay.fwfMonthDay).")

        // Buying Pro only makes room. The form is still there to look over.
        await viewModel.performMainAction()
        await settle()
        XCTAssertEqual(competitionManager.createCompetitionCallCount, 0)
        XCTAssertEqual(viewModel.mainAction, .create)
    }

    func test_publicAndFinishedCompetitions_leaveRoom() async {
        publish([competition("Public one", isPublic: true), competition("Old one", endsInDays: -3)])
        let viewModel = await makeViewModel()
        XCTAssertNil(viewModel.limit)
    }

    func test_proUser_isLimitedAtTen() async {
        publish((1...9).map { competition("Number \($0)") })
        let viewModel = await makeViewModel(isPro: true)
        XCTAssertNil(viewModel.limit)
        publish((1...10).map { competition("Number \($0)") })
        await settle()
        XCTAssertEqual(viewModel.mainAction, .unavailable)
        XCTAssertEqual(viewModel.limit?.title, "You're already in 10")
    }

    func test_limitOnlyTheServerKnew() async {
        competitionManager.return_createCompetition_error = HttpError.clientError(
            code: 400, details: FWFErrorDetails(context: "", errorDetails: nil, customErrorCode: FWFErrorCode.tooManyActiveCompetitions.rawValue))
        let viewModel = await makeViewModel()
        await viewModel.performMainAction()
        XCTAssertEqual(viewModel.mainAction, .goPro)
        XCTAssertEqual(viewModel.limit?.message, "Free runs one at a time.")
        XCTAssertNil(viewModel.created)
    }

    // MARK: - Creating

    func test_create_sendsTheForm() async {
        let viewModel = await makeViewModel()
        viewModel.typedName = "Turkey Trot"
        viewModel.setLength(3)
        await viewModel.performMainAction()
        XCTAssertEqual(competitionManager.param_createCompetition_competitionName, "Turkey Trot")
        XCTAssertEqual(competitionManager.param_createCompetition_startDate, viewModel.startDate)
        XCTAssertEqual(competitionManager.param_createCompetition_endDate, viewModel.endDate)
        XCTAssertEqual(competitionManager.param_createCompetition_scoringRules, .default)
        XCTAssertEqual(viewModel.created?.name, "Turkey Trot")
    }

    func test_create_failure_keepsTheForm() async {
        competitionManager.return_createCompetition_error = HttpError.generic
        let viewModel = await makeViewModel()
        await viewModel.performMainAction()
        XCTAssertNil(viewModel.created)
        XCTAssertEqual(viewModel.errorMessage, "We couldn't create it. Check your connection and try again.")
        XCTAssertFalse(viewModel.isWorking)
    }

    func test_inviteLink_isForTheNewOne() async {
        let older = competition("Turkey Trot", endsInDays: -3, isUserAdmin: true)
        publish([older])
        let viewModel = await makeViewModel()
        viewModel.typedName = "Turkey Trot"

        // The list doesn't have it yet, so there's no link. The competition is there all the same.
        await viewModel.performMainAction()
        XCTAssertNotNil(viewModel.created)
        XCTAssertEqual(viewModel.inviteLink, .failed)

        let new = competition("Turkey Trot", isUserAdmin: true)
        publish([older, new])
        await viewModel.loadInviteLink()
        XCTAssertEqual(viewModel.created?.competitionId, new.competitionId)
        guard case let .ready(url) = viewModel.inviteLink else { return XCTFail("Expected a link") }
        XCTAssertTrue(url.absoluteString.contains("INVITE_TOKEN"))
    }
}
