//
//  AuthenticationTests.swift
//  FitWithFriends UITests
//
//  Created by Dan O'Connor on 3/27/26.
//

import XCTest

final class AuthenticationTests: FWFUITestBase {
    func testLogout() {
        launchApp(loggedIn: true)

        tap(element("SettingsMenuButton"))
        tap(element("SettingsSignOutButton"))

        // Verify we're back at the welcome screen
        XCTAssertTrue(element("welcomeScreen").waitForExistence(timeout: 5))
        XCTAssertTrue(element("signInButton").exists)
    }
}
