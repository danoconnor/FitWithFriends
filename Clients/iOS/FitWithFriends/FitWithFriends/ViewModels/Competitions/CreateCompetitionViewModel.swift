//
//  CreateCompetitionViewModel.swift
//  FitWithFriends
//
//  Created by Dan O'Connor on 11/29/21.
//

import Combine
import Foundation

@MainActor
public class CreateCompetitionViewModel: ObservableObject {
    /// A part of the form that a free account can't use.
    enum ProFeature {
        case steps
        case distance
        case workouts
        case someRings
        case extraRules
    }

    /// What the button at the bottom does.
    enum MainAction: Equatable {
        case create
        /// Buys Pro, then creates the competition.
        case startProAndCreate
        /// Buys Pro, which makes room for another competition.
        case goPro
        /// There's no room, and Pro is already on.
        case unavailable
    }

    /// The competition that was just made.
    struct Created: Equatable {
        /// Nil until the list of competitions has it.
        var competitionId: UUID?
        let name: String
        let days: CompetitionDays
        let rules: ScoringRules
    }

    enum InviteLink: Equatable {
        case loading
        case ready(URL)
        case failed
    }

    static let lengths = [3, 7, 14, 30]
    /// The server takes up to 30 days between the first day and the last.
    static let maxDaysAfterStart = 30
    static let moveFloorRange = 100.0 ... 1200.0
    static let exerciseFloorRange = 10.0 ... 60.0
    /// Goes past any goal Apple suggests, so the Stand ring can stay in but count for less:
    /// standing 12 hours with a floor of 24 is worth 50 points.
    static let standFloorRange = 6.0 ... 24.0
    static let dailyLimitStep = 50
    static let minDailyLimit = 100

    private let authenticationManager: IAuthenticationManager
    private let competitionManager: ICompetitionManager
    private let subscriptionManager: ISubscriptionManager
    private let serverEnvironmentManager: IServerEnvironmentManager
    private let calendar = Calendar.current
    /// The competitions there were before this one.
    private var existingIds = Set<UUID>()

    // MARK: The form

    /// What the user typed. Empty means they're happy with the suggestion.
    @Published var typedName = ""
    @Published private(set) var startDate: Date
    @Published private(set) var endDate: Date
    @Published var ruleKind: ScoringRules.Kind = .rings
    @Published private(set) var includedRings = Set(ScoringRing.allCases)
    @Published var dailyMetric: DailyMetric = .steps
    @Published var workoutMetric: WorkoutMetric = .duration
    /// Empty means every workout counts.
    @Published var workoutTypes: Set<UInt> = []

    @Published var hasGoalFloor = false
    @Published var moveFloor = 500.0
    @Published var exerciseFloor = 30.0
    @Published var standFloor = 12.0
    @Published var hasDailyLimit = false {
        didSet { if hasDailyLimit { dailyLimit = min(dailyLimit, maxDailyLimit) } }
    }
    @Published private(set) var dailyLimit = 400

    // MARK: State

    @Published private(set) var isUserPro: Bool
    @Published private(set) var limit: CompetitionLimit?
    @Published private(set) var isWorking = false
    @Published var errorMessage: String?

    /// Set once the competition exists, which turns the form into the invite page.
    @Published private(set) var created: Created?
    @Published private(set) var inviteLink = InviteLink.loading

    init(authenticationManager: IAuthenticationManager,
         competitionManager: ICompetitionManager,
         subscriptionManager: ISubscriptionManager,
         serverEnvironmentManager: IServerEnvironmentManager,
         now: Date = Date()) {
        self.authenticationManager = authenticationManager
        self.competitionManager = competitionManager
        self.subscriptionManager = subscriptionManager
        self.serverEnvironmentManager = serverEnvironmentManager
        isUserPro = subscriptionManager.isUserPro

        let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)) ?? now
        startDate = tomorrow
        endDate = calendar.date(byAdding: .day, value: 6, to: tomorrow) ?? tomorrow

        subscriptionManager.isUserProPublisher
            .receive(on: DispatchQueue.main)
            .assign(to: &$isUserPro)
        competitionManager.competitionOverviewsPublisher
            .combineLatest(subscriptionManager.isUserProPublisher)
            .receive(on: DispatchQueue.main)
            .map { CompetitionLimit(competitions: Array($0.values), isUserPro: $1) }
            .assign(to: &$limit)
    }

    // MARK: - Name

    /// A name that fits the length and what counts.
    var suggestedName: String {
        switch ruleKind {
        case .workouts: return String(localized: "Workout Wars", comment: "The suggested name of a new competition, which people can change")
        case .daily: return dailyMetric == .steps
            ? String(localized: "Step Streak", comment: "The suggested name of a new competition, which people can change")
            : String(localized: "Go the Distance", comment: "The suggested name of a new competition, which people can change")
        case .rings:
            switch dayCount {
            case ...4: return days.contains(where: calendar.isDateInWeekend)
                ? String(localized: "Quick Weekend", comment: "The suggested name of a new competition, which people can change")
                : String(localized: "Quick Sprint", comment: "The suggested name of a new competition, which people can change")
            case 5 ... 10: return String(localized: "Friends Challenge", comment: "The suggested name of a new competition, which people can change")
            case 11 ... 20: return String(localized: "Ring Rumble", comment: "The suggested name of a new competition, which people can change")
            default: return String(localized: "Monthly Showdown", comment: "The suggested name of a new competition, which people can change")
            }
        }
    }

    var name: String {
        let typed = typedName.trimmingCharacters(in: .whitespacesAndNewlines)
        // The server takes up to 255 characters
        return typed.isEmpty ? suggestedName : String(typed.prefix(255))
    }

    // MARK: - Dates

    var dayCount: Int { (calendar.dateComponents([.day], from: startDate, to: endDate).day ?? 0) + 1 }

    private var days: [Date] { (0 ..< dayCount).compactMap { calendar.date(byAdding: .day, value: $0, to: startDate) } }

    /// The length that's chosen, or nil when the user picked dates that make another one.
    var selectedLength: Int? { Self.lengths.contains(dayCount) ? dayCount : nil }

    func setLength(_ length: Int) {
        endDate = calendar.date(byAdding: .day, value: length - 1, to: startDate) ?? endDate
    }

    var startRange: PartialRangeFrom<Date> { calendar.startOfDay(for: Date())... }

    var endRange: ClosedRange<Date> {
        let first = calendar.date(byAdding: .day, value: 1, to: startDate) ?? startDate
        let last = calendar.date(byAdding: .day, value: Self.maxDaysAfterStart, to: startDate) ?? startDate
        return first ... last
    }

    /// Moves the whole competition, so it stays as long as it was.
    func setStart(_ date: Date) {
        let length = dayCount
        startDate = calendar.startOfDay(for: date)
        setLength(length)
    }

    func setEnd(_ date: Date) {
        endDate = min(max(calendar.startOfDay(for: date), endRange.lowerBound), endRange.upperBound)
    }

    // MARK: - Rules

    func toggle(_ ring: ScoringRing) {
        if includedRings.contains(ring) {
            // At least one has to count
            guard includedRings.count > 1 else { return }
            includedRings.remove(ring)
        } else {
            includedRings.insert(ring)
        }
        dailyLimit = min(dailyLimit, maxDailyLimit)
    }

    /// The server never gives more than 200 points for each ring that counts.
    var maxDailyLimit: Int { includedRings.count * 200 }

    var canLowerDailyLimit: Bool { dailyLimit > Self.minDailyLimit }
    var canRaiseDailyLimit: Bool { dailyLimit < maxDailyLimit }

    func changeDailyLimit(by steps: Int) {
        dailyLimit = min(max(dailyLimit + steps * Self.dailyLimitStep, Self.minDailyLimit), maxDailyLimit)
    }

    func toggle(workoutType: UInt) {
        if workoutTypes.contains(workoutType) {
            workoutTypes.remove(workoutType)
        } else {
            workoutTypes.insert(workoutType)
        }
    }

    var rules: ScoringRules {
        switch ruleKind {
        case .rings:
            let goals = RingMinGoals(calories: includedRings.contains(.calories) ? Int(moveFloor) : nil,
                                     exerciseTime: includedRings.contains(.exercise) ? Int(exerciseFloor) : nil,
                                     standTime: includedRings.contains(.stand) ? Int(standFloor) : nil)
            return .rings(includedRings: includedRings,
                          minGoals: hasGoalFloor ? goals : nil,
                          dailyCap: hasDailyLimit ? dailyLimit : nil)
        case .workouts: return .workouts(metric: workoutMetric, activityTypes: workoutTypes.isEmpty ? nil : workoutTypes.sorted())
        case .daily: return .daily(metric: dailyMetric)
        }
    }

    /// "1 point a percent, up to 600 a day"
    var ringsText: String {
        let limit = (rules.dailyLimit ?? includedRings.count * 200).formatted()
        return String(localized: "1 point a percent, up to \(limit) a day", comment: "How Activity rings are scored. The number is the most points for one day.")
    }

    /// Under "Extra rules"
    var extraRulesText: String {
        switch (hasGoalFloor, hasDailyLimit) {
        case (false, false): return String(localized: "Fair goals and a daily limit: off", comment: "Under 'Extra rules': neither of the two is used")
        case (true, false): return String(localized: "Goal floor", comment: "A rule: ring goals lower than this are scored as if they were this")
        case (false, true): return String(localized: "At most \(dailyLimit.formatted()) points a day")
        case (true, true): return String(localized: "Goal floor, and at most \(dailyLimit.formatted()) points a day")
        }
    }

    /// "Any", "Running" or "3 types"
    var workoutTypesText: String {
        switch workoutTypes.count {
        case 0: return String(localized: "Any", comment: "Any type of workout counts")
        case 1: return workoutTypes.first.flatMap(WorkoutActivityTypeCatalog.displayName) ?? ""
        default: return String(localized: "\(workoutTypes.count) types", comment: "Types of workout, always 2 or more")
        }
    }

    // MARK: - The button

    /// What this competition needs Pro for. Nil when it's free, or the user has Pro.
    var proFeature: ProFeature? {
        guard !isUserPro else { return nil }
        switch ruleKind {
        case .daily: return dailyMetric == .steps ? .steps : .distance
        case .workouts: return .workouts
        case .rings:
            if hasGoalFloor || hasDailyLimit { return .extraRules }
            return includedRings.count < ScoringRing.allCases.count ? .someRings : nil
        }
    }

    /// Under the button, when Pro is needed.
    var proNote: String? {
        guard limit == nil, let proFeature else { return nil }
        let price = subscriptionManager.proMonthlyPrice
        switch proFeature {
        case .steps: return String(localized: "Steps need Pro, \(price) a month. Rings are free.", comment: "A price")
        case .distance: return String(localized: "Distance needs Pro, \(price) a month. Rings are free.", comment: "A price")
        case .workouts: return String(localized: "Workouts need Pro, \(price) a month. Rings are free.", comment: "A price")
        case .someRings: return String(localized: "Choosing rings needs Pro, \(price) a month. All three are free.", comment: "A price")
        case .extraRules: return String(localized: "Extra rules need Pro, \(price) a month. Without them it's free.", comment: "A price")
        }
    }

    var mainAction: MainAction {
        if let limit { return limit.canUpgrade ? .goPro : .unavailable }
        return proFeature == nil ? .create : .startProAndCreate
    }

    func performMainAction() async {
        guard !isWorking else { return }
        isWorking = true
        errorMessage = nil
        defer { isWorking = false }

        switch mainAction {
        case .create: await create()
        case .startProAndCreate: if await buyPro() { await create() }
        case .goPro: _ = await buyPro()
        case .unavailable: break
        }
    }

    /// - Returns: true when the user now has Pro.
    private func buyPro() async -> Bool {
        do {
            try await subscriptionManager.purchaseProSubscription()
            return subscriptionManager.isUserPro
        } catch SubscriptionError.userCancelled {
            return false
        } catch SubscriptionError.purchasePending {
            errorMessage = String(localized: "Your purchase is waiting for approval. Pro starts as soon as it's approved.")
        } catch {
            Logger.traceError(message: "Pro purchase failed", error: error)
            errorMessage = String(localized: "The purchase didn't go through. Try again.")
        }
        return false
    }

    private func create() async {
        let new = Created(name: name, days: CompetitionDays(start: startDate, end: endDate), rules: rules)
        existingIds = Set(competitionManager.competitionOverviews.keys)
        do {
            try await competitionManager.createCompetition(startDate: startDate,
                                                           endDate: endDate,
                                                           competitionName: new.name,
                                                           scoringRules: new.rules)
        } catch {
            handleCreationError(error)
            return
        }
        // Even when the new list or the link can't be loaded, the competition is there
        created = new
        await loadInviteLink()
    }

    private func handleCreationError(_ error: Error) {
        switch (error as? ErrorWithDetails)?.errorDetails?.fwfErrorCode {
        case .tooManyActiveCompetitions:
            limit = CompetitionLimit(reachedBy: Array(competitionManager.competitionOverviews.values),
                                     isUserPro: subscriptionManager.isUserPro)
        case .proSubscriptionRequired:
            errorMessage = String(localized: "These rules need Pro. If you just subscribed, try again in a minute.")
        default:
            errorMessage = String(localized: "We couldn't create it. Check your connection and try again.", comment: "A competition")
        }
    }

    // MARK: - Invite

    /// The user, as they are in any of their competitions.
    var ownRacer: Racer? {
        competitionManager.competitionOverviews.values.lazy
            .compactMap { $0.standings(for: self.authenticationManager.loggedInUserId).you }
            .first
    }

    func loadInviteLink() async {
        guard created != nil else { return }
        inviteLink = .loading
        do {
            inviteLink = .ready(try await competitionManager.inviteUrl(for: findCreatedCompetition(),
                                                                       serverBaseUrl: serverEnvironmentManager.baseUrl))
        } catch {
            Logger.traceError(message: "Failed to get the invite link of a new competition", error: error)
            inviteLink = .failed
        }
    }

    /// The server doesn't say which competition it made, so this looks for the one that's new.
    private func findCreatedCompetition() async throws -> UUID {
        if let competitionId = created?.competitionId { return competitionId }
        await competitionManager.refreshCompetitionOverviews()
        let match = competitionManager.competitionOverviews.values.first {
            $0.isUserAdmin && $0.competitionName == created?.name && !existingIds.contains($0.competitionId)
        }
        guard let match else { throw HttpError.generic }
        created?.competitionId = match.competitionId
        return match.competitionId
    }
}
