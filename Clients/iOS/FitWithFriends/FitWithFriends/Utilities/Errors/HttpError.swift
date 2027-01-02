//
//  HttpError.swift
//  FitWithFriends
//
//  Created by Dan O'Connor on 11/21/20.
//

import Foundation

public enum HttpError: LocalizedError, CustomStringConvertible, ErrorWithDetails {
    case invalidUrl(url: String)
    case serverError(code: Int, details: FWFErrorDetails?)
    case clientError(code: Int, details: FWFErrorDetails?)
    case generic

    /// Used during unit tests, should not happen in prod
    case testError

    public var errorDescription: String? {
        return description
    }

    public var errorDetails: FWFErrorDetails? {
        switch self {
        case let .clientError(_, details):
            return details
        case let .serverError(_, details):
            return details
        default:
            return nil
        }
    }

    public var description: String {
        switch self {
        case let .invalidUrl(url: url):
            return "Invalid url: \(url)"
        case let .serverError(code, _):
            return "Server error. HTTP \(code)"
        case let .clientError(code, _):
            return "Client error: HTTP \(code)"
        case .testError:
            return "Test error"
        case .generic:
            return "Generic networking error"
        }
    }
}

extension Error {
    /// Whether this error from refreshing an expired access token means the saved sign-in no
    /// longer works and the user has to sign in again. Anything else (no connection, a timeout,
    /// a server problem) says nothing about the sign-in, so it's worth keeping and trying later.
    var meansSignInIsNoLongerValid: Bool {
        if case let .clientError(code, _) = self as? HttpError {
            return code == 400 || code == 401
        }

        // There's no refresh token to get a new access token with
        return self is TokenError
    }
}
