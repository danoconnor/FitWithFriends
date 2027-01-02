//
//  WatchCompetitionSummary.swift
//  FitWithFriends Watch App
//
//  What the watch says about one competition. The numbers come from the same places as on the
//  phone, so the two never disagree.
//

import Foundation

struct WatchCompetitionSummary {
    enum Stage {
        case upcoming
        case active
        /// Over, with the last scores still coming in.
        case soFar
        case final
    }

    let competition: CompetitionOverview
    let userId: String?
    let result: CompetitionResult
    private let now: Date

    init(competition: CompetitionOverview, userId: String?, now: Date = Date()) {
        self.competition = competition
        self.userId = userId
        self.now = now
        result = CompetitionResult(competition: competition, userId: userId)
    }

    var standings: Standings { result.standings }
    private var unit: ScoringUnit { standings.unit }

    var stage: Stage {
        switch competition.bucket {
        case .upcoming: return .upcoming
        case .active: return .active
        case .completed: return result.isFinal ? .final : .soFar
        }
    }

    /// The biggest text: "3rd", "Starts Friday", "You won."
    var headline: String {
        switch stage {
        case .upcoming: return "Starts \(competition.days.startText(now: now))"
        case .soFar, .final: return result.headline
        case .active:
            guard standings.hasScores else { return standings.count < 2 ? "Just you" : "All level" }
            return standings.you.map { Standings.ordinal($0.place) } ?? "\(standings.count) in"
        }
    }

    /// "of 5", beside a place.
    var headlineDetail: String? {
        stage == .active && standings.hasScores && standings.you != nil ? "of \(standings.count)" : nil
    }

    /// The user, the next person up and first place. Everyone else is a dot.
    var line: RaceLine? {
        guard stage == .active || stage == .soFar, standings.count > 1 else { return nil }
        return RaceLine(standings: standings, detail: .rivals)
    }

    /// The text under the line, most important first.
    var details: [String] {
        switch stage {
        case .upcoming:
            let days = competition.days
            let untilStart = days.untilStart(now: now)
            return [untilStart == 1 ? "1 day to go" : "\(untilStart) days to go",
                    "\(days.rangeText) · \(standings.count < 2 ? "only you so far" : "\(standings.count) \(competition.isPublic ? "people" : "friends")")"]
        case .active:
            return activeDetails
        case .soFar:
            return [result.placeText.map { "\($0) so far" }, result.margin(), "Final in about a day"].compactMap { $0 }
        case .final:
            // The podium says who won, so this is only about the user
            return [result.won ? result.margin() : (standings.hasScores ? result.placeText : nil)].compactMap { $0 }
        }
    }

    /// For the smallest watches, where two lines fit: what matters most, and how long is left.
    /// Old scores come with a line of their own, which then takes the second one's place.
    func shortDetails(withStaleScores isStale: Bool) -> [String] {
        let details = details
        guard let first = details.first, let last = details.last, details.count > 1 else { return details }
        return isStale ? [first] : [first, last]
    }

    private var activeDetails: [String] {
        let left = competition.days.leftText(now: now)
        guard standings.hasScores else {
            return [standings.count < 2 ? "Invite friends on your iPhone" : "Nobody has scored yet", left]
        }
        guard let you = standings.you else { return [left] }

        let today = you.today.flatMap { ScoringValueFormatter.isZero($0, unit: unit) ? nil : "+\(ScoringValueFormatter.formatCompact($0, unit: unit)) today" }
        let total = ScoringValueFormatter.format(you.score, unit: unit)
        let gap = standings.headlineGap.map { gap in
            // The line below says what's counted, and a number with its unit doesn't fit here
            unit == .steps ? gap.title.replacingOccurrences(of: " steps ", with: " ") : gap.title
        }
        let time = [left, today].compactMap { $0 }.joined(separator: " · ")

        // Points mean little without the others', but how far someone has walked is worth a line
        if unit == .points, let gap { return [gap, time] }
        return [gap, total, time].compactMap { $0 }
    }
}
