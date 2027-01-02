//
//  WatchUserResultRow.swift
//  FitWithFriends Watch App
//
//  Created by Dan O'Connor on 4/14/26.
//

import SwiftUI

/// A person in the standings: their place, name and score.
struct WatchUserResultRow: View {
    let racer: Racer
    let unit: ScoringUnit
    /// Places mean nothing before somebody has scored.
    var showsPlace = true

    @ScaledMetric(relativeTo: .body) private var medalSize: CGFloat = 23

    var body: some View {
        HStack(spacing: 8) {
            if showsPlace {
                let medal = FWFPalette.medal(for: racer.place)
                Text("\(racer.place)")
                    .font(.system(size: medalSize * 0.6, weight: .bold, design: .rounded))
                    .foregroundStyle(medal == nil ? WatchPalette.secondaryText : FWFPalette.medalInk)
                    .frame(minWidth: medalSize, minHeight: medalSize)
                    .background { if let medal { Circle().fill(medal) } }
                    .accessibilityLabel(Standings.ordinal(racer.place))
            }
            // Names are short here, but next to a large number they still need a line of their own
            ViewThatFits(in: .horizontal) {
                inline(size: 17)
                inline(size: 15)
                VStack(alignment: .leading, spacing: 0) {
                    name(size: 17).minimumScaleFactor(0.8)
                    score(size: 17)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .foregroundStyle(.white)
        .lineLimit(1)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("userRow_\(racer.fullName)")
    }

    private func inline(size: CGFloat) -> some View {
        HStack(spacing: 0) {
            name(size: size)
            Spacer(minLength: 6)
            score(size: size)
        }
    }

    private func name(size: CGFloat) -> some View {
        Text(racer.isYou ? "You" : racer.shortName)
            .watchFont(size, weight: racer.isYou ? .bold : .medium)
    }

    private func score(size: CGFloat) -> some View {
        Text(ScoringValueFormatter.formatCompact(racer.score, unit: unit))
            .watchFont(size, weight: .bold, design: .rounded)
            .monospacedDigit()
    }
}
