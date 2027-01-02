//
//  CompetitionOverview.swift
//  FitWithFriends
//
//  Created by Dan O'Connor on 12/28/20.
//

import Foundation

public class CompetitionOverview: Identifiable, Codable, Comparable {
    enum CodingKeys: String, CodingKey {
        case competitionId
        case competitionName
        case competitionStart
        case competitionEnd
        case currentResults
        case isUserAdmin
        case competitionState
        case isPublic
        case scoringRules
        case scoringUnit
    }

    let competitionId: UUID
    public var id: UUID { competitionId }
    let competitionName: String
    let currentResults: [UserCompetitionPoints]
    let competitionStart: Date
    let competitionEnd: Date
    let competitionState: CompetitionState
    let isPublic: Bool

    /// Scoring rule configuration for the competition. Legacy competitions (pre-feature) send
    /// no value; treat as the default rings rule so UI keeps rendering.
    let scoringRules: ScoringRules

    /// Unit string the leaderboard should use ("points", "meters", "steps", etc.). Always
    /// present on responses from a current server; falls back to the rule-derived unit otherwise.
    let scoringUnit: ScoringUnit

    /// If the current user is the admin of the competition
    let isUserAdmin: Bool

    var startDate: Date {
        competitionStart.convertFromUTCToCurrentTimezone() ?? competitionStart
    }

    var endDate: Date {
        competitionEnd.convertFromUTCToCurrentTimezone() ?? competitionEnd
    }

    /// The server keeps accepting late activity for about a day after a competition ends, then
    /// archives it. Until then the standings can still change, so nothing should name a winner
    /// or call them final.
    var areResultsFinal: Bool {
        return competitionState == .archived
    }

    var hasCompetitionStarted: Bool {
        return Date() >= days.firstDay
    }

    /// The end date is the last day that counts, so a competition is over at the end of that day.
    var hasCompetitionEnded: Bool {
        return areResultsFinal || Date() >= days.end
    }

    /// Which group the competition belongs to on the home screen.
    /// - Active: from the start of the first day to the end of the last day
    /// - Upcoming: before the first day
    /// - Completed: after the last day, or once the server has made the results final
    enum Bucket {
        case active
        case upcoming
        case completed

        fileprivate var sortOrder: Int {
            switch self {
            case .active: return 0
            case .upcoming: return 1
            case .completed: return 2
            }
        }
    }

    var bucket: Bucket {
        if hasCompetitionEnded { return .completed }
        if !hasCompetitionStarted { return .upcoming }
        return .active
    }

    /// This init is used for testing and mock data. Production code will decode the entity from JSON
    init(id: UUID = UUID(), name: String = "Test Competition", start: Date = Date(), end: Date = Date(), currentResults: [UserCompetitionPoints] = [], isUserAdmin: Bool = false, competitionState: CompetitionState = .notStartedOrActive, isPublic: Bool = false, scoringRules: ScoringRules = .default, scoringUnit: ScoringUnit? = nil) {
        competitionId = id
        competitionName = name
        competitionStart = start
        competitionEnd = end
        self.currentResults = currentResults
        self.isUserAdmin = isUserAdmin
        self.competitionState = competitionState
        self.isPublic = isPublic
        self.scoringRules = scoringRules
        self.scoringUnit = scoringUnit ?? ScoringUnit.derive(from: scoringRules)
    }

    public required init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        competitionId = try container.decode(UUID.self, forKey: .competitionId)
        competitionName = try container.decode(String.self, forKey: .competitionName)
        currentResults = try container.decode([UserCompetitionPoints].self, forKey: .currentResults)
        competitionStart = try container.decode(Date.self, forKey: .competitionStart)
        competitionEnd = try container.decode(Date.self, forKey: .competitionEnd)
        competitionState = try container.decode(CompetitionState.self, forKey: .competitionState)
        isPublic = try container.decode(Bool.self, forKey: .isPublic)
        isUserAdmin = try container.decode(Bool.self, forKey: .isUserAdmin)

        let rules = (try? container.decodeIfPresent(ScoringRules.self, forKey: .scoringRules)) ?? .default
        scoringRules = rules
        scoringUnit = (try? container.decodeIfPresent(ScoringUnit.self, forKey: .scoringUnit)) ?? ScoringUnit.derive(from: rules)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(competitionId, forKey: .competitionId)
        try container.encode(competitionName, forKey: .competitionName)
        try container.encode(currentResults, forKey: .currentResults)
        try container.encode(competitionStart, forKey: .competitionStart)
        try container.encode(competitionEnd, forKey: .competitionEnd)
        try container.encode(competitionState, forKey: .competitionState)
        try container.encode(isPublic, forKey: .isPublic)
        try container.encode(isUserAdmin, forKey: .isUserAdmin)
        try container.encode(scoringRules, forKey: .scoringRules)
        try container.encode(scoringUnit, forKey: .scoringUnit)
    }

    // MARK: Comparable

    /// Compares everything that's on screen. SwiftUI doesn't redraw a view whose values are equal,
    /// so leaving something out here means that it can stay on screen after it has changed.
    public static func == (lhs: CompetitionOverview, rhs: CompetitionOverview) -> Bool {
        return lhs.competitionId == rhs.competitionId
            && lhs.competitionName == rhs.competitionName
            && lhs.competitionStart == rhs.competitionStart
            && lhs.competitionEnd == rhs.competitionEnd
            && lhs.competitionState == rhs.competitionState
            && lhs.isPublic == rhs.isPublic
            && lhs.isUserAdmin == rhs.isUserAdmin
            && lhs.scoringRules == rhs.scoringRules
            && lhs.scoringUnit == rhs.scoringUnit
            && lhs.currentResults == rhs.currentResults
    }

    public static func < (lhs: CompetitionOverview, rhs: CompetitionOverview) -> Bool {
        // Active competitions first, then upcoming ones, then finished ones
        let lhsBucket = lhs.bucket, rhsBucket = rhs.bucket
        if lhsBucket != rhsBucket {
            return lhsBucket.sortOrder < rhsBucket.sortOrder
        }

        switch lhsBucket {
        case .active:
            // The one that ends the soonest first, then the one that has been going the longest
            if lhs.endDate != rhs.endDate { return lhs.endDate < rhs.endDate }
            if lhs.startDate != rhs.startDate { return lhs.startDate < rhs.startDate }
        case .upcoming:
            // The one that starts the soonest first
            if lhs.startDate != rhs.startDate { return lhs.startDate < rhs.startDate }
        case .completed:
            // The one that ended most recently first
            if lhs.endDate != rhs.endDate { return lhs.endDate > rhs.endDate }
        }

        // Anything that tells them apart, so the order doesn't change between refreshes
        return lhs.competitionId.uuidString < rhs.competitionId.uuidString
    }
}
