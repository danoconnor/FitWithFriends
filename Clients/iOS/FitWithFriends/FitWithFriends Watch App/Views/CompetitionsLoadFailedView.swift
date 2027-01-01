//
//  CompetitionsLoadFailedView.swift
//  FitWithFriends Watch App
//

import SwiftUI

/// Shown when competitions couldn't be loaded and there are none from an earlier load to show.
struct CompetitionsLoadFailedView: View {
    let onRetry: () -> Void

    var body: some View {
        ScrollView {
            VStack(spacing: 6) {
                Image(systemName: "wifi.exclamationmark")
                    .font(.system(size: 24))
                    .foregroundStyle(Color("FwFBrandingColor"))
                    .accessibilityHidden(true)
                Text("Can't connect")
                    .font(.headline)
                    .multilineTextAlignment(.center)
                Text("Check your connection, then try again.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                Button("Try again", action: onRetry)
                    .accessibilityIdentifier("retryLoadingCompetitionsButton")
                    .padding(.top, 4)
            }
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity)
        }
        // Scrolling content gets a large title by default, which would push the button off screen
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("competitionsLoadFailedView")
    }
}
