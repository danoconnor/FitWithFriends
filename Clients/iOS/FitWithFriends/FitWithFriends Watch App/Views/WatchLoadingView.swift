//
//  WatchLoadingView.swift
//  FitWithFriends Watch App
//
//  The outline of a competition, while the scores load.
//

import SwiftUI

struct WatchLoadingView: View {
    private func block(width: CGFloat, height: CGFloat, radius: CGFloat = 6) -> some View {
        RoundedRectangle(cornerRadius: radius, style: .continuous).fill(.white.opacity(0.18)).frame(maxWidth: width).frame(height: height)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            block(width: 150, height: 18)
            block(width: 92, height: 44, radius: 10)
            HStack(spacing: 14) {
                Spacer(minLength: 0)
                ForEach(0..<3) { index in
                    let size: CGFloat = index == 0 ? 36 : 28
                    Circle().fill(.white.opacity(0.18)).frame(width: size, height: size)
                }
            }
            .background { Capsule().fill(.white.opacity(0.18)).frame(height: 3) }
            block(width: 96, height: 17)
            block(width: 136, height: 14)
            Spacer(minLength: 0)
        }
        .padding(.leading, 10)
        .padding(.trailing, 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .watchBackground(WatchPalette.race)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Loading competitions")
        .accessibilityIdentifier("loadingView")
    }
}
