//
//  CompetitionResult.swift
//  FitWithFriends
//
//  How an ended competition turned out for one person. The results popup, the rows on the home
//  screen, a finished competition's own page and the shared picture all use this, so they describe
//  a result the same way.
//

import Foundation

struct CompetitionResult {
    enum Outcome {
        /// First place, alone or shared.
        case won
        case mid
        case last
    }

    /// One step of the podium.
    struct PodiumEntry: Identifiable {
        /// Where the step goes: 1 in the middle, 2 on the left, 3 on the right.
        let position: Int
        let racer: Racer
        /// The score without its unit.
        let score: String

        var id: String { racer.userId }
        /// The number on the step. People with the same score share it.
        var place: Int { racer.place }
    }

    let competition: CompetitionOverview
    let userId: String?
    let standings: Standings

    init(competition: CompetitionOverview, userId: String?) {
        self.competition = competition
        self.userId = userId
        standings = competition.standings(for: userId)
    }

    /// Until the results are final, nothing here claims a final place or a win. (The results
    /// popup only ever shows competitions whose results are final.)
    var isFinal: Bool { competition.areResultsFinal }

    /// The user's place, or `nil` when they aren't in the results.
    var placement: Int? { standings.you?.place }

    var memberCount: Int { standings.count }

    var isOnPodium: Bool { (placement ?? .max) <= 3 }

    /// First place means something only when somebody scored.
    private var isFirst: Bool { placement == 1 && standings.hasScores }

    private var isTied: Bool { standings.you?.isTied ?? false }

    var outcome: Outcome {
        guard isFinal, let you = standings.you, standings.hasScores else { return .mid }
        if you.place == 1 { return .won }
        // Nobody finished below the user
        return standings.nextBelow == nil ? .last : .mid
    }

    var won: Bool { outcome == .won }

    /// "4th of 5"
    var placeText: String? { placement.map { Standings.ordinal($0, of: memberCount) } }

    // MARK: - Headline

    /// The big line: "You won.", "Strong showing."
    var headline: String {
        guard standings.you != nil else { return isFinal ? String(localized: "It's over.", comment: "A competition has ended") : String(localized: "Almost over.", comment: "A competition has ended, and the last scores are coming in") }
        guard standings.hasScores else { return String(localized: "Nobody scored.") }
        switch outcome {
        case .won: return isTied ? String(localized: "You tied for 1st.") : String(localized: "You won.")
        case .last: return String(localized: "Every day counts.", comment: "Cheers up someone who came last")
        case .mid:
            if !isFinal && isFirst { return isTied
                ? String(localized: "Level in 1st.", comment: "The user shares first place while the last scores come in")
                : String(localized: "In the lead.") }
            return isOnPodium
                ? String(localized: "On the podium.", comment: "The user came 2nd or 3rd")
                : String(localized: "Strong showing.", comment: "Praise for someone in the middle of the results")
        }
    }

    /// How close it was: "55 points ahead of Alice", "290 from the podium", "Tied with Alice".
    /// - Parameter spelledOut: writes "55 points" rather than "55", where the line stands on its own.
    func margin(spelledOut: Bool = false) -> String? {
        guard let you = standings.you, standings.hasScores else { return nil }
        guard standings.count > 1 else { return String(localized: "You had it to yourself", comment: "Nobody else was in the competition") }

        let others = standings.racers.filter { !$0.isYou && $0.score == you.score }
        if you.place == 1, !others.isEmpty {
            switch others.count {
            case 1: return String(localized: "Tied with \(others[0].shortName)")
            case 2: return String(localized: "Tied with \(others[0].shortName) and \(others[1].shortName)")
            default: return String(localized: "Tied with \(others.count) others", comment: "Always 3 or more people")
            }
        }

        if you.place > 3, let third = standings.racers.last(where: { $0.place <= 3 }), let gap = standings.gap(to: third) {
            return String(localized: "\(amount(gap, spelledOut: spelledOut)) from the podium", comment: "How much the user was short of 3rd place: '290 from the podium'")
        }
        guard let gap = standings.headlineGap else { return nil }
        return gap.title(amount: amount(gap, spelledOut: spelledOut))
    }

    private func amount(_ gap: RaceGap, spelledOut: Bool) -> String {
        guard spelledOut, standings.unit == .points else { return gap.amount }
        return gap.isOneOrLess
            ? String(localized: "\(gap.amount) point", comment: "The number is '1' or 'Under 1'")
            : ScoringValueFormatter.withLongUnit(gap.amount, unit: .points)
    }

    /// The line under the headline: "55 points ahead of Alice" after a win, and with the place for
    /// everyone else: "4th of 5 · 290 from the podium".
    var subline: String {
        guard standings.you != nil else { 
            return isFinal ? String(localized: "The final results are in.") : String(localized: "The final scores are still coming in.")
        }
        guard standings.hasScores else { return String(localized: "No activity came in for anyone.") }
        if won { return margin(spelledOut: true) ?? "" }
        return [placeText, margin()].compactMap { $0 }.joined(separator: " · ")
    }

    /// Shown until the results are final.
    static var notFinalNote: String { String(localized: "Late activity can still change this. Results are final in about a day.") }

    // MARK: - Podium

    /// The top three, best first. When the user came lower they aren't here.
    var podiumEntries: [PodiumEntry] {
        standings.racers.prefix(3).enumerated().map { index, racer in
            PodiumEntry(position: index + 1,
                        racer: racer,
                        score: ScoringValueFormatter.formatCompact(racer.score, unit: standings.unit))
        }
    }

    /// Whether the user is on one of the podium's three steps.
    var isUserOnPodium: Bool { podiumEntries.contains { $0.racer.isYou } }

    // MARK: - Lists

    /// "Ended Dec 20"
    private var endedText: String { String(localized: "Ended \(competition.days.lastDay.fwfMonthDay)", comment: "A date: 'Ended Dec 20'") }

    /// "You won · ended Dec 20", "3rd of 8 · ended Dec 20" or "1st of 8 so far · ended Dec 20"
    var rowSubtitle: String {
        guard let placeText else { return endedText }
        let outcome: String
        if won {
            outcome = isTied ? String(localized: "You tied for 1st") : String(localized: "You won")
        } else {
            outcome = isFinal ? placeText : String(localized: "\(placeText) so far", comment: "'4th of 5 so far'")
        }
        return "\(outcome) · \(endedText.inMidSentence)"
    }

    /// Like `rowSubtitle`, with how close a win was: "Won by 55 · ended Dec 22"
    var recapSubtitle: String {
        guard won, !isTied, let gap = standings.headlineGap else { return rowSubtitle }
        let outcome = String(localized: "Won by \(gap.amount.inMidSentence)", comment: "How far ahead the user was: 'Won by 55', 'Won by 17 min'")
        return "\(outcome) · \(endedText.inMidSentence)"
    }

    /// The whole result as one sentence for VoiceOver.
    var spokenDescription: String {
        guard let you = standings.you, let placeText else { return "\(competition.competitionName), \(endedText.inMidSentence)." }
        let score = ScoringValueFormatter.format(you.score, unit: standings.unit)
        return String(localized: "\(competition.competitionName). You finished \(placeText) with \(score), \(endedText.inMidSentence).",
                      comment: "'Step Showdown. You finished 1st of 5 with 4,115 pts, ended Dec 20.' Read aloud.")
    }

    // MARK: - The competition's own page

    var standingsTitle: String { isFinal ? String(localized: "Final standings") : String(localized: "Standings so far") }

    var rematchTitle: String {
        guard isFinal else { return String(localized: "Start a rematch") }
        return won && !isTied ? String(localized: "Defend your title") : String(localized: "Demand a rematch")
    }

    // MARK: - Sharing

    /// The friends who get the picture don't know who "you" is, so it uses the name.
    private var ownFirstName: String {
        competition.currentResults.first { $0.userId == userId }?.firstName ?? ""
    }

    /// The big line on the shared picture: "Jordan won.", "4th of 5."
    var shareHeadline: String {
        guard let placeText else { return String(localized: "Final results.") }
        guard won, !ownFirstName.isEmpty else {
            return isFinal
                ? String(localized: "\(placeText).", comment: "A headline: '4th of 5.'")
                : String(localized: "\(placeText) so far.", comment: "A headline: '4th of 5 so far.'")
        }
        return isTied
            ? String(localized: "\(ownFirstName) tied for 1st.", comment: "A name. On the picture people share with friends.")
            : String(localized: "\(ownFirstName) won.", comment: "A name. On the picture people share with friends.")
    }

    /// The line under it: "55 points ahead of Alice", "Jordan · 2,585 points"
    var shareSubline: String {
        if won { return margin(spelledOut: true) ?? "" }
        guard let you = standings.you else { return "" }
        let score = ScoringValueFormatter.formatCompact(you.score, unit: standings.unit)
        return "\(ownFirstName) · \(ScoringValueFormatter.withLongUnit(score, unit: standings.unit))"
    }

    /// The name under a face on the shared picture.
    func shareName(for entry: PodiumEntry) -> String {
        entry.racer.isYou ? ownFirstName : entry.racer.shortName
    }

    /// The sentence that goes with the shared picture. The trophy is for a win only.
    var shareText: String {
        guard let placeText, standings.hasScores else { return String(localized: "Check out my results on Fit with Friends!") }
        let name = competition.competitionName
        guard isFinal else {
            return String(localized: "I'm \(placeText) in \(name) on Fit with Friends, with the final scores still coming in. 💪", comment: "A message to friends: 'I'm 2nd of 5 in Step Showdown…'")
        }
        switch outcome {
        case .won: return String(localized: "🏆 I finished \(placeText) in \(name) on Fit with Friends!", comment: "A message to friends: 'I finished 1st of 5 in Step Showdown…'")
        case .mid: return String(localized: "I finished \(placeText) in \(name) on Fit with Friends. 💪", comment: "A message to friends: 'I finished 3rd of 5 in Step Showdown…'")
        case .last: return String(localized: "I logged \(competition.days.count) days in \(name) on Fit with Friends and never quit. 💪", comment: "A message to friends")
        }
    }
}
