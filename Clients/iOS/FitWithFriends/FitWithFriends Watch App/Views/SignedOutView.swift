//
//  SignedOutView.swift
//  FitWithFriends Watch App
//
//  Created by Dan O'Connor on 4/14/26.
//

import SwiftUI

struct SignedOutView: View {
    var body: some View {
        WatchMessageView(headline: "Sign in on\nyour iPhone.", message: "Open Fit with Friends there and your standings appear here.") {
            Image(systemName: "figure.run")
                .font(.system(size: 23, weight: .bold))
                .foregroundStyle(FWFPalette.deepBlue)
                .frame(width: 44, height: 44)
                .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(.white))
                .accessibilityHidden(true)
        }
        .watchBackground(WatchPalette.race)
        .accessibilityIdentifier("signedOutView")
    }
}
