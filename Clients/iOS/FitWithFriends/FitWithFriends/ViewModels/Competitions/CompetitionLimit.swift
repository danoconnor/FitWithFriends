//
//  CompetitionLimit.swift
//  FitWithFriends
//
//  How many private competitions someone can be in at once: one for free, ten with Pro. The server
//  has the last word; this explains it before they fill in a form or tap Join.
//

import Foundation

struct CompetitionLimit: Equatable {
    static let freeCount = 1
    static let proCount = 10

    let isUserPro: Bool
    /// The one that ends first, which is when there's room again. Nil when only the server knows
    /// about the limit, because the scores here are old.
    let nextToEnd: CompetitionOverview?

    /// Nil while there's room for another one. Public competitions don't count.
    init?(competitions: [CompetitionOverview], isUserPro: Bool, now: Date = Date()) {
        // The server stops counting a competition on its last day
        let counted = competitions.filter { !$0.isPublic && $0.days.left(now: now) > 0 }
        guard counted.count >= (isUserPro ? Self.proCount : Self.freeCount) else { return nil }
        self.init(reachedBy: counted, isUserPro: isUserPro)
    }

    /// For when the server said no.
    init(reachedBy competitions: [CompetitionOverview], isUserPro: Bool) {
        self.isUserPro = isUserPro
        nextToEnd = competitions.filter { !$0.isPublic }.min { $0.days.lastDay < $1.days.lastDay }
    }

    var canUpgrade: Bool { !isUserPro }

    var title: String {
        if isUserPro { return String(localized: "You're already in \(Self.proCount)", comment: "A number of competitions, always 10") }
        guard let nextToEnd, nextToEnd.days.untilStart() > 0 else { return String(localized: "You already have one running", comment: "A competition") }
        return String(localized: "You already have one coming up", comment: "A competition")
    }

    /// "Free runs one at a time. Move More, Win More ends Dec 22."
    var message: String {
        let rule = isUserPro
            ? String(localized: "Pro runs up to \(Self.proCount) at a time.", comment: "How many competitions, always 10")
            : String(localized: "Free runs one at a time.", comment: "The app without Pro allows one competition at a time")
        guard let nextToEnd else { return rule }
        let ends = String(localized: "\(nextToEnd.competitionName) ends \(nextToEnd.days.lastDay.fwfMonthDay).", comment: "A competition's name and a date")
        return "\(rule) \(ends)"
    }
}
