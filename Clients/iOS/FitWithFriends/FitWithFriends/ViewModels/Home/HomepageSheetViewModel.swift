//
//  HomePageSheetViewModel.swift
//  FitWithFriends
//
//  Created by Dan O'Connor on 3/6/21.
//

import Combine
import Foundation

/// Something that can ask other screens to hold off presenting while it is on screen.
///
/// SwiftUI only shows one sheet at a time. When a sheet attached higher up the view tree is
/// presented while a sheet from lower down is already up, SwiftUI dismisses the lower one to
/// make room. Presenters that live higher up (like the competition results sheet) check this
/// before presenting so they don't knock the homepage sheets (like the health access prompt)
/// off the screen.
protocol IPresentationBlocker: AnyObject {
    /// True from the moment a sheet is requested until it has fully finished dismissing, and while
    /// a page is open on top of the home screen.
    var isBlockingPresentation: Bool { get }

    /// Emits whenever `isBlockingPresentation` may have changed. Emits the current value on subscribe.
    var isBlockingPresentationPublisher: AnyPublisher<Bool, Never> { get }
}

/// A page that opens on top of the home screen, with a back arrow.
enum HomeRoute: Hashable {
    case competition(UUID)
    case person(competitionId: UUID, userId: String)
    case publicCompetition(UUID)
    /// Everyone in a public competition the user hasn't joined.
    case publicStandings(UUID)
    /// Every competition that has ended.
    case finished
    case settings
    case help
    case activityHelp
}

public class HomepageSheetViewModel: ObservableObject, IPresentationBlocker {
    typealias HomepageSheetState = (shouldShow: Bool, contextData: Any?)

    // Order is important - sheets listed first will be given precedence over those listed later
    enum HomepageSheet: String, CaseIterable {
        case permissionPrompt
        case joinCompetition
        case createCompetition
        case proUpgrade

        case none
    }

    /// The pages open on top of the home screen, the one showing last.
    @Published var path: [HomeRoute] = [] {
        didSet { updateBlockingPresentation() }
    }

    @Published var shouldShowSheet = false
    var sheetToShow: HomepageSheet = .none
    var sheetContextData: Any?

    private let stateQueue = DispatchQueue(label: "HomepageSheetStateQueue")

    /// Goes true as soon as any sheet is requested, and only goes false once the sheet has
    /// finished dismissing (see `dismissCurrentSheet`), so nothing else is presented while a
    /// homepage sheet is animating in, on screen, or animating out.
    private var isSheetActive = false {
        didSet { updateBlockingPresentation() }
    }

    private let isBlockingPresentationSubject = CurrentValueSubject<Bool, Never>(false)

    var isBlockingPresentation: Bool { isBlockingPresentationSubject.value }
    var isBlockingPresentationPublisher: AnyPublisher<Bool, Never> { isBlockingPresentationSubject.eraseToAnyPublisher() }
    private var appProtocolCancellable: AnyCancellable?

    /// Order is important, it will decide the priority order for sheets to be shown
    private var homepageSheetState: [HomepageSheet: HomepageSheetState] = [
        .permissionPrompt: (shouldShow: false, contextData: nil),
        .joinCompetition: (shouldShow: false, contextData: nil),
        .createCompetition: (shouldShow: false, contextData: nil),
        .proUpgrade: (shouldShow: false, contextData: nil),
    ]

    init(appProtocolHandler: IAppProtocolHandler, healthKitManager: IHealthKitManager) {
        if healthKitManager.shouldPromptUser {
            updateState(sheet: .permissionPrompt, state: true)
        }

        appProtocolCancellable = appProtocolHandler.protocolDataPublisher.sink { [weak self] in
            if let protocolData = $0,
               protocolData is JoinCompetitionProtocolData {
                self?.updateState(sheet: .joinCompetition, state: true)
            }
        }
    }

    func updateState(sheet: HomepageSheet, state: Bool, contextData: Any? = nil) {
        stateQueue.sync {
            // Check if this update is changing anything
            let currentState = homepageSheetState[sheet]
            guard currentState?.shouldShow != state else {
                // If we haven't changed the state of the sheet, then no need to do an update
                // TODO: check if contextData has changed
                return
            }

            homepageSheetState[sheet] = (shouldShow: state, contextData: contextData)

            var foundSheetToShow = false
            for sheet in HomepageSheet.allCases {
                if homepageSheetState[sheet]?.shouldShow == true {
                    sheetToShow = sheet
                    sheetContextData = homepageSheetState[sheet]?.contextData
                    foundSheetToShow = true
                    break
                }
            }

            if foundSheetToShow {
                isSheetActive = true
            }

            DispatchQueue.main.async {
                self.shouldShowSheet = foundSheetToShow
            }
        }
    }

    /// Call from the sheet's `onDismiss`, once the sheet has fully finished dismissing.
    /// - Parameter nextSheet: a sheet to show next, requested before other presenters are told
    ///   the homepage is free so they don't jump in between the two sheets.
    func dismissCurrentSheet(thenShow nextSheet: HomepageSheet? = nil) {
        updateState(sheet: sheetToShow, state: false)

        if let nextSheet {
            updateState(sheet: nextSheet, state: true)
        }

        let anySheetWanted = stateQueue.sync {
            homepageSheetState.values.contains { $0.shouldShow }
        }
        if !anySheetWanted {
            isSheetActive = false
        }
    }

    private func updateBlockingPresentation() {
        let isBlocking = isSheetActive || !path.isEmpty
        if isBlockingPresentationSubject.value != isBlocking {
            isBlockingPresentationSubject.send(isBlocking)
        }
    }

    // MARK: - Pages

    func open(_ route: HomeRoute) {
        path.append(route)
    }

    /// Closes every page and goes back to the home screen.
    func returnHome() {
        path = []
    }
}
