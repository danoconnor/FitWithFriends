//
//  PublicCompetitionDetailView.swift
//  FitWithFriends
//
//  A public competition the user hasn't joined: who's in front, how it's scored, and how to join.
//  People's days stay private until the user is in it too, so nobody here can be tapped.
//

import SwiftUI

@MainActor
final class PublicCompetitionViewModel: ObservableObject {
    @Published private(set) var overview: CompetitionOverview?
    @Published private(set) var loadFailed = false
    @Published private(set) var isJoining = false
    @Published private(set) var isUserPro: Bool
    @Published var joinFailed = false
    /// The row from the home screen, for the name while the rest loads.
    let competition: PublicCompetition?

    private let competitionId: UUID
    private let competitionManager: ICompetitionManager

    init(competitionId: UUID, competitionManager: ICompetitionManager, subscriptionManager: ISubscriptionManager) {
        self.competitionId = competitionId
        self.competitionManager = competitionManager
        competition = competitionManager.publicCompetitions.first { $0.competitionId == competitionId }
        isUserPro = subscriptionManager.isUserPro
        subscriptionManager.isUserProPublisher.receive(on: DispatchQueue.main).assign(to: &$isUserPro)
    }

    var name: String { overview?.competitionName ?? competition?.displayName ?? "" }

    func load() async {
        loadFailed = false
        do {
            overview = try await competitionManager.getPublicCompetitionOverview(competitionId: competitionId)
        } catch is CancellationError {
            return
        } catch {
            Logger.traceError(message: "Failed to load public competition \(competitionId)", error: error)
            loadFailed = overview == nil
        }
    }

    /// - Returns: whether the user is in the competition now.
    func join() async -> Bool {
        isJoining = true
        defer { isJoining = false }
        do {
            try await competitionManager.joinPublicCompetition(competitionId: competitionId)
            return true
        } catch {
            Logger.traceError(message: "Failed to join public competition \(competitionId)", error: error)
            joinFailed = true
            return false
        }
    }
}

struct PublicCompetitionDetailView: View {
    private let objectGraph: IObjectGraph
    private let onSeeAll: () -> Void
    private let onUpgrade: () -> Void
    private let onJoined: () -> Void

    @StateObject private var viewModel: PublicCompetitionViewModel
    @State private var showsScoring = false

    private static let peopleShown = 5

    init(competitionId: UUID,
         objectGraph: IObjectGraph,
         onSeeAll: @escaping () -> Void = {},
         onUpgrade: @escaping () -> Void = {},
         onJoined: @escaping () -> Void = {}) {
        self.objectGraph = objectGraph
        self.onSeeAll = onSeeAll
        self.onUpgrade = onUpgrade
        self.onJoined = onJoined
        _viewModel = StateObject(wrappedValue: PublicCompetitionViewModel(competitionId: competitionId,
                                                                          competitionManager: objectGraph.competitionManager,
                                                                          subscriptionManager: objectGraph.subscriptionManager))
    }

    var body: some View {
        FWFPage {
            FWFPageTitle(title: .verbatim(viewModel.name), subtitle: subtitle)
                .accessibilityIdentifier("publicCompetitionDetailScreen")

            if let overview = viewModel.overview {
                content(overview, standings: overview.standings(for: nil))
            } else if viewModel.loadFailed {
                failedCard
            } else {
                ProgressView()
                    .frame(maxWidth: .infinity)
                    .padding(.top, 80)
                    .accessibilityLabel("Loading")
            }
        } footer: {
            joinButtons
        }
        .task { await viewModel.load() }
        .sheet(isPresented: $showsScoring) {
            if let overview = viewModel.overview {
                ScoringRulesSheet(competition: overview, competitionManager: objectGraph.competitionManager, userId: nil)
            }
        }
        .alert("You're not in yet", isPresented: $viewModel.joinFailed) {
            Button("OK") {}
        } message: {
            Text("Something went wrong while joining. Check your connection and try again.")
        }
    }

    private var days: CompetitionDays? { viewModel.overview?.days ?? viewModel.competition?.days }

    private var subtitle: String {
        let openText = String(localized: "Open to anyone")
        guard let days else { return openText }
        let dateText = Date() >= days.firstDay
            ? String(localized: "Ends \(days.lastDay.fwfWeekdayMonthDay)", comment: "A date: 'Ends Dec 22'")
            : String(localized: "Starts \(days.firstDay.fwfWeekdayMonthDay)", comment: "A weekday or a date: 'Starts Friday', 'Starts Jan 18'")
        return "\(openText) · \(dateText.inMidSentence)"
    }

    @ViewBuilder
    private func content(_ overview: CompetitionOverview, standings: Standings) -> some View {
        Button { showsScoring = true } label: {
            PublicRaceCard(competition: overview, standings: standings)
        }
        .buttonStyle(FWFPressableStyle())
        .accessibilityHint("Shows how scoring works")
        .accessibilityIdentifier("scoringRulesButton")

        if standings.count > 0 {
            FWFSectionHeader(standings.hasScores ? "Standings, in \(ScoringValueFormatter.longUnitName(overview.scoringUnit))" : "Who's in") {
                if standings.count > Self.peopleShown {
                    FWFTextButton("See all \(standings.count)", action: onSeeAll)
                        .accessibilityIdentifier("seeAllStandingsButton")
                }
            }
            StandingsList(standings: standings, limit: Self.peopleShown)
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("publicCompetitionLeaderboard")
        }
    }

    private var failedCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Can't load this competition")
                .fwfFont(.name)
                .foregroundStyle(Color("Ink"))
            Text("Check your connection and try again.")
                .fwfFont(.detail)
                .foregroundStyle(Color("InkSoft"))
            FWFButton("Try again", kind: .tinted) { Task { await viewModel.load() } }
        }
        .fwfCard()
    }

    @ViewBuilder
    private var joinButtons: some View {
        if viewModel.isUserPro {
            FWFButton("Join \(viewModel.name)", isBusy: viewModel.isJoining) {
                Task {
                    if await viewModel.join() { onJoined() }
                }
            }
            .accessibilityIdentifier("publicCompetitionJoinButton")
            footnote("Everyone in the app can see your \(ScoringValueFormatter.longUnitName(viewModel.overview?.scoringUnit ?? .points)) here.")
        } else {
            FWFButton("Join with Pro", action: onUpgrade)
                .accessibilityIdentifier("publicCompetitionUpgradeButton")
            footnote("Pro is \(objectGraph.subscriptionManager.proMonthlyPrice) a month. Cancel any time.")
        }
    }

    private func footnote(_ text: LocalizedStringResource) -> some View {
        Text(text)
            .fwfFont(.caption)
            .foregroundStyle(Color("InkSoft"))
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// The blue card of a public competition: everyone as a dot, faces for the three in front.
private struct PublicRaceCard: View {
    let competition: CompetitionOverview
    let standings: Standings

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var peopleText: String {
        competition.hasCompetitionStarted
            ? String(localized: "\(standings.count) people racing", comment: "In a public competition that's going on")
            : String(localized: "\(standings.count) people in", comment: "In a public competition that hasn't started")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            FWFAdaptiveStack(verticalAlignment: .firstTextBaseline) {
                Text(peopleText).fwfFont(.heading)
                Spacer(minLength: 0)
                Text(competition.hasCompetitionStarted ? competition.days.leftText() : competition.days.startText())
                    .fwfFont(.detail, weight: .semibold)
            }
            if standings.hasScores, standings.count > 1, !dynamicTypeSize.isAccessibilitySize {
                RaceLineView(line: RaceLine(standings: standings, detail: .leaders(3))).padding(.top, 20)
            }
            FWFDivider(color: .white.opacity(0.25)).padding(.vertical, 13)
            HStack {
                Text(competition.scoringRules.scoredByText)
                    .fwfFont(.detail, weight: .semibold)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 8)
                FWFChevron(color: .white)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .fwfBlueCard()
    }
}

/// Everyone in a public competition.
struct PublicStandingsView: View {
    @StateObject private var viewModel: PublicCompetitionViewModel

    init(competitionId: UUID, objectGraph: IObjectGraph) {
        _viewModel = StateObject(wrappedValue: PublicCompetitionViewModel(competitionId: competitionId,
                                                                          competitionManager: objectGraph.competitionManager,
                                                                          subscriptionManager: objectGraph.subscriptionManager))
    }

    var body: some View {
        FWFPage {
            FWFPageTitle(title: "Standings", subtitle: viewModel.name)
            if let standings = viewModel.overview?.standings(for: nil) {
                StandingsList(standings: standings)
            } else if viewModel.loadFailed {
                FWFNotice(title: "Can't load the standings", message: "Check your connection, then pull down to try again.")
            } else {
                ProgressView().frame(maxWidth: .infinity).padding(.top, 80).accessibilityLabel("Loading")
            }
        }
        .refreshable { await viewModel.load() }
        .task { await viewModel.load() }
    }
}
