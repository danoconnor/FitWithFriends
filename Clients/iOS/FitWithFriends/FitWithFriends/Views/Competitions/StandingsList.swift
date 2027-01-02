//
//  StandingsList.swift
//  FitWithFriends
//
//  Everyone in a competition, best first, in one card.
//

import SwiftUI

struct StandingsList: View {
    let standings: Standings
    /// How many people to show. Nil for everyone.
    var limit: Int?
    /// "+332 today" under each name, while the competition is going on.
    var showsToday = false
    /// Opens a person's page. Nil where the user can't see other people's days.
    var onOpenPerson: ((Racer) -> Void)?

    private var racers: [Racer] { limit.map { Array(standings.racers.prefix($0)) } ?? standings.racers }

    var body: some View {
        // Lazy, since a public competition can have hundreds of people
        LazyVStack(spacing: 0) {
            ForEach(Array(racers.enumerated()), id: \.element.id) { index, racer in
                if index > 0 { FWFDivider(inset: 64) }
                if let onOpenPerson {
                    Button { onOpenPerson(racer) } label: { row(racer, showsChevron: true) }
                        .buttonStyle(FWFPressableStyle())
                } else {
                    row(racer, showsChevron: false)
                }
            }
        }
        .fwfCard(padding: 0)
    }

    private func row(_ racer: Racer, showsChevron: Bool) -> some View {
        StandingsRow(racer: racer, unit: standings.unit, showsToday: showsToday, showsPlace: standings.hasScores, showsChevron: showsChevron)
    }
}

struct StandingsRow: View {
    let racer: Racer
    let unit: ScoringUnit
    var showsToday = false
    /// Places mean nothing before somebody has scored.
    var showsPlace = true
    var showsChevron = false

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var todayText: String? {
        guard showsToday, let today = racer.today else { return nil }
        return ScoringValueFormatter.todayText(today, unit: unit, showsUnit: false)
    }

    private var score: some View {
        Text(ScoringValueFormatter.formatCompact(racer.score, unit: unit))
            .fwfFont(.heading)
            .monospacedDigit()
            .contentTransition(.numericText())
            .foregroundStyle(Color("Ink"))
    }

    var body: some View {
        HStack(spacing: 12) {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 12) { medalAndFace }
                    name
                    score
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                medalAndFace
                name.frame(maxWidth: .infinity, alignment: .leading)
                score.layoutPriority(1)
            }
            if showsChevron { FWFChevron() }
        }
        .padding(.leading, 16)
        .padding(.trailing, 20)
        .padding(.vertical, 11)
        .frame(minHeight: 61)
        .background(racer.isYou ? Color("BrandSoft") : .clear)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spokenDescription)
        .accessibilityIdentifier("standingsRow")
    }

    @ViewBuilder
    private var medalAndFace: some View {
        if showsPlace { FWFMedal(place: racer.place) }
        FriendFace(racer, size: 36)
    }

    private var name: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(racer.listName)
                .fwfFont(.body, weight: racer.isYou ? .bold : .semibold)
                .foregroundStyle(Color("Ink"))
            if let todayText {
                Text(todayText)
                    .fwfFont(.caption)
                    .monospacedDigit()
                    .foregroundStyle(Color("InkSoft"))
            }
        }
        .multilineTextAlignment(.leading)
        .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
    }

    private var spokenDescription: String {
        let ordinal = Standings.ordinal(racer.place)
        let place = racer.isTied ? String(localized: "Tied for \(ordinal)", comment: "A place shared with others: 'Tied for 3rd'. Read aloud.") : ordinal
        let today = todayText.map { $0.replacingOccurrences(of: "+", with: "") }
        return [showsPlace ? place : nil, racer.listName, ScoringValueFormatter.format(racer.score, unit: unit), today]
            .compactMap { $0 }
            .joined(separator: ", ")
    }
}

#Preview {
    let results = [("James", "Park", 950.0), ("Sarah", "Kim", 1220), ("Jordan", "Taylor", 1600), ("Marcus", "Johnson", 1745), ("Alice", "Chen", 1745)]
        .enumerated()
        .map { UserCompetitionPoints(userId: "user\($0)", firstName: $1.0, lastName: $1.1, total: $1.2, today: 20) }
    ScrollView {
        StandingsList(standings: Standings(results: results, currentUserId: "user2", unit: .points), showsToday: true) { _ in }
            .padding(20)
    }
    .background(Color("Bg"))
}
