//
//  CompetitionEndView.swift
//  FitWithFriends
//
//  The results sheet shown over the home feed when competitions have ended since the user
//  last looked. However many ended, there is one sheet:
//
//  - Several: a recap list with every result (wins first). Tapping one opens its podium
//    inside the same sheet, with a way back to the list.
//  - One: straight to its podium (design Direction B). It names the competition, celebrates
//    a win with a brand-gradient header + confetti, visualizes the top 3, and highlights the
//    user's "You finished Nth of N" row.
//
//  "Done" (or dragging the sheet down) marks everything in it as seen.
//
//  Tapping "Share" renders a standalone result card (CompetitionShareCardView) to an
//  image via ImageRenderer and offers it — plus a hype sentence and the App Store link —
//  through the system share sheet.
//

import Accessibility
import ConfettiSwiftUI
import SwiftUI

struct CompetitionEndView: View {
    @ObservedObject var viewModel: CompetitionEndAlertViewModel
    /// Invoked when the user taps the rematch CTA. The parent is responsible for opening the
    /// create wizard once this sheet has fully dismissed — presenting it here (while the sheet
    /// is still animating out) gets dropped by SwiftUI.
    var onRematch: () -> Void = {}
    /// Invoked when the user taps "Full standings" — the parent routes to the Competition
    /// Detail screen (which renders the full leaderboard) after this sheet dismisses.
    var onViewStandings: (CompetitionOverview) -> Void = { _ in }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.displayScale) private var displayScale
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// Set to present the share sheet. The sheet is driven by its contents rather than a
    /// separate flag: with a flag, SwiftUI could build the sheet before it saw the new items,
    /// so the first tap on Share opened an empty sheet.
    @State private var shareContent: ShareContent?
    @State private var confettiTrigger = 0
    /// The last podium opened from the recap, so going back returns to the same place in the list.
    @State private var lastOpenedId: UUID?

    private var isShowingRecapList: Bool {
        viewModel.isRecap && viewModel.currentEndCompetition == nil
    }

    /// Whether the header celebrates a win: any win for the recap, this one for a podium.
    private var won: Bool {
        isShowingRecapList ? viewModel.recapHasWin : viewModel.endOutcome == .won
    }

    var body: some View {
        VStack(spacing: 0) {
            // Two separate scroll views, so a podium always opens at its top.
            if isShowingRecapList {
                recapList
            } else {
                podium
            }
            doneBar
        }
        .background(Color("Surface"))
        // At accessibility text sizes the short sheet leaves almost no room to read.
        .presentationDetents(dynamicTypeSize.isAccessibilitySize ? [.large] : [.height(640), .large])
        .presentationDragIndicator(.hidden)
        .presentationCornerRadius(30)
        .onChange(of: viewModel.currentEndCompetition?.competitionId) {
            // The content was swapped in place, so point VoiceOver at the new screen.
            AccessibilityNotification.ScreenChanged().post()
        }
        .accessibilityAction(.escape) {
            if viewModel.isRecap && !isShowingRecapList {
                viewModel.returnToRecap()
            } else {
                viewModel.dismissCurrent()
            }
        }
        .sheet(item: $shareContent) { content in
            ShareSheet(activityItems: content.items)
        }
    }

    // MARK: - Recap list

    private var recapList: some View {
        let rows = viewModel.recapRows
        return ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    headerCap {
                        eyebrow
                        headline(viewModel.recapHeadline, accent: viewModel.recapAccent)
                    }
                    VStack(spacing: 0) {
                        ForEach(rows) { row in
                            CompetitionRecapRowView(row: row) {
                                lastOpenedId = row.id
                                viewModel.showPodium(for: row.competition)
                            }
                            .id(row.id)

                            if row.id != rows.last?.id || viewModel.olderResultsNote != nil {
                                Rectangle()
                                    .fill(Color("Border"))
                                    .frame(height: 1)
                            }
                        }

                        if let note = viewModel.olderResultsNote {
                            Text(note)
                                .fwfScaledFont(size: 13)
                                .foregroundStyle(Color("InkSoft"))
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 22)
                                .padding(.vertical, 14)
                                .accessibilityIdentifier("competitionRecapOlderNote")
                        }
                    }
                    .padding(.top, 6)
                    .frame(maxWidth: .infinity)
                    .background(bodyBackground)
                    .clipShape(bodyShape)
                    .padding(.top, -12)
                }
            }
            .scrollBounceBehavior(.basedOnSize)
            .onAppear {
                if let lastOpenedId {
                    proxy.scrollTo(lastOpenedId, anchor: .center)
                }
            }
        }
    }

    // MARK: - Podium

    private var podium: some View {
        ScrollView {
            VStack(spacing: 0) {
                headerCap {
                    if viewModel.isRecap {
                        backToRecapButton
                    } else {
                        eyebrow
                    }
                    headline(viewModel.currentEndCompetition?.competitionName ?? "",
                             accent: viewModel.headlineAccent)
                }
                podiumBody
                    .padding(.top, -12)
            }
        }
        .scrollBounceBehavior(.basedOnSize)
    }

    private var backToRecapButton: some View {
        Button {
            viewModel.returnToRecap()
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "chevron.left")
                Text("All results")
            }
            .fwfScaledFont(size: 14, weight: .semibold)
            .foregroundStyle(won ? Color.white : Color("Brand"))
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.vertical, -10)
        .accessibilityIdentifier("competitionEndBackToRecap")
    }

    // MARK: - Done

    private var doneBar: some View {
        VStack(spacing: 0) {
            Rectangle()
                .fill(Color("Border"))
                .frame(height: 1)
            inkButton(title: "Done") {
                viewModel.dismissCurrent()
            }
            .accessibilityIdentifier("competitionEndDismiss")
            .padding(.horizontal, 22)
            .padding(.vertical, 12)
        }
        .background(Color("Surface"))
    }

    // MARK: - Header cap

    private func headerCap<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            grabHandle

            VStack(alignment: .leading, spacing: 9) {
                content()
            }
            .padding(.top, 8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 22)
        .padding(.bottom, 30)
        .background(headerBackground)
        .overlay(alignment: .top) {
            if won {
                Color.clear
                    .frame(height: 1)
                    .confettiCannon(trigger: $confettiTrigger,
                                    num: 60,
                                    colors: confettiColors,
                                    openingAngle: .degrees(40),
                                    closingAngle: .degrees(140),
                                    radius: 220)
            }
        }
        .onAppear {
            // Once per popup: not again for each podium opened from the recap, nor when the
            // recap comes back after viewing full standings.
            guard won, viewModel.shouldShowConfetti, !reduceMotion, confettiTrigger == 0 else { return }
            confettiTrigger += 1
        }
    }

    @ViewBuilder
    private var headerBackground: some View {
        if won {
            LinearGradient(colors: [Color("BrandDeepHi"), Color("BrandDeep")],
                           startPoint: .topLeading,
                           endPoint: .bottomTrailing)
        } else {
            Color("SurfaceAlt")
        }
    }

    private var confettiColors: [Color] {
        [Color("Move"), Color("Exercise"), Color("Stand"), Color("Gold"), Color("BrandHi")]
    }

    private var grabHandle: some View {
        // We draw the handle ourselves (system indicator is hidden) so it can carry the
        // win-mode white treatment from the design. Hidden from VoiceOver, which has Done.
        Button {
            viewModel.dismissCurrent()
        } label: {
            Capsule()
                .fill((won ? Color.white.opacity(0.6) : Color("InkFaint")).opacity(won ? 1 : 0.7))
                .frame(width: 38, height: 5)
                .frame(maxWidth: .infinity)
                .padding(.top, 10)
                .padding(.bottom, 2)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHidden(true)
    }

    private var eyebrow: some View {
        HStack(spacing: 7) {
            if won {
                Image(systemName: "trophy.fill")
                    .fwfScaledFont(size: 12, weight: .semibold)
                    .foregroundStyle(.white)
                    .accessibilityHidden(true)
            }
            Text("Final results")
                .tracking(1.05)
                .textCase(.uppercase)
                .fwfScaledFont(size: 10.5, weight: .semibold)
                .foregroundStyle(won ? Color.white.opacity(0.82) : Color("InkSoft"))
                .accessibilityIdentifier("competitionEndScreen")
        }
    }

    private func headline(_ title: String, accent: String) -> some View {
        let primary = won ? Color.white : Color("Ink")
        let accentColor = won ? Color.white.opacity(0.82) : Color("InkSoft")
        return (
            Text(title + "\n")
                .foregroundColor(primary)
            + Text(accent)
                .italic()
                .foregroundColor(accentColor)
        )
        .tracking(-0.54)
        .fwfScaledFont(size: 27, design: .serif, relativeTo: .title)
        .lineSpacing(1)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityAddTraits(.isHeader)
        .accessibilityIdentifier("competitionEndHeadline")
    }

    // MARK: - Body region (white)

    private var bodyShape: UnevenRoundedRectangle {
        UnevenRoundedRectangle(topLeadingRadius: 20, topTrailingRadius: 20, style: .continuous)
    }

    private var bodyBackground: some View {
        bodyShape.fill(Color("Surface"))
    }

    private var podiumBody: some View {
        VStack(spacing: 18) {
            CompetitionPodiumView(entries: viewModel.podiumEntries,
                                  scoringUnit: viewModel.currentEndCompetition?.scoringUnit ?? .points)
            CompetitionResultSummaryRow(placement: viewModel.userPlacement,
                                        title: youFinishedTitle,
                                        subline: viewModel.outcomeSubline,
                                        score: viewModel.userScoreValue,
                                        unitTag: viewModel.unitTagText)
            actions
        }
        .padding(.top, 20)
        .padding(.horizontal, 22)
        .padding(.bottom, 24)
        .frame(maxWidth: .infinity)
        .background(bodyBackground)
    }

    private var youFinishedTitle: String {
        guard viewModel.userPlacement != nil else { return "Competition complete" }
        return "You finished \(viewModel.userPositionOrdinal ?? "") of \(viewModel.memberCount)"
    }

    // MARK: - Actions

    private var actions: some View {
        VStack(spacing: 9) {
            // Rematch — restarts the same competition with the same people.
            inkButton(title: "Rematch", icon: "arrow.clockwise") {
                onRematch()
                viewModel.dismissCurrent()
            }
            .accessibilityIdentifier("competitionEndRematchButton")

            // Side by side when they fit, stacked at larger text sizes.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 9) { shareAndStandingsButtons }
                VStack(spacing: 9) { shareAndStandingsButtons }
            }
        }
        .padding(.top, 4)
    }

    @ViewBuilder
    private var shareAndStandingsButtons: some View {
        ghostButton(title: "Share", icon: "square.and.arrow.up", color: Color("Ink")) {
            presentShare()
        }
        .accessibilityIdentifier("competitionEndShareButton")

        ghostButton(title: "Full standings", icon: "list.number", color: Color("Brand")) {
            if let competition = viewModel.currentEndCompetition {
                onViewStandings(competition)
            }
            viewModel.closeForStandings()
        }
        .accessibilityIdentifier("competitionEndStandingsButton")
    }

    private func inkButton(title: String, icon: String? = nil, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let icon {
                    Image(systemName: icon)
                        .fwfScaledFont(size: 17, weight: .semibold)
                }
                Text(title)
                    .fwfScaledFont(size: 16, weight: .semibold)
            }
            .foregroundStyle(Color("BgDeep"))
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Color("Ink"))
            )
        }
        .buttonStyle(.plain)
    }

    private func ghostButton(title: String, icon: String, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 7) {
                Image(systemName: icon)
                Text(title)
                    .lineLimit(1)
            }
            .fwfScaledFont(size: 14.5, weight: .semibold)
            .foregroundStyle(color)
            .padding(.vertical, 8)
            .padding(.horizontal, 6)
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color("Surface"))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Color("BorderStrong"), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Share

    private func presentShare() {
        var items: [Any] = []
        if let image = renderShareCard() {
            items.append(image)
        }
        items.append(viewModel.shareText)
        if let url = URL(string: CompetitionEndAlertViewModel.appStoreURL) {
            items.append(url)
        }
        shareContent = ShareContent(items: items)
    }

    private struct ShareContent: Identifiable {
        let id = UUID()
        let items: [Any]
    }

    private func renderShareCard() -> UIImage? {
        let card = CompetitionShareCardView(
            outcome: viewModel.endOutcome,
            competitionName: viewModel.currentEndCompetition?.competitionName ?? "",
            accent: viewModel.headlineAccent,
            entries: viewModel.podiumEntries,
            scoringUnit: viewModel.currentEndCompetition?.scoringUnit ?? .points,
            placement: viewModel.userPlacement,
            youFinishedTitle: youFinishedTitle,
            subline: viewModel.outcomeSubline,
            score: viewModel.userScoreValue,
            unitTag: viewModel.unitTagText
        )
        // Force light mode and the standard text size so the shared card reads consistently
        // regardless of device settings (the card has a fixed size).
        let renderer = ImageRenderer(content: card
            .environment(\.colorScheme, .light)
            .environment(\.dynamicTypeSize, .large))
        renderer.scale = max(displayScale, 3)
        return renderer.uiImage
    }
}

// MARK: - Recap list row

/// One competition in the recap list: placement medallion, name, and when it ended.
struct CompetitionRecapRowView: View {
    let row: CompetitionEndAlertViewModel.RecapRow
    let onTap: () -> Void

    @ScaledMetric(relativeTo: .body) private var medallionSize: CGFloat = 42

    var body: some View {
        let medal = MedalPalette.color(for: row.placement)
        Button(action: onTap) {
            HStack(spacing: 12) {
                ZStack {
                    Circle().fill(medal ?? Color("SurfaceAlt"))
                    Text(row.ordinal ?? "—")
                        .fwfScaledFont(size: 14, weight: .bold)
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        // Dark on every medal color, in light and dark mode.
                        .foregroundStyle(medal != nil ? Color.black.opacity(0.85) : Color("InkSoft"))
                        .padding(4)
                }
                .frame(width: medallionSize, height: medallionSize)

                VStack(alignment: .leading, spacing: 2) {
                    Text(row.competition.competitionName)
                        .fwfScaledFont(size: 17, design: .serif)
                        .foregroundStyle(Color("Ink"))
                    Text(row.detail)
                        .fwfScaledFont(size: 13)
                        .foregroundStyle(Color("InkSoft"))
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)

                Spacer(minLength: 8)

                Image(systemName: "chevron.right")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Color("InkFaint"))
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 12)
            .background(row.won ? Color("Gold").opacity(0.12) : Color.clear)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(row.accessibilityLabel)
        .accessibilityHint("Shows the podium")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { onTap() }
        .accessibilityIdentifier("competitionRecapRow")
    }
}

// MARK: - Shared podium visualization (top-3 pedestals)

/// The top-3 podium used by both the result sheet and the rendered share card. Stage order
/// left → right is 2nd · 1st · 3rd (center-tallest). The current user's pedestal — when they're
/// on the podium — gets the brand-gradient highlight.
struct CompetitionPodiumView: View {
    let entries: [CompetitionEndAlertViewModel.PodiumEntry]
    let scoringUnit: ScoringUnit

    var body: some View {
        let byPosition = Dictionary(uniqueKeysWithValues: entries.map { ($0.position, $0) })
        let staged = [byPosition[2], byPosition[1], byPosition[3]].compactMap { $0 }
        return HStack(alignment: .bottom, spacing: 10) {
            ForEach(staged) { entry in
                column(entry)
            }
        }
        .frame(maxWidth: .infinity)
        // The columns have a fixed width; past this size names and scores would be cut off.
        // The rows around the podium carry the user's result at any size.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .accessibilityElement(children: .contain)
    }

    private func column(_ entry: CompetitionEndAlertViewModel.PodiumEntry) -> some View {
        let isYou = entry.isCurrentUser
        let medal = MedalPalette.color(for: entry.position)

        return VStack(spacing: 0) {
            FWFAvatar(name: isYou ? "You" : entry.displayName,
                      size: entry.position == 1 ? 46 : 38,
                      ring: medal)

            Text(isYou ? "You" : entry.firstName)
                .fwfScaledFont(size: 12, weight: isYou ? .bold : .semibold)
                .foregroundStyle(Color("Ink"))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .truncationMode(.tail)
                .padding(.top, 7)

            Text(pointsText(entry.points))
                .fwfScaledFont(size: 12.5, weight: .bold)
                .monospacedDigit()
                .foregroundStyle(Color("Ink"))
                .padding(.top, 1)

            pedestal(entry: entry, highlighted: isYou, medal: medal)
                .padding(.top, 8)
        }
        .frame(width: 84)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spokenLabel(for: entry))
        // Read 1st, 2nd, 3rd rather than in stage order.
        .accessibilitySortPriority(Double(4 - entry.position))
    }

    private func spokenLabel(for entry: CompetitionEndAlertViewModel.PodiumEntry) -> String {
        let place = "\(CompetitionOverviewViewModel.ordinal(entry.position)) place"
        let name = entry.isCurrentUser ? "you" : entry.displayName
        guard let points = entry.points else { return "\(place), \(name)" }
        return "\(place), \(name), \(ScoringValueFormatter.format(points, unit: scoringUnit))"
    }

    @ViewBuilder
    private func pedestal(entry: CompetitionEndAlertViewModel.PodiumEntry,
                          highlighted: Bool,
                          medal: Color?) -> some View {
        let height: CGFloat = {
            switch entry.position {
            case 1: return 64
            case 2: return 44
            default: return 32
            }
        }()
        let shape = UnevenRoundedRectangle(topLeadingRadius: 10, topTrailingRadius: 10, style: .continuous)
        let numberColor: Color = highlighted ? .white : (medal ?? Color("InkMute"))

        ZStack {
            if highlighted {
                shape.fill(LinearGradient(colors: [Color("BrandDeep"), Color("BrandDeepHi")],
                                          startPoint: .top, endPoint: .bottom))
            } else if entry.position == 1 {
                // color-mix(gold 26%, surface-alt)
                shape.fill(Color("SurfaceAlt"))
                shape.fill(Color("Gold").opacity(0.26))
            } else {
                shape.fill(Color("SurfaceAlt"))
                shape.strokeBorder(Color("Border"), lineWidth: 1)
            }

            Text("\(entry.position)")
                .font(.system(size: 16, weight: .heavy))
                .monospacedDigit()
                .foregroundStyle(numberColor)
        }
        .frame(maxWidth: .infinity)
        .frame(height: height)
    }

    private func pointsText(_ points: Double?) -> String {
        guard let points else { return "—" }
        return ScoringValueFormatter.formatCompact(points, unit: scoringUnit)
    }
}

// MARK: - Shared "You finished" summary row

/// The brand-tinted "you" treatment summarizing the user's final placement, score, and the
/// outcome subline. Shared by the result sheet and the rendered share card.
struct CompetitionResultSummaryRow: View {
    let placement: Int?
    let title: String
    let subline: String
    let score: String
    let unitTag: String

    var body: some View {
        let medal = MedalPalette.color(for: placement)
        HStack(spacing: 11) {
            ZStack {
                if let medal {
                    Circle().fill(medal)
                } else {
                    Circle().fill(Color("SurfaceAlt"))
                    Circle().strokeBorder(Color("Border"), lineWidth: 1)
                }
                if let placement {
                    Text("\(placement)")
                        .font(.system(size: 13, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(medal != nil ? .white : Color("InkSoft"))
                }
            }
            .frame(width: 32, height: 32)

            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .fwfScaledFont(size: 14.5, weight: .bold)
                    .foregroundStyle(Color("Ink"))
                Text(subline)
                    .fwfScaledFont(size: 12)
                    .foregroundStyle(Color("InkSoft"))
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 8)

            VStack(alignment: .trailing, spacing: 0) {
                Text(score)
                    .fwfScaledFont(size: 19, weight: .heavy)
                    .monospacedDigit()
                    .foregroundStyle(Color("Brand"))
                Text(unitTag)
                    .tracking(0.9)
                    .fwfScaledFont(size: 9, weight: .semibold)
                    .foregroundStyle(Color("InkMute"))
            }
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 11)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color("BrandSoft"))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color("Brand"), lineWidth: 1.5)
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title). \(subline) Your score: \(score) \(unitTag.lowercased()).")
    }
}

// MARK: - Share card (rendered to an image)

/// A self-contained, fixed-size result card rasterized by `ImageRenderer` for the system share
/// sheet. Mirrors the sheet's visual language (brand-gradient cap on a win, podium, "you finished"
/// row) plus a wordmark footer, sized for social/message sharing.
struct CompetitionShareCardView: View {
    let outcome: CompetitionEndAlertViewModel.EndOutcome
    let competitionName: String
    let accent: String
    let entries: [CompetitionEndAlertViewModel.PodiumEntry]
    let scoringUnit: ScoringUnit
    let placement: Int?
    let youFinishedTitle: String
    let subline: String
    let score: String
    let unitTag: String

    private var won: Bool { outcome == .won }

    var body: some View {
        VStack(spacing: 0) {
            header
            VStack(spacing: 16) {
                CompetitionPodiumView(entries: entries, scoringUnit: scoringUnit)
                CompetitionResultSummaryRow(placement: placement,
                                            title: youFinishedTitle,
                                            subline: subline,
                                            score: score,
                                            unitTag: unitTag)
                Spacer(minLength: 0)
                footer
            }
            .padding(20)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(Color("Surface"))
        }
        .frame(width: 340, height: 460)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 7) {
                if won {
                    Image(systemName: "trophy.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white)
                }
                Text("Final results")
                    .font(.system(size: 10.5, weight: .semibold))
                    .tracking(1.05)
                    .textCase(.uppercase)
                    .foregroundStyle(won ? Color.white.opacity(0.82) : Color("InkSoft"))
            }

            (
                Text(competitionName + "\n")
                    .foregroundColor(won ? .white : Color("Ink"))
                + Text(accent)
                    .italic()
                    .foregroundColor(won ? Color.white.opacity(0.82) : Color("InkSoft"))
            )
            .font(.system(size: 24, weight: .regular, design: .serif))
            .tracking(-0.48)
            .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .background(headerBackground)
    }

    @ViewBuilder
    private var headerBackground: some View {
        if won {
            LinearGradient(colors: [Color("BrandDeepHi"), Color("BrandDeep")],
                           startPoint: .topLeading,
                           endPoint: .bottomTrailing)
        } else {
            Color("SurfaceAlt")
        }
    }

    private var footer: some View {
        HStack(spacing: 6) {
            Image(systemName: "figure.run.circle.fill")
                .font(.system(size: 16))
                .foregroundStyle(Color("Brand"))
            Text("Fit with Friends")
                .font(.system(size: 14, weight: .regular, design: .serif))
                .foregroundStyle(Color("InkMute"))
        }
        .frame(maxWidth: .infinity)
    }
}

struct CompetitionEndView_Previews: PreviewProvider {
    static var previews: some View {
        // Preview-friendly fake — uses the back-compat init.
        CompetitionEndView(
            viewModel: CompetitionEndAlertViewModel(
                competitionManager: MockCompetitionManager(),
                authenticationManager: MockAuthenticationManager()
            )
        )
    }
}
