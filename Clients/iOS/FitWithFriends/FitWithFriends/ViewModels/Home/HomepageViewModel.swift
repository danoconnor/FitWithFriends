//
//  HomepageViewModel.swift
//  FitWithFriends
//
//  Created by Dan O'Connor on 1/23/22.
//

import Combine
import Foundation
import HealthKit
import SwiftUI

@MainActor
public class HomepageViewModel: ObservableObject {
    private let authenticationManager: IAuthenticationManager
    private let competitionManager: ICompetitionManager
    private let healthKitManager: IHealthKitManager
    private let subscriptionManager: ISubscriptionManager
    private let userService: IUserService

    @Published var loadedActivitySummary: Bool
    @Published var todayActivitySummary: ActivitySummary?

    @Published private var overviewsLoadState: OverviewsLoadState = .loading
    @Published var currentCompetitions: [CompetitionOverview]?
    @Published var publicCompetitions: [PublicCompetition]?
    @Published var isUserPro: Bool = false

    /// When the scores on screen were loaded. Shown when they can't be updated.
    @Published private var overviewsDate: Date?
    /// The user's own name from the server, for when they aren't in a competition yet.
    @Published private var profile: User?

    private var competitionLoadListener: AnyCancellable?
    private var loadingStateListener: AnyCancellable?
    private var publicCompetitionLoadListener: AnyCancellable?
    private var proStatusListener: AnyCancellable?
    private var overviewsDateListener: AnyCancellable?

    init(authenticationManager: IAuthenticationManager,
         competitionManager: ICompetitionManager,
         healthKitManager: IHealthKitManager,
         subscriptionManager: ISubscriptionManager,
         userService: IUserService) {
        self.authenticationManager = authenticationManager
        self.competitionManager = competitionManager
        self.healthKitManager = healthKitManager
        self.subscriptionManager = subscriptionManager
        self.userService = userService

        loadedActivitySummary = false

        // Fire and forget the activity summary refresh
        Task.detached { await self.refreshTodayActivitySummary() }

        // Need to hold a reference to this, otherwise the sink callback will never be invoked
        competitionLoadListener = competitionManager.competitionOverviewsPublisher
            .receive(on: DispatchQueue.main)
            .sink { [weak self] newValue in
                self?.currentCompetitions = newValue.map { $0.value }
                    .sorted { $0 < $1 }
            }

        // overviewsLoadStatePublisher is @Published so it replays the current value to late
        // subscribers. If the fetch already completed before this ViewModel was created, the
        // subscriber still gets the result on the next main-queue tick — no stuck spinner.
        loadingStateListener = competitionManager.overviewsLoadStatePublisher
            .receive(on: DispatchQueue.main)
            .sink { [weak self] newValue in
                self?.overviewsLoadState = newValue
            }

        publicCompetitionLoadListener = competitionManager.publicCompetitionsPublisher
            .receive(on: DispatchQueue.main)
            .sink { [weak self] newValue in
                self?.publicCompetitions = newValue
                    .filter { !$0.isUserMember && !$0.hasEnded } // If the user is a member, it will be listed in currentCompetitions
            }

        overviewsDateListener = competitionManager.overviewsDatePublisher
            .receive(on: DispatchQueue.main)
            .sink { [weak self] newValue in
                self?.overviewsDate = newValue
            }

        proStatusListener = subscriptionManager.isUserProPublisher
            .receive(on: DispatchQueue.main)
            .sink { [weak self] newValue in
                self?.isUserPro = newValue
            }

        Task { await self.loadProfile() }

        // Check subscription status on init
        Task.detached { await subscriptionManager.checkSubscriptionStatus() }
    }

    func refreshData() async {
        let activitySummaryTask = Task { await self.refreshTodayActivitySummary() }
        let competitionTask = Task { await self.competitionManager.refreshCompetitionOverviews() }

        // Report the device timezone on every foreground so notifications track the
        // user's current location. Fire-and-forget — failure just falls back to the
        // competition timezone server-side.
        Task.detached { [userService] in
            do {
                try await userService.reportTimezone(TimeZone.current.identifier)
            } catch {
                Logger.traceWarning(message: "Failed to report timezone: \(error)")
            }
        }

        await activitySummaryTask.value
        await competitionTask.value
    }

    /// What the competitions section of the home screen shows.
    enum CompetitionsSection: Equatable {
        case loading
        case competitions([CompetitionOverview])
        case loadFailed
        case noCompetitions
    }

    var competitionsSection: CompetitionsSection {
        // Competitions we already have stay on screen, even if the latest refresh failed
        if let currentCompetitions, !currentCompetitions.isEmpty {
            return .competitions(currentCompetitions)
        }

        switch overviewsLoadState {
        case .loading:
            return .loading
        case .failed:
            return .loadFailed
        case .loaded:
            return .noCompetitions
        }
    }

    /// Competitions by where they go on the home screen, in the order they're shown.
    struct Sections {
        /// The blue cards: every active competition, with the one that ends soonest on top. When
        /// nothing is active, the next one to start.
        var cards: [CompetitionOverview]
        var upcoming: [CompetitionOverview]
        var finished: [CompetitionOverview]

        init(competitions: [CompetitionOverview]) {
            let sorted = competitions.sorted()
            cards = sorted.filter { $0.bucket == .active }
            upcoming = sorted.filter { $0.bucket == .upcoming }
            finished = sorted.filter { $0.bucket == .completed }

            if cards.isEmpty, !upcoming.isEmpty {
                cards = [upcoming.removeFirst()]
            }
        }
    }

    /// "6:20", or "Dec 14, 6:20 PM" for another day. Nil unless the last load failed and older
    /// scores are on screen.
    var staleScoresTime: String? {
        guard overviewsLoadState == .failed, let currentCompetitions, !currentCompetitions.isEmpty,
              let overviewsDate else { return nil }
        return overviewsDate.fwfTimeOrDay
    }

    private func loadProfile() async {
        do {
            profile = try await userService.getCurrentUser()
        } catch {
            // The name also comes with the standings of any competition they're in
            Logger.traceWarning(message: "Could not load the user's profile: \(error)")
        }
    }

    /// Loads the competitions again after a failure.
    func retryLoadingCompetitions() async {
        await competitionManager.refreshCompetitionOverviews()
    }

    func logout() {
        authenticationManager.logout()
    }

    /// Deleting an account also deletes the competitions that person started.
    var accountDeletionWarning: String {
        let ownCompetitions = (currentCompetitions ?? []).filter(\.isUserAdmin).count
        switch ownCompetitions {
        case 0: return String(localized: "This deletes your account and your scores. You can't undo it.")
        case 1: return String(localized: "This deletes your account, your scores and the competition you created, for everyone in it. You can't undo it.")
        default: return String(localized: "This deletes your account, your scores and the \(ownCompetitions) competitions you created, for everyone in them. You can't undo it.", comment: "Always 2 or more")
        }
    }

    func deleteAccount() async -> Bool {
        do {
            try await userService.deleteAccount()
            authenticationManager.logout()
            return true
        } catch {
            Logger.traceError(message: "Failed to delete account", error: error)
            return false
        }
    }

    private func refreshTodayActivitySummary() async {
        let summary: ActivitySummary? = await withCheckedContinuation { continuation in
            healthKitManager.getCurrentActivitySummary { summary in
                continuation.resume(returning: summary)
            }
        }
        todayActivitySummary = summary
        loadedActivitySummary = true
    }

    // MARK: - Home redesign helpers

    /// The user's own row in any competition they're in, which has their name.
    private var ownRow: UserCompetitionPoints? {
        guard let userId = authenticationManager.loggedInUserId else { return nil }
        return currentCompetitions?.lazy
            .compactMap { $0.currentResults.first { $0.userId == userId } }
            .first
    }

    var firstName: String? { ownRow?.firstName ?? profile?.firstName }

    private var lastName: String? { ownRow?.lastName ?? profile?.lastName }

    /// First and last name, or nil when it isn't known yet.
    var displayName: String? {
        let name = [firstName, lastName].compactMap { $0 }.joined(separator: " ").trimmingCharacters(in: .whitespaces)
        return name.isEmpty ? nil : name
    }

    /// Nil when the name isn't known yet.
    var initials: String? {
        displayName == nil ? nil : Racer.initials(firstName: firstName ?? "", lastName: lastName ?? "")
    }

    var userId: String { authenticationManager.loggedInUserId ?? "" }

    /// e.g. "Good morning, Jordan" — falls back to "Good morning" when the name
    /// isn't known yet (first launch, no competitions joined).
    var greetingTitle: String {
        if let firstName, !firstName.isEmpty {
            return String(localized: "\(salutation), \(firstName)", comment: "A greeting and a first name: 'Good morning, Jordan'")
        }
        return salutation
    }

    /// The greeting without the name, e.g. "Good morning".
    var salutation: String { Self.salutation(for: Date()) }

    /// e.g. "Wednesday, Apr 15"
    var greetingSubtitle: String {
        Date().formatted(.dateTime.weekday(.wide).month(.abbreviated).day()).startingWithCapital
    }

    /// Sentence headline for the rings card, in two lines.
    struct TodayRingsHeadline {
        let prefix: String
        let accent: String
        let isCelebration: Bool   // true when ≥ 2 rings closed today
    }

    var todayRingsHeadline: TodayRingsHeadline {
        guard let summary = todayActivitySummary else {
            return TodayRingsHeadline(prefix: String(localized: "Let's start moving", comment: "Above today's Activity rings"), accent: "", isCelebration: false)
        }

        let closed = Self.ringsClosed(summary)
        switch closed {
        case 3:
            return TodayRingsHeadline(prefix: String(localized: "All three rings closed.", comment: "First line of a headline"),
                                      accent: String(localized: "Nice.", comment: "Second line, after 'All three rings closed.'"), isCelebration: true)
        case 2:
            return TodayRingsHeadline(prefix: String(localized: "2 rings closed,", comment: "First line of a headline"),
                                      accent: String(localized: "one to go.", comment: "Second line, after '2 rings closed,'"), isCelebration: true)
        case 1:
            return TodayRingsHeadline(prefix: String(localized: "1 ring closed,", comment: "First line of a headline"),
                                      accent: String(localized: "keep pushing.", comment: "Second line, after '1 ring closed,'"), isCelebration: false)
        default:
            return TodayRingsHeadline(prefix: String(localized: "No rings closed yet.", comment: "First line of a headline"),
                                      accent: String(localized: "Today's still young.", comment: "Second line, after 'No rings closed yet.'"), isCelebration: false)
        }
    }

    /// The numbers under the rings. They're the same whatever a competition counts.
    struct ActivityStripItem: Identifiable {
        let id: String                  // stable key for ForEach
        let label: String
        let value: String
        let goalDescription: String?    // "of 500 cal", "of 30 min", etc.
        let color: Color
    }

    var todayActivityStrip: [ActivityStripItem] {
        guard let summary = todayActivitySummary else { return [] }

        var items: [ActivityStripItem] = [
            ActivityStripItem(
                id: "move",
                label: ScoringRing.calories.displayName,
                value: summary.activeCaloriesBurned.formatted(),
                goalDescription: Self.goalText(.calories, summary.activeCaloriesGoal),
                color: FWFPalette.moveRing
            ),
            ActivityStripItem(
                id: "exercise",
                label: ScoringRing.exercise.displayName,
                value: summary.exerciseTime.formatted(),
                goalDescription: Self.goalText(.exercise, summary.exerciseTimeGoal),
                color: FWFPalette.exerciseRing
            ),
            ActivityStripItem(
                id: "stand",
                label: ScoringRing.stand.displayName,
                value: summary.standTime.formatted(),
                goalDescription: Self.goalText(.stand, summary.standTimeGoal),
                color: FWFPalette.standRing
            ),
        ]

        if let steps = summary.stepCount, steps > 0 {
            items.append(ActivityStripItem(
                id: "steps",
                label: String(localized: "Steps"),
                value: steps.formatted(),
                goalDescription: String(localized: "today", comment: "Under today's number of steps"),
                color: Color("InkMute")
            ))
        }

        return items
    }

    private static func goalText(_ ring: ScoringRing, _ goal: some BinaryInteger) -> String {
        String(localized: "of \(ring.text(for: goal))", comment: "A goal, under an amount: 'of 500 cal'")
    }

    /// The rings in words, for VoiceOver: "Move 420 of 500 cal, Exercise 35 of 30 min, Stand 9 of 12 hr"
    var todayRingsProgress: String {
        todayActivityStrip.filter { $0.id != "steps" }
            .map { [$0.label, $0.value, $0.goalDescription].compactMap { $0 }.joined(separator: " ") }
            .joined(separator: ", ")
    }

    // MARK: - Helpers

    private static func salutation(for date: Date) -> String {
        let hour = Calendar.current.component(.hour, from: date)
        switch hour {
        case 0..<5: return String(localized: "Still up", comment: "A greeting after midnight: 'Still up, Jordan'")
        case 5..<12: return String(localized: "Good morning")
        case 12..<17: return String(localized: "Good afternoon")
        case 17..<22: return String(localized: "Good evening")
        default: return String(localized: "Good evening")
        }
    }

    private static func ringsClosed(_ summary: ActivitySummary) -> Int {
        var count = 0
        if summary.activeCaloriesGoal > 0, summary.activeCaloriesBurned >= summary.activeCaloriesGoal { count += 1 }
        if summary.exerciseTimeGoal > 0, summary.exerciseTime >= summary.exerciseTimeGoal { count += 1 }
        if summary.standTimeGoal > 0, summary.standTime >= summary.standTimeGoal { count += 1 }
        return count
    }
}
