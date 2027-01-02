//
//  CompetitionsLoadFailedView.swift
//  FitWithFriends Watch App
//

import SwiftUI

/// Shown when competitions couldn't be loaded and there are none from an earlier load to show.
struct CompetitionsLoadFailedView: View {
    let onRetry: () -> Void

    var body: some View {
        WatchMessageView(headline: "Can't connect", message: "Check your connection, then try again.") {
            Image(systemName: "wifi.slash")
                .font(.system(size: 24, weight: .semibold))
                .foregroundStyle(WatchPalette.warning)
                .accessibilityHidden(true)
        } bottom: {
            Button(action: onRetry) {
                Text("Try again")
                    .watchFont(17, weight: .semibold)
                    .foregroundStyle(FWFPalette.deepBlue)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(Capsule().fill(.white))
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("retryLoadingCompetitionsButton")
            .padding(.top, 4)
        }
        .watchBackground(WatchPalette.quiet)
        .accessibilityIdentifier("competitionsLoadFailedView")
    }
}
