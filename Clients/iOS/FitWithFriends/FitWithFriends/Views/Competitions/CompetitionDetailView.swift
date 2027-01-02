//
//  CompetitionDetailView.swift
//  FitWithFriends
//
//  A competition's own page: before it starts, while it's going on, and how it ended.
//

import SwiftUI

struct CompetitionDetailView: View {
    private let objectGraph: IObjectGraph
    private let onOpenPerson: (Racer) -> Void
    /// Opens the new competition screen.
    private let onRematch: () -> Void
    /// The user left the competition, or somebody deleted it.
    private let onGone: () -> Void

    @StateObject private var viewModel: CompetitionDetailViewModel
    @State private var showsScoring = false
    @State private var showsRemoving = false
    @State private var confirmsLeaving = false
    @Environment(\.displayScale) private var displayScale
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    init(competitionId: UUID,
         objectGraph: IObjectGraph,
         onOpenPerson: @escaping (Racer) -> Void = { _ in },
         onRematch: @escaping () -> Void = {},
         onGone: @escaping () -> Void = {}) {
        self.objectGraph = objectGraph
        self.onOpenPerson = onOpenPerson
        self.onRematch = onRematch
        self.onGone = onGone
        _viewModel = StateObject(wrappedValue: CompetitionDetailViewModel(
            competitionId: competitionId,
            authenticationManager: objectGraph.authenticationManager,
            competitionManager: objectGraph.competitionManager,
            serverEnvironmentManager: objectGraph.serverEnvironmentManager))
    }

    var body: some View {
        Group {
            if let competition = viewModel.competition, let result = viewModel.result {
                FWFPage {
                    content(competition, result: result)
                } footer: {
                    footer(competition, result: result)
                }
                .refreshable { await objectGraph.competitionManager.refreshCompetitionOverviews() }
                .toolbar { toolbar(competition) }
                .alert(confirmationTitle(competition), isPresented: $confirmsLeaving) {
                    Button("Cancel", role: .cancel) {}
                    Button(competition.isUserAdmin ? "Delete" : "Leave", role: .destructive) {
                        Task { await viewModel.leaveOrDelete() }
                    }
                } message: {
                    Text(confirmationMessage(competition))
                }
                .sheet(isPresented: $showsScoring) {
                    ScoringRulesSheet(competition: competition,
                                      competitionManager: objectGraph.competitionManager,
                                      userId: viewModel.userId)
                }
                .sheet(isPresented: $showsRemoving) { RemovePeopleSheet(viewModel: viewModel) }
                .task(id: competition.bucket == .completed) {
                    if competition.bucket == .completed { await viewModel.loadOwnDays() }
                }
            } else {
                Color("Bg").ignoresSafeArea()
            }
        }
        .sheet(item: $viewModel.shareContent) { ShareSheet(activityItems: $0.items) }
        .alert("That didn't work", isPresented: Binding(get: { viewModel.errorMessage != nil },
                                                        set: { if !$0 { viewModel.errorMessage = nil } })) {
            Button("OK") {}
        } message: {
            Text(viewModel.errorMessage ?? "")
        }
        .onChange(of: viewModel.isGone) { _, isGone in
            if isGone { onGone() }
        }
    }

    // MARK: - Content

    /// On an iPad the card has room for bigger faces.
    private var isWide: Bool { horizontalSizeClass == .regular }

    @ViewBuilder
    private func content(_ competition: CompetitionOverview, result: CompetitionResult) -> some View {
        FWFPageTitle(title: .verbatim(competition.competitionName), subtitle: subtitle(competition))
            .accessibilityIdentifier("competitionDetailScreen")

        switch competition.bucket {
        case .upcoming:
            UpcomingRaceCard(competition: competition, userId: viewModel.userId, showsName: false, isWide: isWide)
                .accessibilityElement(children: .combine)
            standingsHeader("Who's in")
            whosIn(competition, standings: result.standings)
        case .active:
            HeroRaceCard(competition: competition, userId: viewModel.userId, showsName: false, footer: .bothNeighbors, isWide: isWide)
            standingsHeader("Standings")
            standings(result.standings, showsToday: true)
        case .completed:
            CompetitionResultCard(result: result, isWide: isWide)
            stats(result)
            standingsHeader(.verbatim(result.standingsTitle))
            standings(result.standings, showsToday: false)
        }
    }

    /// "Activity rings · 5 friends · ends Tue, Dec 22"
    private func subtitle(_ competition: CompetitionOverview) -> String {
        let lastDay = competition.days.lastDay
        let ending: String?
        switch competition.bucket {
        case .upcoming: ending = nil
        case .active:
            ending = Calendar.current.isDateInToday(lastDay)
                ? String(localized: "Ends today")
                : String(localized: "Ends \(lastDay.fwfWeekdayMonthDay)", comment: "A date: 'Ends Dec 22'")
        case .completed:
            ending = Calendar.current.isDateInYesterday(lastDay)
                ? String(localized: "Ended yesterday")
                : String(localized: "Ended \(lastDay.fwfWeekdayMonthDay)", comment: "A date: 'Ended Dec 20'")
        }
        return [competition.scoringRules.shortName, competition.whoIsInText.inMidSentence, ending?.inMidSentence]
            .compactMap { $0 }
            .joined(separator: " · ")
    }

    private func standingsHeader(_ title: LocalizedStringResource) -> some View {
        FWFSectionHeader(title) {
            FWFTextButton("How scoring works") { showsScoring = true }
                .accessibilityIdentifier("scoringRulesButton")
        }
    }

    private func standings(_ standings: Standings, showsToday: Bool) -> some View {
        StandingsList(standings: standings, showsToday: showsToday, onOpenPerson: onOpenPerson)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("competitionLeaderboard")
    }

    /// Nobody has a place before the start, so this is only who's taking part.
    private func whosIn(_ competition: CompetitionOverview, standings: Standings) -> some View {
        let people = standings.racers.filter(\.isYou) + standings.racers.filter { !$0.isYou }
        return FWFGroup(dividerInset: 70) {
            ForEach(people) { racer in
                FWFRow(racer.listName) {
                    FriendFace(racer, size: 36)
                } trailing: {
                    if racer.isYou, competition.isUserAdmin {
                        Text("Started it", comment: "Beside the person who started the competition")
                            .fwfFont(.detail)
                            .foregroundStyle(Color("InkSoft"))
                    }
                }
                .accessibilityElement(children: .combine)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("competitionLeaderboard")
    }

    @ViewBuilder
    private func stats(_ result: CompetitionResult) -> some View {
        // While results are still coming in, the numbers would change under them
        if result.isFinal, result.standings.you != nil, !viewModel.failedToLoadOwnDays {
            Group {
                if let texts = viewModel.resultTexts {
                    StatsRow(texts: texts)
                } else {
                    StatsRow.placeholder
                }
            }
            .fwfCard(padding: 18)
        }
    }

    // MARK: - Buttons

    @ViewBuilder
    private func footer(_ competition: CompetitionOverview, result: CompetitionResult) -> some View {
        switch competition.bucket {
        case .upcoming:
            if viewModel.canInvite {
                FWFButton("Invite more friends", icon: "square.and.arrow.up", action: share)
                    .accessibilityIdentifier("inviteFriendsButton")
            }
        case .active:
            EmptyView()
        case .completed:
            FWFAdaptiveStack(spacing: 10) {
                FWFButton(.verbatim(result.rematchTitle), action: onRematch)
                    .accessibilityIdentifier("competitionDetailRematchButton")
                FWFButton("Share", icon: "square.and.arrow.up", kind: .tinted, action: share)
                    .fixedSize(horizontal: !dynamicTypeSize.isAccessibilitySize, vertical: false)
                    .accessibilityIdentifier("competitionDetailShareButton")
            }
        }
    }

    @ToolbarContentBuilder
    private func toolbar(_ competition: CompetitionOverview) -> some ToolbarContent {
        ToolbarItemGroup(placement: .topBarTrailing) {
            if viewModel.canShare {
                Button(action: share) { Image(systemName: "square.and.arrow.up") }
                    .tint(Color("Ink"))
                    .accessibilityLabel(competition.bucket == .completed ? "Share results" : "Invite friends")
                    .accessibilityIdentifier("competitionDetailTopShareButton")
            }
            Menu {
                if viewModel.canInvite {
                    Button("Invite friends", systemImage: "square.and.arrow.up", action: share)
                }
                if !viewModel.removablePeople.isEmpty {
                    Button("Remove someone", systemImage: "person.badge.minus") { showsRemoving = true }
                }
                Divider()
                Button(competition.isUserAdmin ? "Delete competition" : "Leave competition",
                       systemImage: competition.isUserAdmin ? "trash" : "rectangle.portrait.and.arrow.right",
                       role: .destructive) { confirmsLeaving = true }
            } label: {
                Image(systemName: "ellipsis")
            }
            .tint(Color("Ink"))
            .disabled(viewModel.isLeaving)
            .accessibilityLabel("More")
            .accessibilityIdentifier("competitionDetailMenu")
        }
    }

    private func share() {
        Task { await viewModel.share(displayScale: displayScale) }
    }

    // MARK: - Leaving

    private func confirmationTitle(_ competition: CompetitionOverview) -> String {
        competition.isUserAdmin
            ? String(localized: "Delete \(competition.competitionName)?")
            : String(localized: "Leave \(competition.competitionName)?")
    }

    private func confirmationMessage(_ competition: CompetitionOverview) -> String {
        guard competition.isUserAdmin else {
            return competition.isPublic
                ? String(localized: "You drop out of the standings. You can join again while it's open.")
                : String(localized: "You drop out of the standings. The invite link still works if you change your mind.")
        }
        let count = competition.currentResults.count
        switch count {
        case ...1: return String(localized: "You can't undo this.")
        case 2: return String(localized: "It goes for both of you, scores included. You can't undo this.", comment: "Deleting a competition")
        default: return String(localized: "It goes for all \(count) of you, scores included. You can't undo this.", comment: "Deleting a competition. Always 3 or more people.")
        }
    }
}

// MARK: - How it ended

/// The blue card on a finished competition's page.
struct CompetitionResultCard: View {
    let result: CompetitionResult
    var isWide = false

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var lineStyle: RaceLineStyle { isWide ? .wideHero : .hero }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if result.isFinal {
                headline
                if result.standings.hasScores {
                    PodiumView(entries: result.podiumEntries, size: .regular)
                        .padding(.top, 18)
                }
            } else {
                Label("Results so far", systemImage: "clock")
                    .fwfFont(.detail)
                    .padding(.bottom, 8)
                headline
                if !dynamicTypeSize.isAccessibilitySize, result.standings.count > 1 {
                    RaceLineView(line: RaceLine(standings: result.standings), style: lineStyle).padding(.top, 14)
                }
                FWFDivider(color: .white.opacity(0.25)).padding(.vertical, 13)
                Text(CompetitionResult.notFinalNote)
                    .fwfFont(.detail)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 20)
        // The podium stands on the card's edge
        .padding(.bottom, result.isFinal && result.standings.hasScores ? 0 : 18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .fwfBlueCard(FWFPalette.resultGradient)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("competitionResultCard")
    }

    @ViewBuilder
    private var headline: some View {
        // A short headline has room for the numbers beside it
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .lastTextBaseline, spacing: 12) {
                title.fixedSize()
                Spacer(minLength: 0)
                VStack(alignment: .trailing, spacing: 2) {
                    if let placeText = result.placeText {
                        Text(placeText).fwfFont(.heading, weight: .semibold)
                    }
                    if let margin = result.margin() {
                        Text(margin).fwfFont(.detail)
                    }
                }
                .fixedSize()
            }
            VStack(alignment: .leading, spacing: 4) {
                title.minimumScaleFactor(0.7)
                Text(result.standings.hasScores ? [result.placeText, result.margin()].compactMap { $0 }.joined(separator: " · ") : result.subline)
                    .fwfFont(.detail, weight: .semibold)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    private var title: some View {
        Text(result.headline).fwfFont(.display)
    }
}
