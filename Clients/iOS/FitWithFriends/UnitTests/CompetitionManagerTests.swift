import XCTest
import Combine
@testable import Fit_with_Friends

final class CompetitionManagerTests: XCTestCase {
    private var competitionManager: CompetitionManager!
    private var mockAuthenticationManager: MockAuthenticationManager!
    private var mockCompetitionService: MockCompetitionService!
    private var cancellables: Set<AnyCancellable>!

    override func setUp() {
        super.setUp()
        mockAuthenticationManager = MockAuthenticationManager()
        mockCompetitionService = MockCompetitionService()
        cancellables = []

        competitionManager = CompetitionManager(
            authenticationManager: mockAuthenticationManager,
            competitionService: mockCompetitionService
        )
    }

    override func tearDown() {
        competitionManager = nil
        mockAuthenticationManager = nil
        mockCompetitionService = nil
        cancellables = nil
        super.tearDown()
    }

    func test_createCompetition_shouldCallServiceAndRefreshOverviews() async throws {
        // Arrange
        let startDate = Date()
        let endDate = Date().addingTimeInterval(3600)
        let competitionName = "Test Competition"

        // Act
        try await competitionManager.createCompetition(startDate: startDate, endDate: endDate, competitionName: competitionName, scoringRules: .default)

        // Assert
        XCTAssertEqual(mockCompetitionService.createCompetitionCallCount, 1, "createCompetition should be called once")
        XCTAssertEqual(mockCompetitionService.param_createCompetition_startDate, startDate, "Start date should match")
        XCTAssertEqual(mockCompetitionService.param_createCompetition_endDate, endDate, "End date should match")
        XCTAssertEqual(mockCompetitionService.param_createCompetition_competitionName, competitionName, "Competition name should match")
        XCTAssertEqual(mockCompetitionService.param_createCompetition_scoringRules, .default, "Default scoring rule should be passed through")
    }

    func test_refreshCompetitionOverviews_withLoggedInUser_shouldFetchAndUpdateOverviews() async {
        // Arrange
        let mockUserId = "mockUserId"
        mockAuthenticationManager.loggedInUserId = mockUserId
        let mockCompetitionId1 = UUID()
        mockCompetitionService.return_getUsersCompetitions = [mockCompetitionId1]
        let mockOverview1 = CompetitionOverview(id: mockCompetitionId1, name: "Mock Competition 1", start: Date(), end: Date())
        mockCompetitionService.return_getCompetitionOverview = mockOverview1 // Simulate returning the first overview

        // Act
        await competitionManager.refreshCompetitionOverviews()

        // Assert
        XCTAssertEqual(mockCompetitionService.getUsersCompetitionsCallCount, 1, "getUsersCompetitions should be called once")
        XCTAssertEqual(mockCompetitionService.param_getUsersCompetitions_userId, mockUserId, "User ID passed to getUsersCompetitions should match")
        XCTAssertEqual(mockCompetitionService.getCompetitionOverviewCallCount, 1, "getCompetitionOverview should be called for each competition")
        XCTAssertEqual(mockCompetitionService.param_getCompetitionOverview_competitionId, mockCompetitionId1, "Competition ID passed to getCompetitionOverview should match")
        XCTAssertEqual(competitionManager.competitionOverviews[mockCompetitionId1]?.competitionName, mockOverview1.competitionName, "Competition overview for ID 1 should be updated")
    }

    func test_joinCompetition_shouldCallService() async throws {
        // Arrange
        let competitionId = UUID()
        let competitionToken = "mockToken"

        // Act
        try await competitionManager.joinCompetition(competitionId: competitionId, competitionToken: competitionToken)

        // Assert
        XCTAssertEqual(mockCompetitionService.joinCompetitionCallCount, 1, "joinCompetition should be called once")
        XCTAssertEqual(mockCompetitionService.param_joinCompetition_competitionId, competitionId, "Competition ID should match")
        XCTAssertEqual(mockCompetitionService.param_joinCompetition_competitionToken, competitionToken, "Competition token should match")
    }

    func test_leaveCompetition_withLoggedInUser_shouldCallService() async throws {
        // Arrange
        let competitionId = UUID()
        let mockUserId = "mockUserId"
        mockAuthenticationManager.loggedInUserId = mockUserId

        // Act
        try await competitionManager.leaveCompetition(competitionId: competitionId)

        // Assert
        XCTAssertEqual(mockCompetitionService.removeUserFromCompetitionCallCount, 1, "removeUserFromCompetition should be called once")
        XCTAssertEqual(mockCompetitionService.param_removeUserFromCompetition_userId, mockUserId, "User ID should match")
        XCTAssertEqual(mockCompetitionService.param_removeUserFromCompetition_competitionId, competitionId, "Competition ID should match")
    }

    func test_leaveCompetition_withoutLoggedInUser_shouldThrowError() async {
        // Arrange
        let competitionId = UUID()
        mockAuthenticationManager.loggedInUserId = nil

        // Act & Assert
        await XCTAssertThrowsErrorAsync(try await competitionManager.leaveCompetition(competitionId: competitionId)) { error in
            guard let tokenError = error as? TokenError else {
                XCTFail("Error should be of type TokenError")
                return
            }
            XCTAssertEqual(tokenError, .notFound, "Error should indicate token not found")
        }
    }

    func test_getUserCompetitionDetails_shouldCallService() async throws {
        // Arrange
        let competitionId = UUID()
        let userId = "testUser"
        let expectedDetails = UserCompetitionDailyDetails(
            userId: userId,
            firstName: "Test",
            lastName: "User",
            competitionId: competitionId,
            dailySummaries: [DailySummary(date: Date(), caloriesBurned: 300, caloriesGoal: 400, points: 75)])
        mockCompetitionService.return_getUserCompetitionDetails = expectedDetails

        // Act
        let result = try await competitionManager.getUserCompetitionDetails(
            competitionId: competitionId, userId: userId)

        // Assert
        XCTAssertEqual(mockCompetitionService.getUserCompetitionDetailsCallCount, 1)
        XCTAssertEqual(mockCompetitionService.param_getUserCompetitionDetails_competitionId, competitionId)
        XCTAssertEqual(mockCompetitionService.param_getUserCompetitionDetails_userId, userId)
        XCTAssertEqual(result.userId, userId)
        XCTAssertEqual(result.dailySummaries.count, 1)
    }

    func test_getPublicCompetitionOverview_shouldCallService() async throws {
        // Arrange
        let competitionId = UUID()
        let expectedOverview = CompetitionOverview(id: competitionId,
                                                   name: "Public Comp",
                                                   isPublic: true)
        mockCompetitionService.return_getPublicCompetitionOverview = expectedOverview

        // Act
        let result = try await competitionManager.getPublicCompetitionOverview(competitionId: competitionId)

        // Assert
        XCTAssertEqual(mockCompetitionService.getPublicCompetitionOverviewCallCount, 1)
        XCTAssertEqual(mockCompetitionService.param_getPublicCompetitionOverview_competitionId, competitionId)
        XCTAssertEqual(result.competitionId, competitionId)
        XCTAssertTrue(result.isPublic)
    }

    func XCTAssertThrowsErrorAsync<T>(_ expression: @autoclosure () async throws -> T, _ message: @autoclosure () -> String = "", file: StaticString = #file, line: UInt = #line, _ errorHandler: (Error) -> Void) async {
        do {
            _ = try await expression()
            XCTFail("Expected error but got none", file: file, line: line)
        } catch {
            errorHandler(error)
        }
    }

    // MARK: - Load state

    /// Signs in and has the service return one overview for every ID in `competitionIds`.
    private func arrangeCompetitions(_ competitionIds: [UUID], name: String = "Mock Competition") {
        mockAuthenticationManager.loggedInUserId = "mockUserId"
        mockCompetitionService.return_getUsersCompetitions = competitionIds
        mockCompetitionService.return_getCompetitionOverview = CompetitionOverview(name: name, start: Date(), end: Date())
    }

    func test_overviewsLoadState_beforeFirstLoad_isLoading() {
        XCTAssertEqual(competitionManager.overviewsLoadState, .loading)
    }

    func test_refreshCompetitionOverviews_whenUserHasNoCompetitions_isLoaded() async {
        arrangeCompetitions([])

        await competitionManager.refreshCompetitionOverviews()

        XCTAssertEqual(competitionManager.overviewsLoadState, .loaded)
        XCTAssertTrue(competitionManager.competitionOverviews.isEmpty)
    }

    func test_refreshCompetitionOverviews_whenListRequestFails_isFailed() async {
        arrangeCompetitions([])
        mockCompetitionService.return_getUsersCompetitions = nil

        await competitionManager.refreshCompetitionOverviews()

        XCTAssertEqual(competitionManager.overviewsLoadState, .failed)
        XCTAssertTrue(competitionManager.competitionOverviews.isEmpty)
    }

    func test_refreshCompetitionOverviews_whenEveryOverviewFails_isFailed() async {
        arrangeCompetitions([UUID(), UUID()])
        mockCompetitionService.return_getCompetitionOverview = nil

        await competitionManager.refreshCompetitionOverviews()

        XCTAssertEqual(competitionManager.overviewsLoadState, .failed,
                       "The user is in competitions, so this must not look like having none")
        XCTAssertTrue(competitionManager.competitionOverviews.isEmpty)
    }

    func test_refreshCompetitionOverviews_whenListRequestFailsAfterSuccess_keepsOverviews() async {
        let competitionId = UUID()
        arrangeCompetitions([competitionId])
        await competitionManager.refreshCompetitionOverviews()
        XCTAssertEqual(competitionManager.overviewsLoadState, .loaded)

        mockCompetitionService.return_getUsersCompetitions = nil
        await competitionManager.refreshCompetitionOverviews()

        XCTAssertEqual(competitionManager.overviewsLoadState, .failed)
        XCTAssertEqual(Array(competitionManager.competitionOverviews.keys), [competitionId])
    }

    func test_refreshCompetitionOverviews_whenEveryOverviewFailsAfterSuccess_keepsOverviews() async {
        let competitionId = UUID()
        arrangeCompetitions([competitionId])
        await competitionManager.refreshCompetitionOverviews()

        mockCompetitionService.return_getCompetitionOverview = nil
        await competitionManager.refreshCompetitionOverviews()

        XCTAssertEqual(competitionManager.overviewsLoadState, .failed)
        XCTAssertEqual(Array(competitionManager.competitionOverviews.keys), [competitionId])
    }

    func test_refreshCompetitionOverviews_whenOneOverviewFails_keepsLastKnownOverviewForIt() async {
        let refreshedId = UUID()
        let failingId = UUID()
        let leftId = UUID()
        arrangeCompetitions([refreshedId, failingId, leftId], name: "Old")
        await competitionManager.refreshCompetitionOverviews()

        arrangeCompetitions([refreshedId, failingId], name: "New")
        mockCompetitionService.failingCompetitionOverviewIds = [failingId]
        await competitionManager.refreshCompetitionOverviews()

        XCTAssertEqual(competitionManager.overviewsLoadState, .loaded)
        XCTAssertEqual(competitionManager.competitionOverviews[refreshedId]?.competitionName, "New")
        XCTAssertEqual(competitionManager.competitionOverviews[failingId]?.competitionName, "Old")
        XCTAssertNil(competitionManager.competitionOverviews[leftId], "The user is no longer in this competition")
    }

    func test_refreshCompetitionOverviews_retryAfterFailure_showsLoadingThenLoaded() async {
        arrangeCompetitions([UUID()])
        mockCompetitionService.return_getUsersCompetitions = nil
        await competitionManager.refreshCompetitionOverviews()

        var states = [OverviewsLoadState]()
        competitionManager.overviewsLoadStatePublisher.sink { states.append($0) }.store(in: &cancellables)
        mockCompetitionService.return_getUsersCompetitions = [UUID()]
        await competitionManager.refreshCompetitionOverviews()

        XCTAssertEqual(states, [.failed, .loading, .loaded])
        XCTAssertEqual(competitionManager.competitionOverviews.count, 1)
    }

    func test_refreshCompetitionOverviews_afterSuccess_doesNotGoBackToLoading() async {
        arrangeCompetitions([])
        await competitionManager.refreshCompetitionOverviews()

        var states = [OverviewsLoadState]()
        competitionManager.overviewsLoadStatePublisher.sink { states.append($0) }.store(in: &cancellables)
        await competitionManager.refreshCompetitionOverviews()

        XCTAssertFalse(states.contains(.loading), "A background refresh shouldn't bring the spinner back")
    }

    @MainActor
    func test_logout_clearsCompetitionsAndLoadState() async {
        arrangeCompetitions([UUID()])
        await competitionManager.refreshCompetitionOverviews()
        XCTAssertFalse(competitionManager.competitionOverviews.isEmpty)

        mockAuthenticationManager.logout()

        XCTAssertTrue(competitionManager.competitionOverviews.isEmpty)
        XCTAssertEqual(competitionManager.overviewsLoadState, .loading,
                       "The next person to sign in should see loading, not the last person's result")
    }

    func test_refreshCompetitionOverviews_whenUserLogsOutMeanwhile_ignoresResult() async {
        arrangeCompetitions([UUID()])
        mockCompetitionService.during_getUsersCompetitions = { [mockAuthenticationManager] in
            mockAuthenticationManager?.loggedInUserId = nil
        }

        await competitionManager.refreshCompetitionOverviews()

        XCTAssertTrue(competitionManager.competitionOverviews.isEmpty)
        XCTAssertEqual(competitionManager.overviewsLoadState, .loading)
    }
}
