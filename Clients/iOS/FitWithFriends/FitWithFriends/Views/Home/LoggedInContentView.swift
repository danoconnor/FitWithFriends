//
//  LoggedInContentView.swift
//  FitWithFriends
//
//  Created by Dan O'Connor on 7/29/21.
//
//  Holds the home screen, the pages that open from it, and the sheets that come up over it.
//

import StoreKit
import SwiftUI

struct LoggedInContentView: View {
    private let objectGraph: IObjectGraph

    @StateObject private var navigation: HomepageSheetViewModel
    @StateObject private var homepageViewModel: HomepageViewModel
    @StateObject private var competitionEndAlertViewModel: CompetitionEndAlertViewModel
    @ObservedObject private var versionViewModel: AppVersionViewModel

    @Namespace private var zoomNamespace
    @Environment(\.requestReview) private var requestReview
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    /// What to open once the results popup has closed. Opening it while the popup is still
    /// animating out gets dropped by SwiftUI.
    private enum AfterResults {
        case createCompetition
        case standings(UUID)
    }

    @State private var afterResults: AfterResults?
    /// The competition beside the list on a wide iPad. Nil for the one at the top.
    @State private var sidebarSelection: UUID?
    @State private var showsSidebar = false

    init(objectGraph: IObjectGraph, versionViewModel: AppVersionViewModel) {
        self.objectGraph = objectGraph
        self.versionViewModel = versionViewModel
        // Built up front so the competition results sheet can hold off while a homepage sheet
        // (like the health access prompt) is up. The results sheet is attached higher in the
        // view tree, so presenting it would make SwiftUI dismiss the homepage sheet.
        let navigation = HomepageSheetViewModel(appProtocolHandler: objectGraph.appProtocolHandler,
                                                healthKitManager: objectGraph.healthKitManager)
        _navigation = StateObject(wrappedValue: navigation)
        _homepageViewModel = StateObject(wrappedValue: HomepageViewModel(authenticationManager: objectGraph.authenticationManager,
                                                                         competitionManager: objectGraph.competitionManager,
                                                                         healthKitManager: objectGraph.healthKitManager,
                                                                         subscriptionManager: objectGraph.subscriptionManager,
                                                                         userService: objectGraph.userService))
        _competitionEndAlertViewModel = StateObject(wrappedValue: CompetitionEndAlertViewModel(
            competitionManager: objectGraph.competitionManager,
            authenticationManager: objectGraph.authenticationManager,
            presentationBlocker: navigation
        ))
    }

    var body: some View {
        ZStack {
            GeometryReader { geometry in
                if isWide(geometry.size) {
                    sidebarLayout
                } else {
                    NavigationStack(path: $navigation.path) {
                        HomeView(viewModel: homepageViewModel,
                                 navigation: navigation,
                                 versionViewModel: versionViewModel,
                                 arrangement: horizontalSizeClass == .regular && geometry.size.width >= 700 ? .columns : .single,
                                 zoomNamespace: zoomNamespace,
                                 onOpenCompetition: { navigation.open(.competition($0)) },
                                 onJoinPublic: joinPublic)
                            .navigationDestination(for: HomeRoute.self) { page(for: $0, zooms: true) }
                    }
                }
            }
            .background {
                GeometryReader { geometry in
                    Color("Bg").ignoresSafeArea()
                        .onChange(of: isWide(geometry.size), initial: true) { _, isWide in showsSidebar = isWide }
                }
            }
            .onChange(of: showsSidebar) { _, showsSidebar in
                // Turning an iPad on its side moves the open competition beside the list
                if showsSidebar, case let .competition(competitionId) = navigation.path.first {
                    sidebarSelection = competitionId
                    navigation.path.removeFirst()
                }
            }
            .sheet(isPresented: $navigation.shouldShowSheet, onDismiss: { navigation.dismissCurrentSheet() }) { sheet }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
                guard ProcessInfo.processInfo.environment["FWF_UI_TESTING"] != "1" else { return }
                Task.detached {
                    await self.homepageViewModel.refreshData()
                }
            }

            if competitionEndAlertViewModel.shouldShowConfetti, !reduceMotion {
                ConfettiOverlayView()
            }
        }
        .tint(Color("Brand"))
        .sheet(
            isPresented: Binding(
                get: { competitionEndAlertViewModel.isPresentingResults },
                set: { if !$0 { competitionEndAlertViewModel.dismissCurrent() } }
            ),
            onDismiss: {
                switch afterResults {
                case .createCompetition: navigation.updateState(sheet: .createCompetition, state: true)
                case let .standings(competitionId): openCompetition(competitionId)
                case nil: break
                }
                afterResults = nil

                // After any follow-on screen is requested, so a recap that's coming back
                // waits for it to close.
                competitionEndAlertViewModel.resultsSheetDidDismiss()
            }
        ) {
            CompetitionEndView(
                viewModel: competitionEndAlertViewModel,
                onRematch: { afterResults = .createCompetition },
                onViewStandings: { afterResults = .standings($0.competitionId) }
            )
        }
        .onChange(of: competitionEndAlertViewModel.ratingRequestCount) {
            // Development builds always show the prompt, which would cover the app in UI tests.
            guard ProcessInfo.processInfo.environment["FWF_UI_TESTING"] != "1" else { return }
            requestReview()
        }
    }

    // MARK: - iPad on its side

    /// Room for the list beside an open competition.
    private func isWide(_ size: CGSize) -> Bool {
        horizontalSizeClass == .regular && size.width >= 1000 && size.width > size.height
    }

    private var sidebarLayout: some View {
        HStack(spacing: 0) {
            NavigationStack {
                HomeView(viewModel: homepageViewModel,
                         navigation: navigation,
                         versionViewModel: versionViewModel,
                         arrangement: .sidebar(selection: selectedCompetitionId),
                         zoomNamespace: zoomNamespace,
                         onOpenCompetition: openCompetition,
                         onJoinPublic: joinPublic)
            }
            .frame(width: 372)

            Rectangle().fill(Color("Border")).frame(width: 1).ignoresSafeArea()

            NavigationStack(path: $navigation.path) {
                Group {
                    if let selectedCompetitionId {
                        competitionPage(selectedCompetitionId).id(selectedCompetitionId)
                    } else {
                        Color("Bg").ignoresSafeArea()
                    }
                }
                .navigationDestination(for: HomeRoute.self) { page(for: $0, zooms: false) }
            }
        }
    }

    /// The one the user picked, or the one at the top of the list.
    private var selectedCompetitionId: UUID? {
        let competitions = homepageViewModel.currentCompetitions ?? []
        if let sidebarSelection, competitions.contains(where: { $0.competitionId == sidebarSelection }) {
            return sidebarSelection
        }
        let sections = HomepageViewModel.Sections(competitions: competitions)
        return (sections.cards.first ?? sections.finished.first)?.competitionId
    }

    /// Opens a competition from anywhere: as the selected one beside the list, and as a page on
    /// top of the home screen.
    private func openCompetition(_ competitionId: UUID) {
        sidebarSelection = competitionId
        navigation.path = showsSidebar ? [] : [.competition(competitionId)]
    }

    // MARK: - Pages

    @ViewBuilder
    private func page(for route: HomeRoute, zooms: Bool) -> some View {
        switch route {
        case let .competition(competitionId):
            if zooms && !reduceMotion {
                competitionPage(competitionId)
                    .navigationTransition(.zoom(sourceID: competitionId, in: zoomNamespace))
            } else {
                competitionPage(competitionId)
            }
        case let .person(competitionId, userId):
            PersonView(competitionId: competitionId, userId: userId, objectGraph: objectGraph)
        case let .publicCompetition(competitionId):
            PublicCompetitionDetailView(competitionId: competitionId,
                                        objectGraph: objectGraph,
                                        onSeeAll: { navigation.open(.publicStandings(competitionId)) },
                                        onUpgrade: { navigation.updateState(sheet: .proUpgrade, state: true) },
                                        onJoined: { navigation.returnHome() })
        case let .publicStandings(competitionId):
            PublicStandingsView(competitionId: competitionId, objectGraph: objectGraph)
        case .finished:
            FinishedCompetitionsView(viewModel: homepageViewModel) { navigation.open(.competition($0)) }
        case .settings:
            SettingsView(homepageViewModel: homepageViewModel,
                         navigation: navigation,
                         emailUtility: objectGraph.emailUtility,
                         serverEnvironmentManager: objectGraph.serverEnvironmentManager,
                         subscriptionManager: objectGraph.subscriptionManager)
        case .help:
            AboutCompetitionsView()
        case .activityHelp:
            AboutHealthDataView()
        }
    }

    private func competitionPage(_ competitionId: UUID) -> some View {
        CompetitionDetailView(competitionId: competitionId,
                              objectGraph: objectGraph,
                              onOpenPerson: { navigation.open(.person(competitionId: competitionId, userId: $0.userId)) },
                              onRematch: { navigation.updateState(sheet: .createCompetition, state: true) },
                              onGone: {
                                  // Also closes the pages on top of it
                                  if let index = navigation.path.firstIndex(of: .competition(competitionId)) {
                                      navigation.path.removeSubrange(index...)
                                  }
                              })
    }

    private func joinPublic(_ competition: PublicCompetition) {
        Task {
            do {
                try await objectGraph.competitionManager.joinPublicCompetition(competitionId: competition.competitionId)
            } catch {
                Logger.traceError(message: "Failed to join public competition \(competition.competitionId)", error: error)
                // Its page explains what went wrong and has a button to try again
                navigation.open(.publicCompetition(competition.competitionId))
            }
        }
    }

    // MARK: - Sheets

    @ViewBuilder
    private var sheet: some View {
        switch navigation.sheetToShow {
        case .createCompetition:
            CreateCompetitionView(homepageSheetViewModel: navigation, objectGraph: objectGraph)
        case .permissionPrompt:
            PermissionPromptView(homepageSheetViewModel: navigation, objectGraph: objectGraph)
        case .joinCompetition:
            JoinCompetitionView(homepageSheetViewModel: navigation, objectGraph: objectGraph)
        case .proUpgrade:
            ProUpgradeView(subscriptionManager: objectGraph.subscriptionManager)
        case .none:
            EmptyView()
        }
    }
}

#Preview {
    LoggedInContentView(objectGraph: MockObjectGraph(),
                        versionViewModel: AppVersionViewModel(appVersionManager: MockObjectGraph().appVersionManager))
}
