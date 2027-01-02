//
//  HomeView.swift
//  FitWithFriends
//
//  What's on the home screen: the races that are going on, today's rings, and what is coming up,
//  finished or open to anyone.
//

import SwiftUI

struct HomeView: View {
    enum Arrangement {
        /// Everything in one column.
        case single
        /// An upright iPad: the races across the top, two columns under them.
        case columns
        /// A wide iPad: a list beside the open competition.
        case sidebar(selection: UUID?)
    }

    @ObservedObject var viewModel: HomepageViewModel
    @ObservedObject var navigation: HomepageSheetViewModel
    @ObservedObject var versionViewModel: AppVersionViewModel
    let arrangement: Arrangement
    /// Connects a card to its page, so the page grows out of the card.
    let zoomNamespace: Namespace.ID
    let onOpenCompetition: (UUID) -> Void
    let onJoinPublic: (PublicCompetition) -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// More finished competitions than this are behind "See all".
    private static let finishedLimit = 2
    private static let ringsCardId = "todayRings"

    private var userId: String { viewModel.userId }

    var body: some View {
        ScrollViewReader { scroller in
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    header(scroller)
                    notices

                    switch viewModel.competitionsSection {
                    case .loading:
                        LoadingRaceCard()
                        ringsCard
                        FWFSectionHeader("Your other competitions")
                        LoadingRows()
                    case .loadFailed:
                        LoadFailedCard { Task { await viewModel.retryLoadingCompetitions() } }
                        ringsCard
                    case .noCompetitions:
                        content(HomepageViewModel.Sections(competitions: []))
                    case let .competitions(competitions):
                        content(HomepageViewModel.Sections(competitions: competitions))
                    }
                }
                .padding(.horizontal, FWFMetrics.pageMargin)
                .padding(.bottom, 32)
                .frame(maxWidth: arrangement.maxWidth)
                .frame(maxWidth: .infinity)
            }
        }
        .background(Color("Bg").ignoresSafeArea())
        // Keeps the clock readable when the page scrolls under it, since this page has no bar
        .overlay(alignment: .top) { Color("Bg").ignoresSafeArea(edges: .top).frame(height: 0) }
        .refreshable { await viewModel.refreshData() }
        .toolbar(.hidden, for: .navigationBar)
    }

    // MARK: - Header

    private func header(_ scroller: ScrollViewProxy) -> some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                if dynamicTypeSize.isAccessibilitySize {
                    Text(Date().fwfMonthDay).fwfFont(.body, weight: .semibold)
                } else {
                    Text(viewModel.greetingSubtitle)
                        .fwfFont(.detail)
                        .foregroundStyle(Color("InkSoft"))
                    greeting
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .foregroundStyle(Color("Ink"))
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("homeScreen")

            Button {
                navigation.updateState(sheet: .createCompetition, state: true)
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(Color("BrandFill")))
            }
            .buttonStyle(FWFPressableStyle())
            .accessibilityLabel("New competition")
            .accessibilityIdentifier("createCompetitionButton")

            ringsButton(scroller)

            Button {
                navigation.open(.settings)
            } label: {
                ownFace.modifier(HeaderCircle())
            }
            .buttonStyle(FWFPressableStyle())
            .accessibilityLabel("Settings")
            .accessibilityIdentifier("SettingsMenuButton")
        }
        .padding(.top, 10)
    }

    /// The name goes when there's no room for it, such as a long one beside the buttons on a small phone.
    private var greeting: some View {
        ViewThatFits(in: .horizontal) {
            Text(viewModel.greetingTitle).fwfFont(.heading)
            Text(viewModel.greetingTitle).fwfScaledFont(size: 16, weight: .bold, design: .rounded, relativeTo: .title3)
            Text(viewModel.salutation).fwfFont(.heading)
        }
        .accessibilityLabel(viewModel.greetingTitle)
    }

    /// Today's rings at a glance. Goes to their card, which can be a few competitions further down.
    @ViewBuilder
    private func ringsButton(_ scroller: ScrollViewProxy) -> some View {
        if let activitySummary = viewModel.todayActivitySummary {
            Button {
                withAnimation(reduceMotion ? nil : .smooth) {
                    // Just under the top, so the card doesn't touch the clock
                    scroller.scrollTo(Self.ringsCardId, anchor: UnitPoint(x: 0.5, y: 0.02))
                }
            } label: {
                ActivityRingView(activitySummary: activitySummary.hkActivitySummary)
                    .frame(width: 36, height: 36)
                    .allowsHitTesting(false)
                    .modifier(HeaderCircle())
            }
            .buttonStyle(FWFPressableStyle())
            .accessibilityLabel("Today's rings")
            .accessibilityValue(viewModel.todayRingsProgress)
            .accessibilityIdentifier("todayRingsButton")
        } else if !viewModel.loadedActivitySummary {
            // Keeps the other buttons where they are when the rings come in
            Color.clear.modifier(HeaderCircle()).accessibilityHidden(true)
        }
    }

    @ViewBuilder
    private var ownFace: some View {
        if let initials = viewModel.initials {
            FriendFace(userId: userId, initials: initials, isYou: true, size: 36)
        } else {
            Image(systemName: "person.fill")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 36, height: 36)
                .background(Circle().fill(FWFPalette.you))
        }
    }

    // MARK: - Notices

    @ViewBuilder
    private var notices: some View {
        if versionViewModel.alertState == .recommendedUpdate {
            UpdateBanner { versionViewModel.dismissRecommendedAlert() }
        }
        if let time = viewModel.staleScoresTime {
            StaleScoresBanner(time: time) { await viewModel.retryLoadingCompetitions() }
        }
    }

    // MARK: - Competitions

    @ViewBuilder
    private func content(_ sections: HomepageViewModel.Sections) -> some View {
        switch arrangement {
        case .single:
            raceCards(sections)
            ringsCard
            // With one race on screen, everything else fits in one list
            if sections.cards.count < 2, !sections.upcoming.isEmpty, !sections.finished.isEmpty {
                FWFSectionHeader("Your other competitions") { seeAllButton(sections) }
                FWFGroup {
                    upcomingRows(sections)
                    finishedRows(sections)
                }
            } else {
                upcomingSection(sections)
                finishedSection(sections)
            }
            publicSection
        case .columns:
            raceCards(sections, isWide: true)
            HStack(alignment: .top, spacing: 16) {
                VStack(alignment: .leading, spacing: 14) {
                    ringsCard
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity)
                VStack(alignment: .leading, spacing: 14) {
                    upcomingSection(sections)
                    finishedSection(sections)
                    publicSection
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity)
            }
        case let .sidebar(selection):
            let active = sections.cards.filter { $0.bucket == .active }
            let upcoming = sections.cards.filter { $0.bucket == .upcoming } + sections.upcoming
            if sections.cards.isEmpty { startCard }
            ForEach(active) { competition in
                Button { onOpenCompetition(competition.competitionId) } label: {
                    SidebarRaceRow(competition: competition, userId: userId, isSelected: competition.competitionId == selection)
                }
                .buttonStyle(FWFPressableStyle())
            }
            ringsCard
            if !upcoming.isEmpty {
                FWFSectionHeader("Coming up")
                FWFGroup { rows(upcoming: upcoming) }
            }
            finishedSection(sections)
            publicSection
        }
    }

    @ViewBuilder
    private func raceCards(_ sections: HomepageViewModel.Sections, isWide: Bool = false) -> some View {
        if sections.cards.isEmpty { startCard }
        ForEach(sections.cards) { competition in
            Button { onOpenCompetition(competition.competitionId) } label: {
                if competition.bucket == .active {
                    HeroRaceCard(competition: competition,
                                 userId: userId,
                                 footer: isWide ? .bothNeighbors : .nextPerson,
                                 isWide: isWide)
                } else {
                    UpcomingRaceCard(competition: competition, userId: userId, isWide: isWide)
                }
            }
            .buttonStyle(FWFPressableStyle())
            .matchedTransitionSource(id: competition.competitionId, in: zoomNamespace) { source in
                source.clipShape(.rect(cornerRadius: 24, style: .continuous))
            }
            .accessibilityIdentifier("heroCompetitionCard")
        }
    }

    @ViewBuilder
    private func upcomingSection(_ sections: HomepageViewModel.Sections) -> some View {
        if !sections.upcoming.isEmpty {
            FWFSectionHeader("Coming up")
            FWFGroup { upcomingRows(sections) }
        }
    }

    @ViewBuilder
    private func finishedSection(_ sections: HomepageViewModel.Sections) -> some View {
        if !sections.finished.isEmpty {
            FWFSectionHeader("Finished") { seeAllButton(sections) }
            FWFGroup { finishedRows(sections) }
        }
    }

    @ViewBuilder
    private func seeAllButton(_ sections: HomepageViewModel.Sections) -> some View {
        if sections.finished.count > Self.finishedLimit {
            FWFTextButton(sections.cards.count < 2 && !sections.upcoming.isEmpty
                          ? "All \(sections.finished.count) finished"
                          : "See all \(sections.finished.count)") { navigation.open(.finished) }
                .accessibilityIdentifier("seeAllFinishedButton")
        }
    }

    private func upcomingRows(_ sections: HomepageViewModel.Sections) -> some View {
        rows(upcoming: sections.upcoming)
    }

    private func rows(upcoming: [CompetitionOverview]) -> some View {
        ForEach(upcoming) { competition in
            Button { onOpenCompetition(competition.competitionId) } label: {
                FWFRow(competition.competitionName, subtitle: Self.upcomingDetail(competition), isName: true, showsChevron: true) {
                    FWFIconTile(icon: "calendar", isCircle: true)
                }
            }
            .buttonStyle(FWFPressableStyle())
            .accessibilityIdentifier("upcomingCompetitionRow")
        }
    }

    private func finishedRows(_ sections: HomepageViewModel.Sections) -> some View {
        ForEach(sections.finished.prefix(Self.finishedLimit)) { competition in
            Button { onOpenCompetition(competition.competitionId) } label: {
                FinishedCompetitionRow(competition: competition, userId: userId)
            }
            .buttonStyle(FWFPressableStyle())
            .accessibilityIdentifier("finishedCompetitionRow")
        }
    }

    /// "Starts Fri, Dec 18 · 4 friends"
    static func upcomingDetail(_ competition: CompetitionOverview) -> String {
        let start = String(localized: "Starts \(competition.days.firstDay.fwfWeekdayMonthDay)", comment: "A weekday or a date: 'Starts Friday', 'Starts Jan 18'")
        return "\(start) · \(competition.whoIsInText.inMidSentence)"
    }

    @ViewBuilder
    private var publicSection: some View {
        if let publicCompetitions = viewModel.publicCompetitions, !publicCompetitions.isEmpty {
            FWFSectionHeader("Open to anyone")
            FWFGroup {
                ForEach(publicCompetitions) { competition in
                    PublicCompetitionRow(competition: competition,
                                         isUserPro: viewModel.isUserPro,
                                         onOpen: { navigation.open(.publicCompetition(competition.competitionId)) },
                                         onJoin: { onJoinPublic(competition) })
                }
            }
        }
    }

    // MARK: - Nothing going on

    @ViewBuilder
    private var startCard: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Who do you\nwant to beat?")
                .fwfFont(.title)
                .accessibilityLabel("Who do you want to beat?")
            if !dynamicTypeSize.isAccessibilitySize {
                RaceLineupView(people: [.init(id: userId, initials: viewModel.initials ?? Racer.you, name: Racer.you, isYou: true)])
            }
            Text("Pick a name and dates, then send friends the link. It takes about a minute.")
                .fwfFont(.detail)
            FWFButton("Start a competition", kind: .inverse) {
                navigation.updateState(sheet: .createCompetition, state: true)
            }
            .accessibilityIdentifier("startCompetitionButton")
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .fwfBlueCard()

        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "link")
                .fwfScaledFont(size: 17, weight: .semibold)
                .accessibilityHidden(true)
            Text("Got an invite link? Open it on this phone and the competition shows up here.")
                .fwfFont(.detail)
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(Color("InkSoft"))
        .padding(.horizontal, 4)
        .padding(.vertical, 2)
    }

    // MARK: - Today

    @ViewBuilder
    private var ringsCard: some View {
        if let activitySummary = viewModel.todayActivitySummary {
            TodaySummaryView(activitySummary: activitySummary,
                             headline: viewModel.todayRingsHeadline,
                             stripItems: viewModel.todayActivityStrip)
                .id(Self.ringsCardId)
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("todayRingsCard")
        } else if viewModel.loadedActivitySummary {
            HealthDataMissingCard { navigation.open(.activityHelp) }
        }
    }
}

private extension HomeView.Arrangement {
    var maxWidth: CGFloat {
        switch self {
        case .single: return 560
        case .columns: return 960
        case .sidebar: return .infinity
        }
    }
}

/// The white circle behind the rings and the user's face.
private struct HeaderCircle: ViewModifier {
    func body(content: Content) -> some View {
        content
            .frame(width: 44, height: 44)
            .background(Circle().fill(Color("Surface")))
            .contentShape(Circle())
            .shadow(color: Color(rgb: 0x16181D, opacity: 0.09), radius: 2, y: 1)
    }
}

// MARK: - Rows

/// A finished competition: the place on a medal, and how it ended.
struct FinishedCompetitionRow: View {
    let competition: CompetitionOverview
    let userId: String?

    private var result: CompetitionResult { CompetitionResult(competition: competition, userId: userId) }

    var body: some View {
        FWFRow(competition.competitionName, subtitle: result.rowSubtitle, isName: true, showsChevron: true) {
            if let placement = result.placement {
                FWFMedal(place: placement, size: 40, showsOrdinal: true)
                    .accessibilityHidden(true)
            } else {
                FWFIconTile(icon: "flag.checkered", isCircle: true)
            }
        }
    }
}

struct PublicCompetitionRow: View {
    let competition: PublicCompetition
    let isUserPro: Bool
    let onOpen: () -> Void
    let onJoin: () -> Void

    private var detail: String {
        let people = String(localized: "\(competition.memberCount) people", comment: "In a competition")
        return "\(people) · \(competition.days.endText.inMidSentence)"
    }

    var body: some View {
        Button(action: onOpen) {
            FWFRow(competition.displayName, subtitle: detail, isName: true, showsChevron: !isUserPro) {
                FWFIconTile(icon: "globe", isCircle: true)
            } trailing: {
                if isUserPro {
                    // Keeps room for the Join button, which sits on top so it can be tapped on its own
                    joinLabel.hidden()
                } else {
                    FWFProChip()
                }
            }
        }
        .buttonStyle(FWFPressableStyle())
        .accessibilityIdentifier("publicCompetitionCard")
        .overlay(alignment: .bottomTrailing) {
            if isUserPro {
                Button(action: onJoin) {
                    joinLabel
                        .background(Capsule().fill(Color("BrandSoft")))
                        .padding(4)
                        .contentShape(Rectangle())
                }
                .buttonStyle(FWFPressableStyle())
                .padding(.trailing, 16)
                .frame(maxHeight: .infinity)
                .accessibilityLabel("Join \(competition.displayName)")
                .accessibilityIdentifier("publicCompetitionRowJoinButton")
            }
        }
    }

    private var joinLabel: some View {
        Text("Join")
            .fwfFont(.detail, weight: .semibold)
            .foregroundStyle(Color("Brand"))
            .padding(.horizontal, 16)
            .frame(minHeight: 36)
    }
}

// MARK: - Notices and placeholders

/// Scores from earlier are on screen because the latest ones couldn't be loaded.
private struct StaleScoresBanner: View {
    let time: String
    let onRetry: () async -> Void

    @State private var isRetrying = false

    var body: some View {
        FWFAdaptiveStack {
            Image(systemName: "wifi.slash")
                .fwfScaledFont(size: 17, weight: .semibold)
                .foregroundStyle(Color("Hot"))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text("Can't update right now").fwfFont(.detail, weight: .semibold)
                Text("Showing scores from \(time)").fwfFont(.caption)
            }
            .foregroundStyle(Color("Ink"))
            .frame(maxWidth: .infinity, alignment: .leading)
            Button {
                Task {
                    isRetrying = true
                    await onRetry()
                    isRetrying = false
                }
            } label: {
                Text("Try again")
                    .fwfFont(.detail, weight: .semibold)
                    .foregroundStyle(Color("Brand"))
                    .opacity(isRetrying ? 0 : 1)
                    .overlay { if isRetrying { ProgressView() } }
                    .padding(.horizontal, 16)
                    .frame(minHeight: 44)
                    .background(Capsule().fill(Color("Surface")))
            }
            .buttonStyle(FWFPressableStyle())
            .disabled(isRetrying)
            .accessibilityIdentifier("retryLoadingCompetitionsButton")
        }
        .padding(.leading, 16)
        .padding(.trailing, 12)
        .padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Color("HotSoft")))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("staleScoresBanner")
    }
}

private struct UpdateBanner: View {
    let onClose: () -> Void

    @Environment(\.openURL) private var openURL

    var body: some View {
        FWFAdaptiveStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                Text("A new version is ready").fwfFont(.detail, weight: .semibold)
                Text("Takes a minute in the App Store").fwfFont(.caption)
            }
            .foregroundStyle(Color("Ink"))
            .frame(maxWidth: .infinity, alignment: .leading)
            Button { openURL(AppStoreLink.url) } label: {
                Text("Update")
                    .fwfFont(.detail, weight: .semibold)
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .frame(minHeight: 44)
                    .background(Capsule().fill(Color("BrandFill")))
            }
            .buttonStyle(FWFPressableStyle())
            Button(action: onClose) {
                Image(systemName: "xmark")
                    .fwfScaledFont(size: 14, weight: .semibold)
                    .foregroundStyle(Color("InkSoft"))
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(FWFPressableStyle())
            .accessibilityLabel("Not now")
        }
        .padding(.leading, 18)
        .padding(.trailing, 6)
        .padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Color("BrandSoft")))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("updateBanner")
    }
}

enum AppStoreLink {
    static let url = URL(string: "https://apps.apple.com/app/id1620795451")!
}

/// The competitions couldn't be loaded and there are no earlier scores to show.
private struct LoadFailedCard: View {
    let onRetry: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(spacing: 10) {
            FWFIconTile(icon: "wifi.slash", size: 56, tint: Color("Hot"), background: Color("HotSoft"))
                .padding(.bottom, 8)
            Text("Can't load your competitions")
                // Smaller when the text is very large, so "competitions" fits on a line
                .fwfFont(dynamicTypeSize.isAccessibilitySize ? .heading : .title)
                .foregroundStyle(Color("Ink"))
                .accessibilityAddTraits(.isHeader)
            Text("Your scores are safe. Check your connection and try again.")
                .fwfFont(.body)
                .foregroundStyle(Color("InkSoft"))
            FWFButton("Try again", action: onRetry)
                .padding(.top, 10)
                .accessibilityIdentifier("retryLoadingCompetitionsButton")
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity)
        .padding(.top, 12)
        .fwfCard()
    }
}

private struct HealthDataMissingCard: View {
    let onShowHelp: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            FWFAdaptiveStack(verticalAlignment: .top, spacing: 14) {
                FWFIconTile(icon: "heart.slash", size: 44, tint: Color("Hot"), background: Color("HotSoft"))
                VStack(alignment: .leading, spacing: 5) {
                    Text("We can't see your activity")
                        .fwfFont(.name)
                        .foregroundStyle(Color("Ink"))
                    Text("Your points won't go up until Apple Health shares it with this app.")
                        .fwfFont(.detail)
                        .foregroundStyle(Color("InkSoft"))
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            FWFButton("Show me how to fix it", action: onShowHelp)
                .accessibilityIdentifier("activityHelpButton")
        }
        .fwfCard()
    }
}

/// The outline of the race card while the competitions load.
private struct LoadingRaceCard: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            bar(width: 190, height: 22)
            HStack(alignment: .bottom) {
                bar(width: 110, height: 46)
                Spacer()
                bar(width: 96, height: 36)
            }
            .padding(.top, 18)
            HStack {
                ForEach(0..<5, id: \.self) { index in
                    if index > 0 { Spacer() }
                    Circle().fill(.white.opacity(0.22)).frame(width: 38, height: 38)
                }
            }
            .background(Capsule().fill(.white.opacity(0.22)).frame(height: 3))
            .padding(.top, 34)
            bar(width: 230, height: 16).padding(.top, 52)
        }
        .padding(20)
        .fwfBlueCard()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Loading your competitions")
        .accessibilityIdentifier("loadingCompetitions")
    }

    private func bar(width: CGFloat, height: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: 9, style: .continuous).fill(.white.opacity(0.22)).frame(width: width, height: height)
    }
}

private struct LoadingRows: View {
    var body: some View {
        FWFGroup {
            ForEach(0..<2, id: \.self) { _ in
                HStack(spacing: 14) {
                    Circle().frame(width: 40, height: 40)
                    VStack(alignment: .leading, spacing: 8) {
                        RoundedRectangle(cornerRadius: 7).frame(width: 150, height: 16)
                        RoundedRectangle(cornerRadius: 6).frame(width: 200, height: 12)
                    }
                    Spacer(minLength: 0)
                }
                .foregroundStyle(Color("SurfaceAlt"))
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - All finished competitions

struct FinishedCompetitionsView: View {
    @ObservedObject var viewModel: HomepageViewModel
    let onOpenCompetition: (UUID) -> Void

    private var finished: [CompetitionOverview] {
        HomepageViewModel.Sections(competitions: viewModel.currentCompetitions ?? []).finished
    }

    private var summary: String {
        let wins = finished.filter { CompetitionResult(competition: $0, userId: viewModel.userId).won }.count
        let count = String(localized: "\(finished.count) competitions")
        return wins == 0 ? count : "\(count) · \(String(localized: "\(wins) wins", comment: "How many competitions the user won"))"
    }

    var body: some View {
        FWFPage {
            FWFPageTitle(title: "Finished", subtitle: summary)
            FWFGroup {
                ForEach(finished) { competition in
                    Button { onOpenCompetition(competition.competitionId) } label: {
                        FinishedCompetitionRow(competition: competition, userId: viewModel.userId)
                    }
                    .buttonStyle(FWFPressableStyle())
                    .accessibilityIdentifier("finishedCompetitionRow")
                }
            }
        }
    }
}
