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

    private var ordinal: String? { placement.map(Standings.ordinal) }

    /// "4th of 5"
    var placeText: String? { ordinal.map { "\($0) of \(memberCount)" } }

    // MARK: - Headline

    /// The big line: "You won.", "Strong showing."
    var headline: String {
        guard standings.you != nil else { return isFinal ? "It's over." : "Almost over." }
        guard standings.hasScores else { return "Nobody scored." }
        switch outcome {
        case .won: return isTied ? "You tied for 1st." : "You won."
        case .last: return "Every day counts."
        case .mid:
            if !isFinal && isFirst { return isTied ? "Level in 1st." : "In the lead." }
            return isOnPodium ? "On the podium." : "Strong showing."
        }
    }

    /// How close it was: "55 points ahead of Alice", "290 from the podium", "Tied with Alice".
    /// - Parameter spelledOut: writes "55 points" rather than "55", where the line stands on its own.
    func margin(spelledOut: Bool = false) -> String? {
        guard let you = standings.you, standings.hasScores else { return nil }
        guard standings.count > 1 else { return "You had it to yourself" }

        let others = standings.racers.filter { !$0.isYou && $0.score == you.score }
        if you.place == 1, !others.isEmpty {
            switch others.count {
            case 1: return "Tied with \(others[0].shortName)"
            case 2: return "Tied with \(others[0].shortName) and \(others[1].shortName)"
            default: return "Tied with \(others.count) others"
            }
        }

        if you.place > 3, let third = standings.racers.last(where: { $0.place <= 3 }), let gap = standings.gap(to: third) {
            return "\(amount(gap, spelledOut: spelledOut)) from the podium"
        }
        guard let gap = standings.headlineGap else { return nil }
        switch gap.direction {
        case .ahead: return "\(amount(gap, spelledOut: spelledOut)) behind \(gap.racer.shortName)"
        case .behind: return "\(amount(gap, spelledOut: spelledOut)) ahead of \(gap.racer.shortName)"
        case .level: return gap.title
        }
    }

    private func amount(_ gap: RaceGap, spelledOut: Bool) -> String {
        guard spelledOut, standings.unit == .points else { return gap.amount }
        return "\(gap.amount) \(gap.amount == "1" || gap.amount == "Under 1" ? "point" : "points")"
    }

    /// The line under the headline: "55 points ahead of Alice" after a win, and with the place for
    /// everyone else: "4th of 5 · 290 from the podium".
    var subline: String {
        guard standings.you != nil else { return isFinal ? "The final results are in." : "The final scores are still coming in." }
        guard standings.hasScores else { return "No activity came in for anyone." }
        if won { return margin(spelledOut: true) ?? "" }
        return [placeText, margin()].compactMap { $0 }.joined(separator: " · ")
    }

    /// Shown until the results are final.
    static let notFinalNote = "Late activity can still change this. Results are final in about a day."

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

    private var endedText: String { "ended \(competition.days.lastDay.fwfMonthDay)" }

    /// "You won · ended Dec 20", "3rd of 8 · ended Dec 20" or "1st of 8 so far · ended Dec 20"
    var rowSubtitle: String {
        guard let placeText else { return endedText.prefix(1).uppercased() + endedText.dropFirst() }
        if won { return "\(isTied ? "You tied for 1st" : "You won") · \(endedText)" }
        return "\(placeText)\(isFinal ? "" : " so far") · \(endedText)"
    }

    /// Like `rowSubtitle`, with how close a win was: "Won by 55 · ended Dec 22"
    var recapSubtitle: String {
        guard won, !isTied, let gap = standings.headlineGap else { return rowSubtitle }
        return "Won by \(gap.amount.prefix(1).lowercased() + gap.amount.dropFirst()) · \(endedText)"
    }

    /// The whole result as one sentence for VoiceOver.
    var spokenDescription: String {
        guard let you = standings.you, let placeText else { return "\(competition.competitionName), \(endedText)." }
        let score = ScoringValueFormatter.format(you.score, unit: standings.unit)
        return "\(competition.competitionName). You finished \(placeText) with \(score), \(endedText)."
    }

    // MARK: - The competition's own page

    var standingsTitle: String { isFinal ? "Final standings" : "Standings so far" }

    var rematchTitle: String {
        guard isFinal else { return "Start a rematch" }
        return won && !isTied ? "Defend your title" : "Demand a rematch"
    }

    // MARK: - Sharing

    /// The friends who get the picture don't know who "you" is, so it uses the name.
    private var ownFirstName: String {
        competition.currentResults.first { $0.userId == userId }?.firstName ?? ""
    }

    /// The big line on the shared picture: "Jordan won.", "4th of 5."
    var shareHeadline: String {
        guard let placeText else { return "Final results." }
        guard won, !ownFirstName.isEmpty else { return isFinal ? "\(placeText)." : "\(placeText) so far." }
        return isTied ? "\(ownFirstName) tied for 1st." : "\(ownFirstName) won."
    }

    /// The line under it: "55 points ahead of Alice", "Jordan · 2,585 points"
    var shareSubline: String {
        if won { return margin(spelledOut: true) ?? "" }
        guard let you = standings.you else { return "" }
        let score = ScoringValueFormatter.formatCompact(you.score, unit: standings.unit)
        return "\(ownFirstName) · \(score) \(ScoringValueFormatter.longUnitName(standings.unit))"
    }

    /// The name under a face on the shared picture.
    func shareName(for entry: PodiumEntry) -> String {
        entry.racer.isYou ? ownFirstName : entry.racer.shortName
    }

    /// The sentence that goes with the shared picture. The trophy is for a win only.
    var shareText: String {
        guard let placeText, standings.hasScores else { return "Check out my results on Fit with Friends!" }
        let name = competition.competitionName
        guard isFinal else {
            return "I'm \(placeText) in \(name) on Fit with Friends, with the final scores still coming in. 💪"
        }
        switch outcome {
        case .won: return "🏆 I finished \(placeText) in \(name) on Fit with Friends!"
        case .mid: return "I finished \(placeText) in \(name) on Fit with Friends. 💪"
        case .last: return "I logged \(competition.days.count) days in \(name) on Fit with Friends and never quit. 💪"
        }
    }
}
