//
//  RaceCards.swift
//  FitWithFriends
//
//  The cards that show a race: the big blue one, and the compact one for everything else going on.
//

import SwiftUI

/// The top of a blue race card: the user's place on the left, time and today's score on the right.
private struct RacePlace: View {
    let standings: Standings
    let trailingTitle: String
    let trailingDetail: String?

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var title: String {
        guard standings.hasScores else { return standings.count < 2 ? "Just you" : "All level" }
        return standings.you.map { Standings.ordinal($0.place) } ?? "\(standings.count) in"
    }

    var body: some View {
        HStack(alignment: .lastTextBaseline, spacing: 8) {
            Text(title)
                .fwfFont(standings.hasScores ? .place : .hero)
                .monospacedDigit()
                .contentTransition(.numericText())
            if standings.hasScores {
                Text("of \(standings.count)")
                    .fwfFont(.heading, weight: .medium)
            }
            Spacer(minLength: 4)
            VStack(alignment: .trailing, spacing: 2) {
                Text(trailingTitle)
                    .fwfFont(.heading, weight: .semibold)
                if let trailingDetail {
                    Text(trailingDetail)
                        .fwfFont(.detail)
                        .monospacedDigit()
                        .contentTransition(.numericText())
                }
            }
            .alignmentGuide(.lastTextBaseline) { $0[.lastTextBaseline] }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.6)
    }
}

/// The blue card for a race that's going on.
struct HeroRaceCard: View {
    enum Footer {
        /// One line about the next person up.
        case nextPerson
        /// The next person up beside the next person down.
        case bothNeighbors
    }

    let competition: CompetitionOverview
    let userId: String?
    /// Nil on the competition's own page, where the name is above the card.
    var showsName = true
    var footer: Footer = .nextPerson
    /// Bigger faces and more room, on iPad.
    var isWide = false

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var standings: Standings { competition.standings(for: userId) }

    private var todayText: String? {
        guard let today = standings.you?.today, standings.hasScores else { return nil }
        return "+\(ScoringValueFormatter.formatCompact(today, unit: competition.scoringUnit))\(competition.scoringUnit == .points ? "" : " \(ScoringValueFormatter.unitName(competition.scoringUnit))") today"
    }

    /// The name on the home card takes the place of the day count.
    private var trailingDetail: String? { showsName ? todayText : competition.days.progressText() }

    private var lineStyle: RaceLineStyle { isWide ? .wideHero : .hero }

    var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                words
            } else {
                drawing
            }
        }
        .padding(.horizontal, isWide ? 28 : 20)
        .padding(.vertical, isWide ? 24 : 18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .fwfBlueCard()
    }

    private var drawing: some View {
        VStack(alignment: .leading, spacing: 0) {
            if showsName {
                name.lineLimit(2).padding(.bottom, 4)
            }
            RacePlace(standings: standings, trailingTitle: competition.days.leftText(), trailingDetail: trailingDetail)
            Group {
                if standings.count > 1 {
                    RaceLineView(line: RaceLine(standings: standings), style: lineStyle)
                } else {
                    RaceLineupView(standings: standings, style: lineStyle)
                }
            }
            .padding(.top, isWide ? 20 : 14)

            FWFDivider(color: .white.opacity(0.25)).padding(.vertical, 13)
            footerView
        }
    }

    private var name: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(competition.competitionName)
                .fwfFont(.name)
                .multilineTextAlignment(.leading)
            Spacer(minLength: 8)
            FWFChevron(color: .white)
        }
    }

    @ViewBuilder
    private var footerView: some View {
        let above = standings.nextAbove.flatMap { standings.gap(to: $0) }
        let below = standings.nextBelow.flatMap { standings.gap(to: $0) }
        if standings.count < 2 {
            Text("There's room for friends. Invite them any time.").fwfFont(.detail)
        } else if !standings.hasScores {
            Text("Nobody has scored yet.").fwfFont(.detail)
        } else if footer == .bothNeighbors, let above, let below {
            HStack(alignment: .top, spacing: 12) {
                neighbor(above, change: standings.neighborChangeText(for: above))
                Rectangle().fill(.white.opacity(0.25)).frame(width: 1)
                neighbor(below, change: standings.neighborChangeText(for: below))
            }
            .fixedSize(horizontal: false, vertical: true)
        } else if let gap = standings.headlineGap {
            if footer == .bothNeighbors {
                neighbor(gap, change: standings.placesMovedText ?? gap.changeText)
            } else {
                oneLine(gap)
            }
        }
    }

    private func oneLine(_ gap: RaceGap) -> some View {
        let change: String?
        if standings.placesMovedText == nil, gap.change == .passed, gap.direction == .ahead {
            // Names keep their capital: "gap grew 24 today", but "Marcus passed you today"
            change = gap.changeText
        } else {
            change = (standings.placesMovedText ?? gap.changeText).map { $0.prefix(1).lowercased() + $0.dropFirst() }
        }
        return (Text(gap.title).fontWeight(.semibold) + Text(change.map { " · \($0)" } ?? ""))
            .fwfFont(.detail)
            .lineLimit(2)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func neighbor(_ gap: RaceGap, change: String?) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(gap.title).fwfFont(.detail, weight: .semibold)
            if let change {
                Text(change).fwfFont(.caption)
            }
        }
        .lineLimit(2)
        .minimumScaleFactor(0.85)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// The same facts without the line, for very large text.
    private var words: some View {
        VStack(alignment: .leading, spacing: 10) {
            if showsName {
                Text(competition.competitionName).fwfFont(.name)
            }
            if standings.hasScores, let you = standings.you {
                VStack(alignment: .leading, spacing: 0) {
                    Text(Standings.ordinal(you.place)).fwfFont(.place)
                    Text("of \(standings.count)").fwfFont(.body, weight: .semibold)
                }
            } else {
                Text(standings.count < 2 ? "Only you so far" : "All level").fwfFont(.title)
            }
            Text(competition.days.leftText()).fwfFont(.body, weight: .semibold)
            if let gap = standings.headlineGap {
                Text(gap.title).fwfFont(.body)
                // The next person up is often not first, and first place is who they're after
                if let leader = standings.leader, leader.userId != gap.racer.userId, let gapToFirst = standings.gap(to: leader) {
                    Text("\(gapToFirst.title) in 1st").fwfFont(.body)
                }
            }
            if let todayText {
                Text(todayText).fwfFont(.body)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// The blue card for a competition that hasn't started: everyone level, with open places.
struct UpcomingRaceCard: View {
    let competition: CompetitionOverview
    let userId: String?
    var showsName = true
    var isWide = false

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var standings: Standings { competition.standings(for: userId) }

    private var startText: String { competition.days.startText() }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if showsName {
                HStack(alignment: .firstTextBaseline) {
                    Text(competition.competitionName).fwfFont(.name).multilineTextAlignment(.leading)
                    Spacer(minLength: 8)
                    FWFChevron(color: .white)
                }
                .padding(.bottom, 8)
            }
            FWFAdaptiveStack(verticalAlignment: .firstTextBaseline) {
                Text("Starts \(startText)")
                    .fwfFont(.display)
                    .minimumScaleFactor(0.7)
                Spacer(minLength: 0)
                VStack(alignment: dynamicTypeSize.isAccessibilitySize ? .leading : .trailing, spacing: 2) {
                    Text(competition.days.lengthText).fwfFont(.heading, weight: .semibold)
                    Text(competition.days.rangeText).fwfFont(.detail)
                }
            }
            if !dynamicTypeSize.isAccessibilitySize {
                RaceLineupView(standings: standings,
                               places: isWide ? 8 : 5,
                               style: isWide ? .wideHero : .hero)
                    .padding(.top, 18)
            }
            FWFDivider(color: .white.opacity(0.25)).padding(.vertical, 13)
            Text(competition.days.untilStart() == 1
                 ? "Everyone starts level at midnight tonight."
                 : "Everyone starts level at midnight on \(startText).")
                .fwfFont(.detail)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, isWide ? 28 : 20)
        .padding(.vertical, isWide ? 24 : 18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .fwfBlueCard()
    }
}

/// The white card for the other races that are going on.
struct CompactRaceCard: View {
    let competition: CompetitionOverview
    let userId: String?

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var standings: Standings { competition.standings(for: userId) }

    private var gapText: String {
        guard standings.count > 1 else { return "Only you so far" }
        guard let gap = standings.headlineGap else { return "Nobody has scored yet" }
        let isFirst = gap.direction == .ahead && gap.racer.place == 1
        return gap.title + (isFirst ? " in 1st" : "")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            FWFAdaptiveStack(verticalAlignment: .firstTextBaseline) {
                Text(competition.competitionName)
                    .fwfFont(.heading)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Text(competition.days.leftText())
                    .fwfFont(.detail)
                    .foregroundStyle(Color("InkSoft"))
                    .layoutPriority(1)
            }
            HStack(spacing: 20) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(standings.hasScores ? standings.you.map { Standings.ordinal($0.place) } ?? "" : "Level")
                        .fwfFont(.title)
                        .monospacedDigit()
                    if standings.hasScores {
                        Text("of \(standings.count)")
                            .fwfFont(.detail)
                            .foregroundStyle(Color("InkSoft"))
                    }
                }
                .fixedSize()
                if !dynamicTypeSize.isAccessibilitySize {
                    Spacer(minLength: 0)
                    RaceLineView(line: RaceLine(standings: standings, detail: .compact), style: .small)
                        .frame(maxWidth: 190)
                }
            }
            Text(gapText)
                .fwfFont(.detail, weight: .semibold)
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(Color("Ink"))
        .frame(maxWidth: .infinity, alignment: .leading)
        .fwfCard(padding: 18)
    }
}

/// One competition in the list beside an open competition, on a wide iPad.
struct SidebarRaceRow: View {
    let competition: CompetitionOverview
    let userId: String?
    let isSelected: Bool

    private var standings: Standings { competition.standings(for: userId) }

    private var detail: String {
        [standings.headlineGap?.title, competition.days.leftText()].compactMap { $0 }.joined(separator: " · ")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            FWFAdaptiveStack(verticalAlignment: .firstTextBaseline) {
                Text(competition.competitionName).fwfFont(.heading)
                Spacer(minLength: 0)
                if standings.hasScores, let you = standings.you {
                    Text(Standings.ordinal(you.place)).fwfFont(.heading)
                }
            }
            Text(detail)
                .fwfFont(.detail)
                .foregroundStyle(isSelected ? .white : Color("InkSoft"))
        }
        .multilineTextAlignment(.leading)
        .foregroundStyle(isSelected ? .white : Color("Ink"))
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
        .background(isSelected ? Color("BrandFill") : Color("Surface"))
        .fwfCard(padding: 0, cornerRadius: 20)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
