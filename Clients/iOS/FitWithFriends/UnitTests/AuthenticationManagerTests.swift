import XCTest
import AuthenticationServices
@testable import Fit_with_Friends

final class AuthenticationManagerTests: XCTestCase {
    private var authenticationManager: AuthenticationManager!
    private var mockAppleAuthenticationManager: MockAppleAuthenticationManager!
    private var mockAuthenticationService: MockAuthenticationService!
    private var mockTokenManager: MockTokenManager!

    override func setUp() {
        super.setUp()
        mockAppleAuthenticationManager = MockAppleAuthenticationManager()
        mockAuthenticationService = MockAuthenticationService()
        mockTokenManager = MockTokenManager()

        authenticationManager = AuthenticationManager(
            appleAuthenticationManager: mockAppleAuthenticationManager,
            authenticationService: mockAuthenticationService,
            tokenManager: mockTokenManager
        )
    }

    override func tearDown() {
        authenticationManager = nil
        mockAppleAuthenticationManager = nil
        mockAuthenticationService = nil
        mockTokenManager = nil
        super.tearDown()
    }

    func test_logout_shouldClearTokensAndSetStateToNotLoggedIn() {
        // Act
        authenticationManager.logout()

        // Assert
        XCTAssertEqual(mockTokenManager.deleteAllTokensCallCount, 1, "deleteAllTokens should be called once")
        XCTAssertNil(authenticationManager.loggedInUserId, "User ID should be nil after logout")
        XCTAssertEqual(authenticationManager.loginState, .notLoggedIn(nil), "Login state should be notLoggedIn")
    }

    func test_beginLogin_shouldSetStateToInProgressAndCallAppleLogin() {
        // Arrange
        let mockDelegate = MockASAuthorizationControllerPresentationContextProviding()

        // Act
        authenticationManager.beginLogin(with: mockDelegate)

        // Assert
        XCTAssertEqual(authenticationManager.loginState, .inProgress, "Login state should be inProgress")
        XCTAssertEqual(mockAppleAuthenticationManager.beginAppleLoginCallCount, 1, "beginAppleLogin should be called once")
    }

    func test_setInitialLoginState_withValidAppleAccountAndCachedToken_shouldSetStateToLoggedIn() {
        // Arrange
        mockAppleAuthenticationManager.return_isAppleAccountValid = true
        mockTokenManager.return_token = Token(
            accessToken: "mockAccessToken",
            accessTokenExpiry: Date(timeIntervalSinceNow: 3600),
            refreshToken: "mockRefreshToken",
            userId: "mockUser"
        )

        // Act
        authenticationManager = AuthenticationManager(
            appleAuthenticationManager: mockAppleAuthenticationManager,
            authenticationService: mockAuthenticationService,
            tokenManager: mockTokenManager
        )

        // Assert
        XCTAssertEqual(authenticationManager.loginState, .loggedIn, "Login state should be loggedIn")
        XCTAssertEqual(authenticationManager.loggedInUserId, "mockUser", "User ID should match cached token")
    }

    func test_setInitialLoginState_withInvalidAppleAccount_shouldSetStateToNotLoggedIn() {
        // Arrange
        mockAppleAuthenticationManager.return_isAppleAccountValid = false

        // Act
        authenticationManager = AuthenticationManager(
            appleAuthenticationManager: mockAppleAuthenticationManager,
            authenticationService: mockAuthenticationService,
            tokenManager: mockTokenManager
        )

        // Assert
        XCTAssertEqual(authenticationManager.loginState, .notLoggedIn(nil), "Login state should be notLoggedIn")
    }

    func test_authenticationCompleted_withSuccess_shouldStoreTokenAndSetStateToLoggedIn() {
        // Arrange
        let token = Token(
            accessToken: "mockAccessToken",
            accessTokenExpiry: Date(timeIntervalSinceNow: 3600),
            refreshToken: "mockRefreshToken",
            userId: "mockUser"
        )

        // Act
        authenticationManager.authenticationCompleted(result: .success(token))

        // Assert
        XCTAssertEqual(authenticationManager.loginState, .loggedIn, "Login state should be loggedIn")
        XCTAssertEqual(authenticationManager.loggedInUserId, "mockUser", "User ID should match token")
        XCTAssertEqual(mockTokenManager.storeTokenCallCount, 1, "storeToken should be called once")
    }

    func test_authenticationCompleted_withFailure_shouldSetStateToNotLoggedIn() {
        // Arrange
        let error = NSError(domain: "TestError", code: 1, userInfo: nil)

        // Act
        authenticationManager.authenticationCompleted(result: .failure(error))

        // Assert
        XCTAssertEqual(authenticationManager.loginState, .notLoggedIn(error), "Login state should be notLoggedIn with error")
        XCTAssertNil(authenticationManager.loggedInUserId, "User ID should be nil")
    }

    // MARK: - Launching with an expired access token

    private let expiredToken = Token(
        accessToken: "expiredAccessToken",
        accessTokenExpiry: Date(timeIntervalSinceNow: -3600),
        refreshToken: "mockRefreshToken",
        userId: "mockUser"
    )

    /// Launches with an expired access token and returns the login state once refreshing it,
    /// which fails with `error`, is done.
    private func loginStateAfterFailedRefresh(error: Error) async -> LoginState {
        mockAppleAuthenticationManager.return_isAppleAccountValid = true
        mockTokenManager.return_token = nil
        mockTokenManager.return_cachedTokenError = .expired(token: expiredToken)
        mockAuthenticationService.return_getToken_error = error

        authenticationManager = AuthenticationManager(
            appleAuthenticationManager: mockAppleAuthenticationManager,
            authenticationService: mockAuthenticationService,
            tokenManager: mockTokenManager
        )
        XCTAssertEqual(authenticationManager.loginState, .inProgress)

        for await state in authenticationManager.$loginState.values where state != .inProgress {
            return state
        }
        return authenticationManager.loginState
    }

    func test_expiredToken_withoutConnection_staysLoggedIn() async {
        let state = await loginStateAfterFailedRefresh(error: URLError(.notConnectedToInternet))

        XCTAssertEqual(state, .loggedIn)
        XCTAssertEqual(authenticationManager.loggedInUserId, "mockUser")
        XCTAssertEqual(mockTokenManager.storeTokenCallCount, 0, "There is no new token to store")
        XCTAssertEqual(mockTokenManager.deleteAllTokensCallCount, 0)
    }

    func test_expiredToken_whenServerHasAProblem_staysLoggedIn() async {
        let state = await loginStateAfterFailedRefresh(error: HttpError.serverError(code: 503, details: nil))

        XCTAssertEqual(state, .loggedIn)
        XCTAssertEqual(authenticationManager.loggedInUserId, "mockUser")
    }

    func test_expiredToken_whenServerRejectsIt_needsSignIn() async {
        let error = HttpError.clientError(code: 400, details: nil)
        let state = await loginStateAfterFailedRefresh(error: error)

        XCTAssertEqual(state, .notLoggedIn(error))
        XCTAssertNil(authenticationManager.loggedInUserId)
    }

    func test_expiredToken_withNoRefreshToken_needsSignIn() async {
        let state = await loginStateAfterFailedRefresh(error: TokenError.notFound)

        XCTAssertEqual(state, .notLoggedIn(TokenError.notFound))
        XCTAssertNil(authenticationManager.loggedInUserId)
    }
}
