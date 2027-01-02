//
//  CompetitionDescription.swift
//  FitWithFriends
//
//  Created by Dan O'Connor on 2/21/22.
//

import Foundation

/// This description contains details about the competition and is provided when a user clicks a join competition link, but has not yet joined the competition
public class CompetitionDescription: Codable {
    struct Member: Codable, Equatable {
        let userId: String
        let firstName: String
        let lastName: String
    }

    let adminName: String
    let competitionName: String
    let numMembers: UInt
    let competitionStart: Date
    let competitionEnd: Date

    // Older servers don't send these
    let adminUserId: String?
    let scoringRules: ScoringRules?
    /// The person who started it and then the others by name. Can be fewer people than `numMembers`.
    let members: [Member]?

    /// The server sends whole days as UTC dates.
    var days: CompetitionDays {
        CompetitionDays(start: competitionStart.convertFromUTCToCurrentTimezone() ?? competitionStart,
                        end: competitionEnd.convertFromUTCToCurrentTimezone() ?? competitionEnd)
    }

    /// This init is used for testing and mock data. Production code will decode the entity from JSON
    init(adminName: String = "Admin Name",
         competitionName: String = "Test Competition",
         start: Date = Date(),
         end: Date = Date(),
         numMembers: UInt = 0,
         adminUserId: String? = nil,
         scoringRules: ScoringRules? = nil,
         members: [Member]? = nil) {
        self.adminName = adminName
        self.competitionName = competitionName
        competitionStart = start
        competitionEnd = end
        self.numMembers = numMembers
        self.adminUserId = adminUserId
        self.scoringRules = scoringRules
        self.members = members
    }
}
