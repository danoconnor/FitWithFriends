//
//  WelcomeScreenTests.swift
//  FitWithFriends UITests
//
//  Created by Dan O'Connor on 3/27/26.
//

import XCTest

final class WelcomeScreenTests: FWFUITestBase {
    private var signInButton: XCUIElement {
        element("signInButton")
    }

    /// Stable handle for "welcome screen is presented" — the editorial copy may change
    /// across the redesign, so prefer the accessibility identifier over text matching.
    private var welcomeScreen: XCUIElement {
        element("welcomeScreen")
    }

    func testWelcomeScreenAppearance() {
        launchApp(loggedIn: false)

        // Verify welcome screen is presented
        XCTAssertTrue(welcomeScreen.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Fit with Friends"].exists,
                      "Welcome wordmark should be visible")

        // The Sign In with Apple button should be present
        XCTAssertTrue(signInButton.waitForExistence(timeout: 3))

        takeScreenshot(name: "01_WelcomeScreen")
    }

    func testSignInButtonReplacedBySpinnerWhileLoginInProgress() {
        // Default mock outcome is `.pending` — the delegate is never called,
        // so the app stays in `.inProgress` login state after tapping sign-in.
        launchApp(loggedIn: false)

        XCTAssertTrue(signInButton.waitForExistence(timeout: 5))
        signInButton.tap()

        // Spinner should appear...
        XCTAssertTrue(element("loginProgressSpinner").waitForExistence(timeout: 3))
        // ...and the sign-in button should be gone
        XCTAssertFalse(signInButton.exists)

        takeScreenshot(name: "02_LoginInProgress")
    }

    func testLoginSuccessNavigatesToHomeScreen() {
        // Mock immediately calls the delegate with a success token on sign-in tap
        launchApp(loggedIn: false, loginOutcome: "success")

        XCTAssertTrue(signInButton.waitForExistence(timeout: 5))
        signInButton.tap()

        // After successful login the welcome screen is replaced by the home screen
        XCTAssertTrue(element("homeScreen").waitForExistence(timeout: 10))
        XCTAssertFalse(welcomeScreen.exists)

        takeScreenshot(name: "03_LoginSuccess")
    }

    func testLoginFailureShowsErrorBannerAndRestoresButton() {
        // Mock immediately calls the delegate with a failure on sign-in tap
        launchApp(loggedIn: false, loginOutcome: "failure")

        XCTAssertTrue(signInButton.waitForExistence(timeout: 5))
        signInButton.tap()

        // Error banner with the failure message should appear...
        XCTAssertTrue(element("signInError").waitForExistence(timeout: 5))
        // ...and the sign-in button should be visible again
        XCTAssertTrue(signInButton.waitForExistence(timeout: 3))

        takeScreenshot(name: "04_LoginFailure")
    }
}
