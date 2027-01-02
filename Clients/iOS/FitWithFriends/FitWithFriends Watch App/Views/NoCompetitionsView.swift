//
//  NoCompetitionsView.swift
//  FitWithFriends Watch App
//
//  Created by Dan O'Connor on 4/14/26.
//

import SwiftUI

struct NoCompetitionsView: View {
    var body: some View {
        WatchMessageView(headline: "Who do you\nwant to beat?", message: "Start or join one on your iPhone.", icon: "iphone") {
            RaceLineupView(people: [RaceLineupView.Person(id: "you", initials: Racer.you, name: Racer.you, isYou: true)], style: .watch)
                .accessibilityHidden(true)
        }
        .watchBackground(WatchPalette.quiet)
        .accessibilityIdentifier("noCompetitionsView")
    }
}

/// A screen with one thing to say: something at the top, a headline and a line about it.
struct WatchMessageView<Top: View, Bottom: View>: View {
    let headline: LocalizedStringResource
    let message: LocalizedStringResource
    var icon: String?
    @ViewBuilder let top: Top
    @ViewBuilder let bottom: Bottom

    init(headline: LocalizedStringResource, message: LocalizedStringResource, icon: String? = nil, @ViewBuilder top: () -> Top, @ViewBuilder bottom: () -> Bottom = { EmptyView() }) {
        self.headline = headline
        self.message = message
        self.icon = icon
        self.top = top()
        self.bottom = bottom()
    }

    var body: some View {
        ViewThatFits(in: .vertical) {
            content(headlineSize: 25)
            content(headlineSize: 20)
            ScrollView { content(headlineSize: 20) }
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        // Keeps an identifier for the whole screen from replacing the one on its button
        .accessibilityElement(children: .contain)
        // Scrolling content gets a large title by default, which would push the rest down
        .navigationBarTitleDisplayMode(.inline)
    }

    private func content(headlineSize: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: headlineSize < 25 ? 5 : 8) {
            top
            Text(headline)
                .watchFont(headlineSize, weight: .bold, design: .rounded)
                .accessibilityAddTraits(.isHeader)
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                if let icon { Image(systemName: icon).accessibilityHidden(true) }
                Text(message)
            }
            .watchFont(headlineSize < 25 ? 15 : 16)
            bottom
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
