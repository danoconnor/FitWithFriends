//
//  Standings.swift
//  FitWithFriends
//
//  Who is where in a competition, and how far apart they are. Shared by the phone and the watch
//  so they always say the same thing.
//

import Foundation

/// One person in a competition's standings.
struct Racer: Identifiable, Equatable {
    let userId: String
    /// The first name, plus the last initial when two people in the competition share it.
    let shortName: String
    let fullName: String
    let initials: String
    let score: Double
    let today: Double?
    /// Starts at 1. People with the same score share a place.
    let place: Int
    let isTied: Bool
    let isYou: Bool
    /// The color of this person's face, different from the others' for as long as there are enough colors.
    let colorIndex: Int

    var id: String { userId }

    /// What to call this person in a list: "You", or their name.
    var listName: String { isYou ? Self.you : fullName }

    /// The same where there's little room: "You", or their first name.
    var shortListName: String { isYou ? Self.you : shortName }

    static var you: String { String(localized: "You", comment: "The user, in a list of people") }

    static func initials(firstName: String, lastName: String) -> String {
        let letters = [firstName, lastName].compactMap { $0.trimmingCharacters(in: .whitespaces).first }
        return letters.isEmpty ? "?" : String(letters).uppercased()
    }
}

/// Picks the colors of friends' faces.
enum FriendColors {
    static let count = 8

    /// The color someone gets when nobody else on the screen has it. It depends only on their user
    /// ID, so they look the same almost everywhere.
    static func preferredIndex(userId: String) -> Int {
        // FNV-1a, since Swift's own hash changes each time the app starts
        let hash = userId.lowercased().utf8.reduce(UInt64(0xcbf29ce484222325)) { ($0 ^ UInt64($1)) &* 0x100000001b3 }
        return Int((hash >> 32) % UInt64(count))
    }

    /// Colors for people shown together. Two of them only share one when there are more people than colors.
    static func indexes(userIds: [String]) -> [String: Int] {
        var uses = Array(repeating: 0, count: count)
        var indexes: [String: Int] = [:]
        // In a fixed order, so nobody changes color when the standings change
        for userId in userIds.sorted() where indexes[userId] == nil {
            let preferred = preferredIndex(userId: userId)
            let choices = (0 ..< count).map { (preferred + $0) % count }
            let fewest = uses.min() ?? 0
            let index = choices.first { uses[$0] == fewest } ?? preferred
            uses[index] += 1
            indexes[userId] = index
        }
        return indexes
    }
}

/// How far one person is from the current user.
struct RaceGap: Equatable {
    enum Direction: Equatable {
        /// The other person has more.
        case ahead
        /// The other person has less.
        case behind
        case level
    }

    /// What today's scores did to the gap.
    enum Change: Equatable {
        case grew(String)
        case shrank(String)
        /// One of the two went past the other today, so yesterday the gap was the other way round.
        case passed
    }

    let racer: Racer
    let direction: Direction
    /// The size of the gap with its unit, except for points: "145", "17 min", "1,930 steps".
    let amount: String
    /// The same without its unit: "1,930". For where the unit is already clear.
    let amountWithoutUnit: String
    /// The size of the gap as a bare, short number, for under a face: "145", "12.3K".
    let shortAmount: String
    /// Whether the amount takes a unit in the singular: "1 point", "Under 1 point".
    let isOneOrLess: Bool
    let change: Change?

    /// "145 behind Marcus", "380 ahead of Sarah" or "Tied with Alice", from the user's side.
    var title: String { title(amount: amount) }

    /// "1,930 behind Marcus"
    var titleWithoutUnit: String { title(amount: amountWithoutUnit) }

    /// The same with the amount written another way, such as "145 points".
    func title(amount: String) -> String {
        switch direction {
        case .ahead: return String(localized: "\(amount) behind \(racer.shortName)", comment: "How far the user is behind someone: '145 behind Marcus'")
        case .behind: return String(localized: "\(amount) ahead of \(racer.shortName)", comment: "How far the user is ahead of someone: '380 ahead of Sarah'")
        case .level: return String(localized: "Tied with \(racer.shortName)")
        }
    }

    /// "+145", "−380" or "tied", for under the other person's face.
    var signedAmount: String {
        switch direction {
        case .ahead: return "+\(shortAmount)"
        case .behind: return "\u{2212}\(shortAmount)"
        case .level: return String(localized: "tied", comment: "Under a face, where a gap like +145 would go")
        }
    }

    /// "Gap grew 24 today", "Lead shrank 12 today", "You passed Sarah today". Nil when today changed nothing.
    var changeText: String? {
        guard let change else { return nil }
        switch (direction, change) {
        case (.level, _): return nil
        case let (.ahead, .grew(amount)): return String(localized: "Gap grew \(amount) today", comment: "The gap to someone ahead of the user")
        case let (.ahead, .shrank(amount)): return String(localized: "Gap closed \(amount) today", comment: "The gap to someone ahead of the user got smaller")
        case (.ahead, .passed): return String(localized: "\(racer.shortName) passed you today")
        case let (.behind, .grew(amount)): return String(localized: "Lead grew \(amount) today", comment: "The user's lead over someone")
        case let (.behind, .shrank(amount)): return String(localized: "Lead shrank \(amount) today", comment: "The user's lead over someone")
        case (.behind, .passed): return String(localized: "You passed \(racer.shortName) today")
        }
    }
}

struct Standings: Equatable {
    /// Best first.
    let racers: [Racer]
    let unit: ScoringUnit

    init(results: [UserCompetitionPoints], currentUserId: String?, unit: ScoringUnit) {
        self.unit = unit

        var firstNameCounts: [String: Int] = [:]
        for result in results {
            firstNameCounts[result.firstName.lowercased(), default: 0] += 1
        }

        let sorted = results.sorted()
        var scoreCounts: [Double: Int] = [:]
        for result in sorted {
            scoreCounts[result.totalPoints ?? 0, default: 0] += 1
        }

        let colorIndexes = FriendColors.indexes(userIds: results.map(\.userId).filter { $0 != currentUserId })

        var racers: [Racer] = []
        for (index, result) in sorted.enumerated() {
            let score = result.totalPoints ?? 0
            let sharesPlace = racers.last.map { $0.score == score } ?? false

            var shortName = result.firstName.trimmingCharacters(in: .whitespaces)
            if firstNameCounts[result.firstName.lowercased(), default: 0] > 1,
               let lastInitial = result.lastName.trimmingCharacters(in: .whitespaces).first {
                shortName += " \(lastInitial)."
            }

            racers.append(Racer(userId: result.userId,
                                shortName: shortName,
                                fullName: result.displayName.trimmingCharacters(in: .whitespaces),
                                initials: Racer.initials(firstName: result.firstName, lastName: result.lastName),
                                score: score,
                                today: result.pointsToday,
                                place: sharesPlace ? racers[racers.count - 1].place : index + 1,
                                isTied: scoreCounts[score, default: 0] > 1,
                                isYou: result.userId == currentUserId,
                                colorIndex: colorIndexes[result.userId] ?? 0))
        }
        self.racers = racers
    }

    var count: Int { racers.count }

    var you: Racer? { racers.first { $0.isYou } }

    var leader: Racer? { racers.first }

    /// False until somebody has scored, when everyone is level and a place means nothing.
    var hasScores: Bool { racers.contains { $0.score > 0 } }

    /// The closest person with a higher score than the user.
    var nextAbove: Racer? {
        guard let you else { return nil }
        return racers.last { $0.score > you.score }
    }

    /// The closest person with a lower score than the user.
    var nextBelow: Racer? {
        guard let you else { return nil }
        return racers.first { $0.score < you.score }
    }

    /// The gap that matters most to the user: to the next person up, or for the leader, to second place.
    /// Nil when there's nobody else, or nobody has scored yet.
    var headlineGap: RaceGap? {
        guard let you, hasScores else { return nil }
        if let nextAbove { return gap(to: nextAbove) }
        if let level = racers.first(where: { !$0.isYou && $0.score == you.score }) { return gap(to: level) }
        return nextBelow.flatMap { gap(to: $0) }
    }

    /// How many places the user has moved since the day began: 3 is up three, -2 is down two.
    /// Nil when that isn't known, and on the first day, when everyone started level.
    var placesMovedToday: Int? {
        guard let you, let yourToday = you.today, !racers.contains(where: { $0.today == nil }) else { return nil }
        let scoresThisMorning = racers.map { $0.score - ($0.today ?? 0) }
        // Taking today's points off can leave a tiny remainder, which mustn't break a tie
        let tolerance = 0.001
        guard scoresThisMorning.contains(where: { $0 > tolerance }) else { return nil }
        let yourScoreThisMorning = you.score - yourToday
        let placeThisMorning = 1 + scoresThisMorning.filter { $0 > yourScoreThisMorning + tolerance }.count
        return placeThisMorning - you.place
    }

    /// "Up 3 places today" or "Down 2 places today". Nil for a smaller move, which the gaps to the
    /// people next to the user already tell.
    var placesMovedText: String? {
        guard let moved = placesMovedToday, abs(moved) >= 2 else { return nil }
        return moved > 0
            ? String(localized: "Up \(moved) places today", comment: "Always 2 or more")
            : String(localized: "Down \(-moved) places today", comment: "Always 2 or more")
    }

    /// What today did, for the gap to the person ahead and the gap to the person behind when both show.
    /// A move of several places goes with the people the user went past: behind them after moving up,
    /// ahead of them after moving down.
    func neighborChangeText(for gap: RaceGap) -> String? {
        guard let placesMovedText, let moved = placesMovedToday else { return gap.changeText }
        return (moved > 0) == (gap.direction == .behind) ? placesMovedText : gap.changeText
    }

    /// The gap between the user and another person. Nil for the user, or when they aren't in the standings.
    func gap(to racer: Racer) -> RaceGap? {
        guard let you, !racer.isYou else { return nil }

        // Work with the rounded numbers people see, so a gap always matches the two totals on screen
        let difference = ScoringValueFormatter.displayValue(racer.score, unit: unit)
            - ScoringValueFormatter.displayValue(you.score, unit: unit)

        let direction: RaceGap.Direction
        if racer.score == you.score {
            direction = .level
        } else {
            direction = racer.score > you.score ? .ahead : .behind
        }

        return RaceGap(racer: racer,
                       direction: direction,
                       amount: ScoringValueFormatter.difference(abs(difference), unit: unit),
                       amountWithoutUnit: ScoringValueFormatter.difference(abs(difference), unit: unit, showsUnit: false),
                       shortAmount: ScoringValueFormatter.shortDifference(abs(difference), unit: unit),
                       isOneOrLess: abs(difference) <= 1,
                       change: change(to: racer, from: you))
    }

    private func change(to racer: Racer, from you: Racer) -> RaceGap.Change? {
        guard let theirToday = racer.today, let yourToday = you.today else { return nil }

        // Positive when the gap is growing in the direction it already has
        let sign: Double = racer.score > you.score ? 1 : -1
        let growth = sign * (ScoringValueFormatter.displayValue(theirToday, unit: unit)
            - ScoringValueFormatter.displayValue(yourToday, unit: unit))
        let gapNow = abs(ScoringValueFormatter.displayValue(racer.score, unit: unit)
            - ScoringValueFormatter.displayValue(you.score, unit: unit))

        let amount = ScoringValueFormatter.difference(abs(growth), unit: unit)
        if ScoringValueFormatter.isZero(growth, unit: unit) { return nil }
        if growth < 0 { return .shrank(amount) }

        // They were level or the other way round this morning. On the first day everyone starts level,
        // so nobody has passed anybody.
        let yourScoreThisMorning = you.score - yourToday
        let theirScoreThisMorning = racer.score - theirToday
        let someoneHadScored = yourScoreThisMorning > 0 || theirScoreThisMorning > 0
        if growth > gapNow, someoneHadScored { return .passed }
        return .grew(amount)
    }

    /// "1st", "22nd"
    static func ordinal(_ place: Int) -> String {
        guard AppLanguage.isEnglish else {
            return String(localized: "place \(place)", comment: "A place in the standings: 3rd. English doesn't use this.")
        }
        let suffix: String
        switch (place % 100, place % 10) {
        case (11...13, _): suffix = "th"
        case (_, 1): suffix = "st"
        case (_, 2): suffix = "nd"
        case (_, 3): suffix = "rd"
        default: suffix = "th"
        }
        return "\(place)\(suffix)"
    }

    /// "4th of 5"
    static func ordinal(_ place: Int, of count: Int) -> String {
        String(localized: "\(ordinal(place)) of \(count)", comment: "A place in the standings: '4th of 5'")
    }
}

// MARK: - Short wording

extension Standings {
    /// What goes in the place of a place until somebody has scored: "All level" or "Just you".
    var notScoredText: String {
        count < 2
            ? String(localized: "Just you", comment: "Nobody else is in the competition yet")
            : String(localized: "All level", comment: "Everyone in the competition has the same score")
    }

    /// "5 in", for someone who isn't one of them.
    var peopleInText: String { String(localized: "\(count) in", comment: "How many people are in a competition") }

    /// "of 5", after a place.
    var outOfText: String { String(localized: "of \(count)", comment: "A number of people, after a large '3rd'") }
}

extension CompetitionOverview {
    func standings(for userId: String?) -> Standings {
        Standings(results: currentResults, currentUserId: userId, unit: scoringUnit)
    }

    /// "Only you so far", "4 friends" or, in a public competition, "120 people".
    var whoIsInText: String {
        let count = currentResults.count
        if count < 2 { return String(localized: "Only you so far", comment: "Nobody else is in the competition yet") }
        return isPublic
            ? String(localized: "\(count) people", comment: "In a competition")
            : String(localized: "\(count) friends", comment: "In a competition")
    }
}
