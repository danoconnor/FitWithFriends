//
//  CompetitionEndView.swift
//  FitWithFriends
//
//  The results popup shown over the home screen when competitions have ended since the user
//  last looked. However many ended, there is one popup:
//
//  - Several: a list with every result, wins first. Tapping one opens its podium inside the
//    same popup, with a way back to the list.
//  - One: straight to its podium.
//
//  Closing it marks everything in it as seen.
//

import Accessibility
import SwiftUI

struct CompetitionEndView: View {
    @ObservedObject var viewModel: CompetitionEndAlertViewModel
    /// The parent opens the new competition form once this popup is gone. Opening it from here,
    /// while the popup is still animating out, gets dropped by SwiftUI.
    var onRematch: () -> Void = {}
    /// The parent opens the competition's own page after this popup is gone.
    var onViewStandings: (CompetitionOverview) -> Void = { _ in }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.displayScale) private var displayScale
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    @State private var shareContent: ShareContent?
    /// The last podium opened from the list, so going back returns to the same place in it.
    @State private var lastOpenedId: UUID?

    private var isShowingList: Bool { viewModel.isRecap && viewModel.currentEndCompetition == nil }

    private var celebrates: Bool {
        isShowingList ? viewModel.recapHasWin : viewModel.currentResult?.won == true
    }

    private var hasLargeText: Bool { dynamicTypeSize.isAccessibilitySize }

    var body: some View {
        // Two separate scroll views, so a podium always opens at its top
        Group {
            if isShowingList {
                list
            } else if let result = viewModel.currentResult {
                podium(result)
            }
        }
        .overlay {
            if celebrates && !reduceMotion { ConfettiOverlayView() }
        }
        .presentationDetents(isShowingList && !hasLargeText ? [.fraction(0.72), .large] : [.large])
        .presentationDragIndicator(.hidden)
        .presentationCornerRadius(34)
        .onChange(of: viewModel.currentEndCompetition?.competitionId) {
            // The content was swapped in place, so point VoiceOver at the new screen
            AccessibilityNotification.ScreenChanged().post()
        }
        .accessibilityAction(.escape) {
            if viewModel.isRecap && !isShowingList {
                viewModel.returnToRecap()
            } else {
                viewModel.dismissCurrent()
            }
        }
        .sheet(item: $shareContent) { ShareSheet(activityItems: $0.items) }
    }

    // MARK: - Blue top

    private func top<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(spacing: 0) {
            ZStack {
                if !hasLargeText {
                    Text("Final results").fwfFont(.body, weight: .semibold)
                }
                HStack {
                    if viewModel.isRecap && !isShowingList {
                        circleButton("chevron.left", label: "All results") { viewModel.returnToRecap() }
                            .accessibilityIdentifier("competitionEndBackToRecap")
                    }
                    Spacer()
                }
                HStack {
                    if !viewModel.isRecap || isShowingList { closeButton }
                    Spacer()
                    if viewModel.isRecap && !isShowingList { closeButton }
                }
            }
            .padding(.top, 14)
            content()
        }
        .padding(.horizontal, FWFMetrics.pageMargin)
        .frame(maxWidth: .infinity)
        .foregroundStyle(.white)
        .background {
            FWFPalette.resultGradient
                .overlay { if celebrates && reduceMotion { ConfettiPattern(keepsCenterFree: true) } }
        }
    }

    private var closeButton: some View {
        circleButton("xmark", label: "Close") { viewModel.dismissCurrent() }
            .accessibilityIdentifier("competitionEndDismiss")
    }

    private func circleButton(_ icon: String, label: LocalizedStringResource, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 17, weight: .semibold))
                .frame(width: 44, height: 44)
                .background(Circle().fill(.white.opacity(0.2)))
        }
        .buttonStyle(FWFPressableStyle())
        .accessibilityLabel(Text(label))
    }

    /// Pulling the page down shows more blue above it, and scrolling up more of the page's color below.
    private func page(_ color: Color) -> some View {
        VStack(spacing: 0) {
            FWFPalette.you
            color
        }
        .ignoresSafeArea()
    }

    // MARK: - Several results

    private var list: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    top {
                        Text(verbatim: "\(hasLargeText ? viewModel.shortRecapHeadline : viewModel.recapHeadline)\n\(viewModel.recapAccent)")
                            .fwfFont(.title)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.top, 20)
                            .padding(.bottom, 52)
                            .accessibilityAddTraits(.isHeader)
                            .accessibilityIdentifier("competitionEndHeadline")
                    }
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("competitionEndScreen")

                    VStack(alignment: .leading, spacing: 14) {
                        FWFGroup(dividerInset: 78) {
                            ForEach(viewModel.recapResults, id: \.competition.competitionId) { result in
                                RecapRow(result: result) {
                                    lastOpenedId = result.competition.competitionId
                                    viewModel.showPodium(for: result.competition)
                                }
                                .id(result.competition.competitionId)
                            }
                        }
                        if let note = viewModel.olderResultsNote {
                            Text(note)
                                .fwfFont(.detail)
                                .foregroundStyle(Color("InkSoft"))
                                .fixedSize(horizontal: false, vertical: true)
                                .padding(.horizontal, 4)
                                .accessibilityIdentifier("competitionRecapOlderNote")
                        }
                    }
                    .padding(.horizontal, FWFMetrics.pageMargin)
                    // The card sits on the blue's edge
                    .padding(.top, -28)
                    .padding(.bottom, 24)
                    .frame(maxWidth: .infinity)
                    .background(Color("Bg"))
                }
            }
            .background(page(Color("Bg")))
            .fwfFooter {
                FWFButton("Done") { viewModel.dismissCurrent() }
                    .accessibilityIdentifier("competitionEndDone")
            }
            .onAppear {
                if let lastOpenedId { proxy.scrollTo(lastOpenedId, anchor: .center) }
            }
        }
    }

    // MARK: - One result

    private func podium(_ result: CompetitionResult) -> some View {
        ScrollView {
            VStack(spacing: 0) {
                top {
                    VStack(spacing: 4) {
                        Text(result.competition.competitionName)
                            .fwfFont(.name)
                        Text(result.headline)
                            .fwfFont(.hero)
                            .minimumScaleFactor(0.6)
                            .accessibilityAddTraits(.isHeader)
                            .accessibilityIdentifier("competitionEndHeadline")
                        Text(result.subline)
                            .fwfFont(.body, weight: .semibold)
                            .accessibilityIdentifier("competitionEndSubline")
                    }
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 18)
                    if result.standings.hasScores {
                        PodiumView(entries: result.podiumEntries)
                            .padding(.top, celebrates && !hasLargeText ? 76 : 44)
                    } else {
                        Color.clear.frame(height: 32)
                    }
                }
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("competitionEndScreen")

                VStack(spacing: 16) {
                    if let you = result.standings.you, !result.isUserOnPodium {
                        StandingsRow(racer: you, unit: result.standings.unit)
                            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                    }
                    if let texts = viewModel.resultTexts {
                        StatsRow(texts: texts)
                    } else if viewModel.isLoadingSummaries {
                        StatsRow.placeholder
                    }
                    // Pinned buttons would cover the podium with very large text
                    if dynamicTypeSize.isAccessibilitySize {
                        VStack(spacing: 10) { podiumButtons(result) }
                    }
                }
                .padding(.horizontal, FWFMetrics.pageMargin)
                .padding(.vertical, 16)
                .frame(maxWidth: .infinity)
                .background(Color("Surface"))
            }
        }
        .background(page(Color("Surface")))
        .fwfFooter(background: Color("Surface")) {
            if !dynamicTypeSize.isAccessibilitySize { podiumButtons(result) }
        }
    }

    @ViewBuilder
    private func podiumButtons(_ result: CompetitionResult) -> some View {
        FWFButton("Rematch", icon: "arrow.clockwise") {
            onRematch()
            viewModel.dismissCurrent()
        }
        .accessibilityIdentifier("competitionEndRematchButton")

        // Side by side when they fit, one under the other with larger text
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) { shareAndStandingsButtons(result) }
            VStack(spacing: 10) { shareAndStandingsButtons(result) }
        }
    }

    @ViewBuilder
    private func shareAndStandingsButtons(_ result: CompetitionResult) -> some View {
        FWFButton("Share", icon: "square.and.arrow.up", kind: .tinted) {
            shareContent = result.shareContent(displayScale: displayScale)
        }
        .accessibilityIdentifier("competitionEndShareButton")
        FWFButton("Full standings", kind: .tinted) {
            onViewStandings(result.competition)
            viewModel.closeForStandings()
        }
        .accessibilityIdentifier("competitionEndStandingsButton")
    }
}

private struct RecapRow: View {
    let result: CompetitionResult
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            FWFRow(result.competition.competitionName, subtitle: result.recapSubtitle, isName: true, showsChevron: true) {
                if let place = result.placement {
                    FWFMedal(place: place, size: 40, showsOrdinal: true)
                } else {
                    FWFIconTile(icon: "flag.checkered", isCircle: true)
                }
            }
        }
        .buttonStyle(FWFPressableStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(result.spokenDescription)
        .accessibilityHint("Shows the podium")
        .accessibilityAction(.default, action)
        .accessibilityIdentifier("competitionRecapRow")
    }
}
