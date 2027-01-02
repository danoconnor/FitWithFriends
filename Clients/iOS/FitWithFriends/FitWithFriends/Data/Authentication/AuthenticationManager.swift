//
//  AuthenticationManager.swift
//  FitWithFriends
//
//  Created by Dan O'Connor on 11/21/20.
//

import Combine
import Foundation
import AuthenticationServices

public class AuthenticationManager: IAuthenticationManager, ObservableObject {
    @Published public var loginState = LoginState.notLoggedIn(nil) {
        didSet {
            Logger.traceInfo(message: "Login state changed: \(loginState)")
        }
    }

    public var loginStatePublisher: Published<LoginState>.Publisher {
        $loginState
    }

    private let appleAuthenticationManager: IAppleAuthenticationManager
    private let authenticationService: IAuthenticationService
    private let tokenManager: ITokenManager
    private let phoneWatchSessionManager: PhoneWatchSessionManager?

    public var loggedInUserId: String?

    init(appleAuthenticationManager: IAppleAuthenticationManager,
         authenticationService: IAuthenticationService,
         tokenManager: ITokenManager,
         phoneWatchSessionManager: PhoneWatchSessionManager? = nil) {
        self.appleAuthenticationManager = appleAuthenticationManager
        self.authenticationService = authenticationService
        self.tokenManager = tokenManager
        self.phoneWatchSessionManager = phoneWatchSessionManager

        setInitialLoginState()
    }

    public func beginLogin(
        with delegate: ASAuthorizationControllerPresentationContextProviding,
        userProvidedName: PersonNameComponents? = nil) {
        loginState = .inProgress

        Logger.traceInfo(message: "Beginning Apple login")
        appleAuthenticationManager.beginAppleLogin(presentationDelegate: delegate, userProvidedName: userProvidedName)
    }

    public func cancelUserInput() {
        loginState = .notLoggedIn(nil)
    }

    public func logout() {
        Logger.traceInfo(message: "Logging out")

        tokenManager.deleteAllTokens()
        loggedInUserId = nil
        loginState = .notLoggedIn(nil)
        phoneWatchSessionManager?.sendLogout()
    }

    private func refreshToken(token: Token) async {
        do {
            let token = try await authenticationService.getToken(token: token)

            Logger.traceInfo(message: "Successfully refreshed token")
            loggedInUserId = token.userId
            tokenManager.storeToken(token)
            loginState = .loggedIn
            phoneWatchSessionManager?.sendToken(token)
        } catch {
            Logger.traceError(message: "Could not refresh token", error: error)

            guard error.meansSignInIsNoLongerValid else {
                // Probably no connection. Stay logged in: each request refreshes the expired
                // token itself, so the app picks up again once the server can be reached.
                loggedInUserId = token.userId
                loginState = .loggedIn
                return
            }

            loggedInUserId = nil
            loginState = .notLoggedIn(error)
        }
    }

    private func setInitialLoginState() {
        guard appleAuthenticationManager.isAppleAccountValid() else {
            Logger.traceWarning(message: "Apple account is not valid. Setting login state to notLoggedIn")
            loginState = .notLoggedIn(nil)
            return
        }

        do {
            let cachedToken = try tokenManager.getCachedToken()

            // If we have a cached token then we are already logged in
            loggedInUserId = cachedToken.userId
            loginState = .loggedIn
        } catch {
            if let tokenError = error as? TokenError,
               case let .expired(token) = tokenError {
                loginState = .inProgress
                Task.detached {
                    await self.refreshToken(token: token)
                }
            } else {
                Logger.traceInfo(message: "User is not logged in")
                loggedInUserId = nil
                loginState = .notLoggedIn(nil)
            }
        }
    }
}

extension AuthenticationManager: AppleAuthenticationDelegate {
    public func authenticationCompleted(result: Result<Token, Error>) {
        switch result {
        case let .success(token):
            tokenManager.storeToken(token)
            loggedInUserId = token.userId
            loginState = .loggedIn
            phoneWatchSessionManager?.sendToken(token)
        case let .failure(error):
            Logger.traceError(message: "Could not fetch token for user", error: error)
            loggedInUserId = nil
            loginState = .notLoggedIn(error)
        }
    }

    public func needUserInformation() {
        Logger.traceInfo(message: "Setting login state to needUserInfo")
        loginState = .needUserInfo
    }
}
