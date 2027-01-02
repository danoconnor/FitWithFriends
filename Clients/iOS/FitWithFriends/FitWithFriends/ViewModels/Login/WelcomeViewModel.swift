//
//  WelcomeViewModel.swift
//  FitWithFriends
//
//  Created by Dan O'Connor on 11/20/20.
//

import AuthenticationServices
import Combine
import Foundation

public class WelcomeViewModel: NSObject, ObservableObject {
    @Published public private(set) var loginState: LoginViewState = .notStarted
    /// Apple didn't give us a name, so the user has to type it.
    @Published public private(set) var asksForName = false

    private let authenticationManager: IAuthenticationManager

    private var loginStateCancellable: AnyCancellable?

    init(authenticationManager: IAuthenticationManager) {
        self.authenticationManager = authenticationManager
        super.init()

        loginStateCancellable = authenticationManager.loginStatePublisher
            .receive(on: DispatchQueue.main)
            .sink { [weak self] loginState in
                switch loginState {
                case .loggedIn:
                    self?.setState(.success)
                case .inProgress:
                    self?.setState(.inProgress)
                case .needUserInfo:
                    self?.setState(.needUserInfo)
                case let .notLoggedIn(loginError):
                    let isFailure = loginError.map { !Self.isCancellation($0) } ?? false
                    self?.setState(isFailure ? .failed(errorMessage: String(localized: "Sign in didn't go through. Try again.")) : .notStarted)
                }
            }
    }

    public func login() {
        setState(.inProgress)
        authenticationManager.beginLogin(with: self, userProvidedName: nil)
    }

    /// The name screen was closed without a name.
    public func cancelNameEntry() {
        guard asksForName else { return }
        asksForName = false
        authenticationManager.cancelUserInput()
    }

    public func createUserAndLogin(firstName: String, lastName: String) {
        asksForName = false
        let personName = PersonNameComponents(givenName: firstName, familyName: lastName)
        authenticationManager.beginLogin(with: self, userProvidedName: personName)
    }

    private func setState(_ newState: LoginViewState) {
        loginState = newState
        asksForName = newState == .needUserInfo
    }

    /// Closing Apple's sign-in sheet isn't something that went wrong.
    private static func isCancellation(_ error: Error) -> Bool {
        (error as? ASAuthorizationError)?.code == .canceled
    }
}

extension WelcomeViewModel: ASAuthorizationControllerPresentationContextProviding {
    public func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
        return UIApplication.shared.activeKeyWindow ?? UIWindow()
    }
}
