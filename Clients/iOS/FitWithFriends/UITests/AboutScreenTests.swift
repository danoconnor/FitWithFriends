//
//  AboutScreenTests.swift
//  FitWithFriends UITests
//
//  Created by Dan O'Connor on 3/27/26.
//

import XCTest

/// The settings screen, which opens from the user's face on the home screen.
final class AboutScreenTests: FWFUITestBase {
    private func openSettings() {
        launchApp(loggedIn: true)
        // Allow extra time in CI, where the app is slow to launch
        tap(element("SettingsMenuButton"), timeout: 30)
        XCTAssertTrue(element("settingsScreen").waitForExistence(timeout: 10))
    }

    func testAboutScreen() {
        openSettings()
        takeScreenshot(name: "06_SettingsScreen")

        // The version is the last thing on the page
        let version = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Version'")).firstMatch
        for _ in 0..<5 where !version.exists { app.swipeUp() }
        XCTAssertTrue(version.exists)
    }

    func testHelpPagesOpen() {
        openSettings()
        for row in ["SettingsHelpRow", "SettingsActivityHelpRow"] {
            tap(element(row))
            XCTAssertTrue(element(row == "SettingsHelpRow" ? "aboutCompetitionsScreen" : "aboutHealthDataScreen").waitForExistence(timeout: 5))
            app.navigationBars.buttons.firstMatch.tap()
            XCTAssertTrue(element("settingsScreen").waitForExistence(timeout: 5))
        }
    }

    func testRestorePurchasesShowsSuccessAlert() {
        openSettings()
        tap(element("RestorePurchasesButton"))

        // MockSubscriptionManager.restorePurchases() succeeds immediately; verify success alert
        let alert = app.alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 5))
        takeScreenshot(name: "RestorePurchases")
        alert.buttons["OK"].tap()
        XCTAssertTrue(alert.waitForNonExistence(timeout: 5))
    }
}
