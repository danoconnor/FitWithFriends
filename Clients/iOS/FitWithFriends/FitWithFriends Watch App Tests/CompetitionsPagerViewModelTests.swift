//
//  CompetitionsPagerViewModelTests.swift
//  FitWithFriends Watch App Tests
//
//  Created by Dan O'Connor on 4/14/26.
//

import XCTest
import Combine
@testable import FitWithFriends_Watch_App

final class CompetitionsPagerViewModelTests: XCTestCase {
    private var mockAuth: MockAuthenticationManager!
    private var mockCompetitionManager: MockCompetitionManager!
    private var viewModel: CompetitionsPagerViewModel!

    override func setUp() {
        super.setUp()
        mockAuth = MockAuthenticationManager()
        mockCompetitionManager = MockCompetitionManager()
        mockCompetitionManager.return_competitionOverviews = [:]
        viewModel = CompetitionsPagerViewModel(
            authenticationManager: mockAuth,
            competitionManager: mockCompetitionManager
        )
    }

    override func tearDown() {
        viewModel = nil
        mockCompetitionManager = nil
        mockAuth = nil
        super.tearDown()
    }

    // MARK: - Display state transitions

    func test_initialState_isLoading() {
        // The initial value before the publisher fires is `.loading`.
        // (We force `recomputeDisplayState` with an explicit state below to test transitions.)
        viewModel.recomputeDisplayState(loginState: .inProgress)
        XCTAssertEqual(viewModel.displayState, .loading)
    }

    func test_notLoggedIn_showsSignedOut() {
        viewModel.recomputeDisplayState(loginState: .notLoggedIn(nil))
        XCTAssertEqual(viewModel.displayState, .signedOut)
    }

    func test_needUserInfo_showsSignedOut() {
        viewModel.recomputeDisplayState(loginState: .needUserInfo)
        XCTAssertEqual(viewModel.displayState, .signedOut)
    }

    func test_loggedIn_withoutData_showsLoading() {
        viewModel.recomputeDisplayState(loginState: .loggedIn)
        XCTAssertEqual(viewModel.displayState, .loading,
                       "Before the first data publish, loggedIn should still show loading")
    }

    func test_loggedIn_withEmptyOverviews_afterDataReceived_showsNoCompetitions() {
        // Assigning return_competitionOverviews after init sets overviewsLoadState = .loaded on
        // the mock, which triggers the overviewsLoadStatePublisher subscriber. Wait one main
        // queue tick for the .receive(on: DispatchQueue.main) hop to deliver it.
        mockCompetitionManager.return_competitionOverviews = [:]
        let expectation = self.expectation(description: "hasReceivedData")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { expectation.fulfill() }
        wait(for: [expectation], timeout: 1)

        viewModel.recomputeDisplayState(loginState: .loggedIn)
        XCTAssertEqual(viewModel.displayState, .noCompetitions)
    }

    func test_loggedIn_withOverviews_showsCompetitions() {
        let active = CompetitionOverview(
            start: Date().addingTimeInterval(-86_400),
            end: Date().addingTimeInterval(86_400 * 3)
        )
        mockCompetitionManager.return_competitionOverviews = [active.competitionId: active]
        // Give Combine a tick.
        let expectation = self.expectation(description: "publish")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { expectation.fulfill() }
        wait(for: [expectation], timeout: 1)

        viewModel.recomputeDisplayState(loginState: .loggedIn)
        if case .competitions(let overviews) = viewModel.displayState {
            XCTAssertEqual(overviews.count, 1)
            XCTAssertEqual(overviews.first?.competitionId, active.competitionId)
        } else {
            XCTFail("Expected .competitions, got \(viewModel.displayState)")
        }
    }

    /// Sets the mock's load state and waits for the view model to receive it.
    private func deliverLoadState(_ state: OverviewsLoadState) {
        mockCompetitionManager.overviewsLoadState = state
        let expectation = self.expectation(description: "load state delivered")
        DispatchQueue.main.async { expectation.fulfill() }
        wait(for: [expectation], timeout: 1)
    }

    func test_loggedIn_loadFailedWithNothingToShow_showsLoadFailed() {
        mockAuth.loginState = .loggedIn
        deliverLoadState(.failed)
        XCTAssertEqual(viewModel.displayState, .loadFailed)
    }

    func test_loggedIn_loadFailedWithEarlierOverviews_keepsShowingThem() {
        let active = CompetitionOverview(
            start: Date().addingTimeInterval(-86_400),
            end: Date().addingTimeInterval(86_400 * 3)
        )
        mockAuth.loginState = .loggedIn
        mockCompetitionManager.return_competitionOverviews = [active.competitionId: active]
        deliverLoadState(.failed)
        XCTAssertEqual(viewModel.displayState, .competitions([active]))
    }

    func test_loggedIn_retryAfterFailure_showsLoadingThenResult() {
        mockAuth.loginState = .loggedIn
        deliverLoadState(.failed)
        XCTAssertEqual(viewModel.displayState, .loadFailed)

        deliverLoadState(.loading)
        XCTAssertEqual(viewModel.displayState, .loading)

        deliverLoadState(.loaded)
        XCTAssertEqual(viewModel.displayState, .noCompetitions)
    }

    func test_signedOut_loadFailed_stillShowsSignedOut() {
        mockAuth.loginState = .notLoggedIn(nil)
        deliverLoadState(.failed)
        XCTAssertEqual(viewModel.displayState, .signedOut)
    }

    // MARK: - Sorting

    func test_sortCompetitionsForDisplay_putsActiveFirst() {
        let past = CompetitionOverview(
            start: Date().addingTimeInterval(-86_400 * 20),
            end: Date().addingTimeInterval(-86_400 * 10)
        )
        let future = CompetitionOverview(
            start: Date().addingTimeInterval(86_400 * 2),
            end: Date().addingTimeInterval(86_400 * 7)
        )
        let active = CompetitionOverview(
            start: Date().addingTimeInterval(-86_400),
            end: Date().addingTimeInterval(86_400 * 3)
        )

        let sorted = CompetitionsPagerViewModel.sortCompetitionsForDisplay([past, future, active])
        XCTAssertEqual(sorted.first?.competitionId, active.competitionId,
                       "Active competition must be the first page")
    }

    func test_sortCompetitionsForDisplay_activeEndingSooner_comesFirst() {
        let endingSoon = CompetitionOverview(
            start: Date().addingTimeInterval(-86_400),
            end: Date().addingTimeInterval(86_400)
        )
        let endingLater = CompetitionOverview(
            start: Date().addingTimeInterval(-86_400),
            end: Date().addingTimeInterval(86_400 * 5)
        )
        let sorted = CompetitionsPagerViewModel.sortCompetitionsForDisplay([endingLater, endingSoon])
        XCTAssertEqual(sorted.first?.competitionId, endingSoon.competitionId)
    }

    // MARK: - Old scores

    func test_staleScoresTime_onlyWhenTheLatestRefreshFailed() {
        mockAuth.loginState = .loggedIn
        mockCompetitionManager.return_overviewsDate = Calendar.current.date(bySettingHour: 18, minute: 20, second: 0, of: Date())
        deliverLoadState(.loaded)
        XCTAssertNil(viewModel.staleScoresTime)

        deliverLoadState(.failed)
        XCTAssertEqual(viewModel.staleScoresTime?.contains("20"), true)

        deliverLoadState(.loaded)
        XCTAssertNil(viewModel.staleScoresTime)
    }
}
