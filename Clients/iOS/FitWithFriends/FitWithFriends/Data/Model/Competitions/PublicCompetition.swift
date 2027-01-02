//
//  PublicCompetition.swift
//  FitWithFriends

import Foundation

public struct PublicCompetition: Decodable, Identifiable {
    let competitionId: UUID
    let displayName: String
    let startDate: Date
    let endDate: Date
    let memberCount: Int
    let isUserMember: Bool

    public var id: UUID { competitionId }

    /// The server sends whole days as UTC dates.
    var days: CompetitionDays {
        CompetitionDays(start: startDate.convertFromUTCToCurrentTimezone() ?? startDate,
                        end: endDate.convertFromUTCToCurrentTimezone() ?? endDate)
    }

    /// The end date is the last day that counts.
    var hasEnded: Bool { Date() >= days.end }
}

public struct PublicCompetitionsResponse: Decodable {
    let competitions: [PublicCompetition]
    let isUserPro: Bool
}
