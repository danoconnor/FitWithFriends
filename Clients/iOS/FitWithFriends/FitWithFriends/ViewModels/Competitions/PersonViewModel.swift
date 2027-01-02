//
//  PersonViewModel.swift
//  FitWithFriends
//
//  One person in a competition, day by day, next to the user's own days.
//

import Combine
import Foundation

@MainActor
final class PersonViewModel: ObservableObject {
    /// One day of the competition. A day without any activity has no summary.
    struct Day: Identifiable {
        let date: Date
        let summary: DailySummary?
        /// The user's own score that day. Nil on the user's own page.
        let yourScore: Double?

        var id: Date { date }
        var score: Double { summary?.points ?? 0 }
    }

    enum LoadState: Equatable { case loading, loaded, failed }

    @Published private(set) var competition: CompetitionOverview?
    @Published private(set) var loadState = LoadState.loading
    @Published private var theirDays: [DailySummary] = []
    @Published private var yourDays: [DailySummary] = []

    private let competitionManager: ICompetitionManager
    private let competitionId: UUID
    private let userId: String
    private let loggedInUserId: String?
    private let comparesWithYou: Bool
    private var overviewListener: AnyCancellable?

    /// - Parameter comparesWithYou: also loads the user's own days, to show next to somebody else's.
    init(competitionManager: ICompetitionManager, loggedInUserId: String?, competitionId: UUID, userId: String, comparesWithYou: Bool = true) {
        self.competitionManager = competitionManager
        self.competitionId = competitionId
        self.userId = userId
        self.loggedInUserId = loggedInUserId
        self.comparesWithYou = comparesWithYou
        competition = competitionManager.competitionOverviews[competitionId]
        overviewListener = competitionManager.competitionOverviewsPublisher
            .compactMap { $0[competitionId] }
            .receive(on: DispatchQueue.main)
            .sink { [weak self] in self?.competition = $0 }
    }

    var standings: Standings? { competition?.standings(for: loggedInUserId) }
    var racer: Racer? { standings?.racers.first { $0.userId == userId } }
    var isYou: Bool { userId == loggedInUserId }
    var unit: ScoringUnit { competition?.scoringUnit ?? .points }

    /// "1st of 5 · 390 ahead of you"
    var placeText: String? {
        guard let standings, let racer, standings.hasScores else { return nil }
        let place = Standings.ordinal(racer.place, of: standings.count)
        if isYou { return [place, standings.headlineGap?.title].compactMap { $0 }.joined(separator: " · ") }
        guard let gap = standings.gap(to: racer) else { return place }
        let gapText: String
        switch gap.direction {
        case .ahead: gapText = String(localized: "\(gap.amount) ahead of you", comment: "About someone else: '390 ahead of you'")
        case .behind: gapText = String(localized: "\(gap.amount) behind you", comment: "About someone else: '390 behind you'")
        case .level: gapText = String(localized: "tied with you", comment: "About someone else")
        }
        return "\(place) · \(gapText)"
    }

    /// The competition's days that have started, the latest first.
    var days: [Day] {
        guard let competition else { return [] }
        let competitionDays = competition.days
        let calendar = Calendar.current
        let theirs = Dictionary(theirDays.map { (calendar.startOfDay(for: $0.day), $0) }, uniquingKeysWith: { first, _ in first })
        let yours = Dictionary(yourDays.map { (calendar.startOfDay(for: $0.day), $0) }, uniquingKeysWith: { first, _ in first })

        let started = Date() >= competitionDays.firstDay ? competitionDays.number() : 0
        return (0..<started).reversed().compactMap { offset in
            guard let date = calendar.date(byAdding: .day, value: offset, to: competitionDays.firstDay) else { return nil }
            return Day(date: date, summary: theirs[date], yourScore: isYou ? nil : yours[date]?.points ?? 0)
        }
    }

    private var stats: DailyStats { DailyStats(summaries: theirDays, dayCount: days.count) }

    var statTexts: [StatText] {
        guard let competition, let racer else { return [] }
        return stats.personTexts(rules: competition.scoringRules, unit: unit, total: racer.score)
    }

    /// Only worth pointing out when there are other days to compare it with.
    var bestDay: Date? { days.count > 1 ? stats.bestDay : nil }

    func load() async {
        do {
            async let theirs = competitionManager.getUserCompetitionDetails(competitionId: competitionId, userId: userId)
            if comparesWithYou, !isYou, let loggedInUserId {
                // Without the user's own days the page still works, only the comparison is missing
                yourDays = (try? await competitionManager.getUserCompetitionDetails(competitionId: competitionId, userId: loggedInUserId))?.dailySummaries ?? []
            }
            theirDays = try await theirs.dailySummaries
            loadState = .loaded
        } catch is CancellationError {
            return
        } catch {
            Logger.traceError(message: "Failed to load user competition details", error: error)
            if theirDays.isEmpty { loadState = .failed }
        }
    }

    /// "420 cal · 38 min · 12 hr". Nil where the score says it all, as it does for steps.
    func detail(for day: Day) -> String? {
        guard let summary = day.summary else { return String(localized: "No activity recorded") }
        guard competition?.scoringRules.kind == .rings else { return nil }
        return ScoringRing.allCases
            // A number stays on the same line as its unit
            .map { $0.text(for: summary.amount(for: $0)).replacingOccurrences(of: " ", with: "\u{00A0}") }
            .joined(separator: " · ")
    }
}
