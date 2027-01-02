//
//  JoinAndSignInTests.swift
//  FitWithFriends
//
//  Opening an invite, and signing in.
//

import AuthenticationServices
import XCTest
@testable import Fit_with_Friends

@MainActor
final class JoinCompetitionViewModelTests: XCTestCase {
    private var protocolHandler: MockAppProtocolHandler!
    private var competitionManager: MockCompetitionManager!
    private var subscriptionManager: MockSubscriptionManager!
    private var sheetViewModel: HomepageSheetViewModel!
    private let competitionId = UUID()

    override func setUp() {
        super.setUp()
        protocolHandler = MockAppProtocolHandler()
        protocolHandler.protocolData = JoinCompetitionProtocolData(
            urlComponents: URLComponents(string: "fitwithfriends://joincompetition?competitionToken=TOKEN&competitionId=\(competitionId)")!)
        competitionManager = MockCompetitionManager()
        competitionManager.return_competitionOverviews = [:]
        competitionManager.return_getCompetitionDescription = makeDescription()
        subscriptionManager = MockSubscriptionManager()
    }

    private func makeDescription(endsInDays: Double = 6, numMembers: UInt = 3, members: [String]? = nil) -> CompetitionDescription {
        CompetitionDescription(adminName: "Alice Chen", competitionName: "Ring Rumble",
                               start: Date(timeIntervalSinceNow: 86_400 * (endsInDays - 3)), end: Date(timeIntervalSinceNow: 86_400 * endsInDays),
                               numMembers: numMembers,
                               members: members?.map { .init(userId: $0, firstName: $0, lastName: "Lee") })
    }

    private func makeViewModel() async -> JoinCompetitionViewModel {
        sheetViewModel = HomepageSheetViewModel(appProtocolHandler: protocolHandler, healthKitManager: MockHealthKitManager())
        let viewModel = JoinCompetitionViewModel(appProtocolHandler: protocolHandler, competitionManager: competitionManager,
                                                 subscriptionManager: subscriptionManager, homepageSheetViewModel: sheetViewModel)
        await viewModel.load()
        try? await Task.sleep(for: .milliseconds(50))
        return viewModel
    }

    private func running(_ name: String = "Mine", id: UUID = UUID()) -> CompetitionOverview {
        CompetitionOverview(id: id, name: name, start: Date(timeIntervalSinceNow: -86_400 * 2), end: Date(timeIntervalSinceNow: 86_400 * 5))
    }

    func test_join_sendsTheInviteAndForgetsIt() async {
        let viewModel = await makeViewModel()
        XCTAssertEqual(viewModel.mainAction, .join)
        await viewModel.performMainAction()
        XCTAssertEqual(competitionManager.param_joinCompetition_competitionId, competitionId)
        XCTAssertEqual(competitionManager.param_joinCompetition_competitionToken, "TOKEN")
        XCTAssertEqual(protocolHandler.clearProtocolDataCallCount, 1)
        XCTAssertEqual(competitionManager.refreshCompetitionOverviewsCallCount, 1)
    }

    func test_failedJoin_keepsTheInvite() async {
        competitionManager.return_joinCompetition_error = HttpError.generic
        let viewModel = await makeViewModel()
        await viewModel.performMainAction()
        XCTAssertEqual(viewModel.errorMessage, "You're not in yet. Check your connection and try again.")
        XCTAssertEqual(protocolHandler.clearProtocolDataCallCount, 0)
    }

    func test_noRoom_buysProThenJoins() async {
        let mine = running()
        competitionManager.return_competitionOverviews = [mine.competitionId: mine]
        let viewModel = await makeViewModel()
        XCTAssertEqual(viewModel.mainAction, .goProAndJoin)
        XCTAssertNotNil(viewModel.limit)
        await viewModel.performMainAction()
        XCTAssertEqual(subscriptionManager.purchaseProSubscriptionCallCount, 1)
        XCTAssertEqual(competitionManager.joinCompetitionCallCount, 1)
    }

    func test_alreadyIn_opensIt() async {
        competitionManager.return_competitionOverviews = [competitionId: running(id: competitionId)]
        let viewModel = await makeViewModel()
        XCTAssertEqual(viewModel.mainAction, .open)
        await viewModel.performMainAction()
        XCTAssertEqual(sheetViewModel.path, [.competition(competitionId)])
        XCTAssertEqual(competitionManager.joinCompetitionCallCount, 0)
    }

    func test_ended_cannotBeJoined() async {
        competitionManager.return_getCompetitionDescription = makeDescription(endsInDays: -3)
        let viewModel = await makeViewModel()
        XCTAssertEqual(viewModel.mainAction, .unavailable)
        XCTAssertTrue(viewModel.lengthText.hasSuffix("ended"), viewModel.lengthText)
    }

    func test_loadFailure() async {
        competitionManager.return_getCompetitionDescription = nil
        let viewModel = await makeViewModel()
        guard case .failed = viewModel.state else { return XCTFail("Expected a failure") }
    }

    func test_members() async {
        // Servers that don't send the people yet
        let unknown = await makeViewModel()
        XCTAssertEqual(unknown.membersTitle, "3 friends are in")
        XCTAssertNil(unknown.membersText)

        competitionManager.return_getCompetitionDescription = makeDescription(members: ["Alice", "Marcus", "Sarah"])
        let three = await makeViewModel()
        XCTAssertEqual(three.membersText, "Alice, Marcus and Sarah")

        competitionManager.return_getCompetitionDescription = makeDescription(numMembers: 9, members: ["Alice", "Marcus", "Sarah", "Tom"])
        let nine = await makeViewModel()
        XCTAssertEqual(nine.membersText, "Alice, Marcus and 7 others")
    }

    func test_description_decodesWithAndWithoutTheNewFields() throws {
        let old = #"{"adminName":"Alice Chen","competitionName":"Ring Rumble","numMembers":3,"competitionStart":"2026-12-18T00:00:00.000Z","competitionEnd":"2026-12-20T00:00:00.000Z"}"#
        let decoded = try JSONDecoder.fwfDefaultDecoder.decode(CompetitionDescription.self, from: Data(old.utf8))
        XCTAssertEqual(decoded.days.count, 3)
        XCTAssertEqual(decoded.days.rangeText, "Dec 18 to 20")
        XCTAssertNil(decoded.members)

        let new = old.dropLast() + #","adminUserId":"a","scoringRules":{"kind":"daily","metric":"steps"},"members":[{"userId":"a","firstName":"Alice","lastName":"Chen"}]}"#
        let full = try JSONDecoder.fwfDefaultDecoder.decode(CompetitionDescription.self, from: Data(new.utf8))
        XCTAssertEqual(full.scoringRules, .daily(metric: .steps))
        XCTAssertEqual(full.members?.first?.firstName, "Alice")
    }
}

final class WelcomeViewModelTests: XCTestCase {
    private var authenticationManager: MockAuthenticationManager!
    private var viewModel: WelcomeViewModel!

    override func setUp() {
        super.setUp()
        authenticationManager = MockAuthenticationManager()
        viewModel = WelcomeViewModel(authenticationManager: authenticationManager)
    }

    private func setLoginState(_ state: LoginState) async {
        authenticationManager.loginState = state
        try? await Task.sleep(for: .milliseconds(50))
    }

    func test_closingAppleSignIn_isNotAnError() async {
        await setLoginState(.notLoggedIn(ASAuthorizationError(.canceled)))
        XCTAssertEqual(viewModel.loginState, .notStarted)
    }

    func test_failure_saysSo() async {
        await setLoginState(.notLoggedIn(HttpError.generic))
        XCTAssertEqual(viewModel.loginState, .failed(errorMessage: "Sign in didn't go through. Try again."))
    }

    func test_missingName_isAskedFor_andCanBeCancelled() async {
        await setLoginState(.needUserInfo)
        XCTAssertTrue(viewModel.asksForName)
        viewModel.cancelNameEntry()
        XCTAssertFalse(viewModel.asksForName)
        XCTAssertEqual(authenticationManager.cancelUserInputCallCount, 1)
    }

    func test_typedName_isSentAlong() {
        viewModel.createUserAndLogin(firstName: "Jordan", lastName: "Taylor")
        XCTAssertEqual(authenticationManager.param_beginLogin_userProvidedName?.givenName, "Jordan")
        XCTAssertEqual(authenticationManager.param_beginLogin_userProvidedName?.familyName, "Taylor")
    }
}

final class HomepageSheetViewModelTests: XCTestCase {
    func test_openPage_holdsBackResults() {
        let viewModel = HomepageSheetViewModel(appProtocolHandler: MockAppProtocolHandler(), healthKitManager: MockHealthKitManager())
        XCTAssertFalse(viewModel.isBlockingPresentation)
        viewModel.open(.settings)
        viewModel.open(.help)
        XCTAssertEqual(viewModel.path, [.settings, .help])
        XCTAssertTrue(viewModel.isBlockingPresentation)
        viewModel.returnHome()
        XCTAssertFalse(viewModel.isBlockingPresentation)
    }
}
