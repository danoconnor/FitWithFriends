//
//  IUserService.swift
//  FitWithFriends
//
//  Created by Dan O'Connor on 3/25/24.
//

import Foundation

public protocol IUserService {

    /// Create a new user from Sign In With Apple
    /// - Parameters:
    ///   - firstName: The user's first name
    ///   - lastName: The user's last name
    ///   - userId: The userId provided by Apple
    ///   - idToken: The idToken provided by Apple
    ///   - authorizationCode: The authorization code provided by Apple
    func createUser(firstName: String,
                    lastName: String,
                    userId: String,
                    idToken: String,
                    authorizationCode: String) async throws

    /// The signed-in user's own name. Servers from before this was added answer with an error.
    func getCurrentUser() async throws -> User

    /// Permanently deletes the currently authenticated user's account and all associated data.
    func deleteAccount() async throws

    /// Reports the device's current IANA timezone so the server schedules end-of-competition
    /// notifications at the user's local morning.
    /// - Parameter timezone: An IANA timezone identifier (e.g. `TimeZone.current.identifier`)
    func reportTimezone(_ timezone: String) async throws
}
