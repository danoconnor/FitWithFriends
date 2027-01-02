//
//  CompetitionsPagerViewModel.swift
//  FitWithFriends Watch App
//
//  Created by Dan O'Connor on 4/14/26.
//

import Combine
import Foundation

/// Decides what the root Watch screen shows and exposes an ordered list of pages
/// for the pager. Pure presentation logic — no SwiftUI in here so it's unit-testable.
class CompetitionsPagerViewModel: ObservableObject {
    enum DisplayState: Equatable {
        case loading
        case signedOut
        case loadFailed
        case noCompetitions
        case competitions([CompetitionOverview])
    }

    @Published private(set) var displayState: DisplayState = .loading
    /// When the scores on screen were loaded, like "6:20 PM". Nil unless they can't be updated right now.
    @Published private(set) var staleScoresTime: String?

    private let authenticationManager: IAuthenticationManager
    private let competitionManager: ICompetitionManager
    private var cancellables = Set<AnyCancellable>()
    private var overviewsLoadState: OverviewsLoadState = .loading
    private var overviewsDate: Date?

    init(authenticationManager: IAuthenticationManager,
         competitionManager: ICompetitionManager) {
        self.authenticationManager = authenticationManager
        self.competitionManager = competitionManager

        authenticationManager.loginStatePublisher
            .receive(on: DispatchQueue.main)
            .sink { [weak self] state in
                self?.recomputeDisplayState(loginState: state)
            }
            .store(in: &cancellables)

        // overviewsLoadStatePublisher is @Published and replays its current value to late
        // subscribers, so overviewsLoadState is set correctly even if the first fetch completed
        // before this ViewModel was created.
        competitionManager.overviewsLoadStatePublisher
            .receive(on: DispatchQueue.main)
            .sink { [weak self] newValue in
                guard let self else { return }
                self.overviewsLoadState = newValue
                self.recomputeDisplayState(loginState: authenticationManager.loginState)
            }
            .store(in: &cancellables)

        competitionManager.overviewsDatePublisher
            .receive(on: DispatchQueue.main)
            .sink { [weak self] newValue in
                self?.overviewsDate = newValue
                self?.updateStaleScoresTime()
            }
            .store(in: &cancellables)
    }

    private func updateStaleScoresTime() {
        staleScoresTime = overviewsLoadState == .failed ? overviewsDate?.fwfTimeOrDay : nil
    }

    /// Exposed for tests and for triggering a recompute after external state changes.
    func recomputeDisplayState(loginState: LoginState) {
        updateStaleScoresTime()
        switch loginState {
        case .notLoggedIn:
            displayState = .signedOut
        case .inProgress:
            displayState = .loading
        case .needUserInfo:
            // On the Watch there is no first-launch flow. Treat this as signed-out.
            displayState = .signedOut
        case .loggedIn:
            if overviewsLoadState == .loading {
                displayState = .loading
                return
            }

            // Competitions we already have stay on screen, even if the latest refresh failed
            let sorted = Self.sortCompetitionsForDisplay(Array(competitionManager.competitionOverviews.values))
            if !sorted.isEmpty {
                displayState = .competitions(sorted)
            } else if overviewsLoadState == .failed {
                displayState = .loadFailed
            } else {
                displayState = .noCompetitions
            }
        }
    }

    /// Ordering rule: active competitions first (most-ending-soon), then upcoming
    /// (most-starting-soon), then recently ended. Reuses CompetitionOverview's
    /// Comparable so the Watch never disagrees with the phone on ordering.
    static func sortCompetitionsForDisplay(_ overviews: [CompetitionOverview]) -> [CompetitionOverview] {
        return overviews.sorted()
    }
}
