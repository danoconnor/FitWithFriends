//
//  CompetitionCardView.swift
//  FitWithFriends Watch App
//
//  One competition on a page of its own: the user's place, the race and what's between them and
//  the next person.
//

import SwiftUI

struct CompetitionCardView: View {
    let summary: WatchCompetitionSummary
    /// When the scores were loaded, if they can't be updated right now.
    var staleTime: String?

    /// The sizes that depend on how large the watch is.
    struct Metrics {
        let name: CGFloat
        let place: CGFloat
        let headline: CGFloat
        let detail: CGFloat
        let spacing: CGFloat
        let line: RaceLineStyle
        let podium: WatchPodium.Size
        var hasShortText = false

        static let regular = Metrics(name: 18, place: 54, headline: 34, detail: 15, spacing: 6, line: .watch, podium: .regular)
        static let compact = Metrics(name: 16, place: 40, headline: 27, detail: 14, spacing: 3, line: .smallWatch, podium: .compact)
        /// The smallest watches.
        static let tight = Metrics(name: 15, place: 32, headline: 24, detail: 13, spacing: 1, line: .smallWatch, podium: .compact, hasShortText: true)
    }

    /// Small enough for "Commence aujourd’hui" on a 40 mm watch.
    private static let headlineScale: CGFloat = 0.4

    var body: some View {
        ViewThatFits(in: .vertical) {
            page(.regular)
            page(.compact)
            page(.tight)
            ScrollView { page(.compact) }
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .accessibilityIdentifier("competitionCard_\(summary.competition.competitionName)")
    }

    @ViewBuilder
    private func page(_ metrics: Metrics) -> some View {
        if summary.stage == .final {
            finalPage(metrics)
        } else {
            racePage(metrics)
        }
    }

    // MARK: - Before and during

    private func racePage(_ metrics: Metrics) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            name(metrics)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(summary.headline)
                    .watchFont(isPlace ? metrics.place : metrics.headline, weight: .bold, design: .rounded)
                    .monospacedDigit()
                    .contentTransition(.numericText())
                if let detail = summary.headlineDetail {
                    Text(detail).watchFont(17, weight: .medium)
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(Self.headlineScale)

            Group {
                if summary.stage == .upcoming {
                    RaceLineupView(standings: summary.standings, style: metrics.line)
                } else if let line = summary.line {
                    RaceLineView(line: line, style: metrics.line)
                }
            }
            .padding(.top, metrics.spacing)
            .padding(.bottom, metrics.spacing + 2)

            VStack(alignment: .leading, spacing: 1) {
                let details = metrics.hasShortText ? summary.shortDetails(withStaleScores: staleTime != nil) : summary.details
                ForEach(Array(details.enumerated()), id: \.offset) { index, text in
                    Text(text)
                        .watchFont(index == 0 ? metrics.detail + 2 : metrics.detail, weight: index == 0 ? .bold : .regular)
                        .monospacedDigit()
                        // The first line starts out larger
                        .minimumScaleFactor(index == 0 ? 0.65 : 0.75)
                }
                if let staleTime {
                    HStack(spacing: 5) {
                        Image(systemName: "wifi.slash")
                        Text("Scores from \(staleTime)")
                    }
                    .watchFont(metrics.detail)
                    .foregroundStyle(WatchPalette.warning)
                    .accessibilityElement(children: .combine)
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.75)
        }
        // The dots for the other pages are at the right
        .padding(.leading, 10)
        .padding(.trailing, 14)
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    private var isPlace: Bool { summary.headlineDetail != nil }

    private func name(_ metrics: Metrics) -> some View {
        Text(summary.competition.competitionName)
            .watchFont(metrics.name, weight: .bold, design: .rounded)
            .lineLimit(1)
            .minimumScaleFactor(0.85)
    }

    // MARK: - How it ended

    private func finalPage(_ metrics: Metrics) -> some View {
        VStack(spacing: 0) {
            name(metrics)
            Text(summary.headline)
                .watchFont(metrics.headline + 4, weight: .bold, design: .rounded)
                .lineLimit(1)
                .minimumScaleFactor(Self.headlineScale)
            ForEach(summary.details, id: \.self) { text in
                Text(text)
                    .watchFont(metrics.detail + 1, weight: .semibold)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            if summary.standings.hasScores {
                Spacer(minLength: 6)
                WatchPodium(entries: summary.result.podiumEntries, size: metrics.podium)
            }
        }
        .padding(.horizontal, 14)
        .frame(maxWidth: .infinity)
        .background {
            if summary.result.won { ConfettiPattern(keepsCenterFree: true).padding(.horizontal, -6) }
        }
    }
}

/// The top three, without their scores: those are in the standings.
struct WatchPodium: View {
    struct Size {
        /// Step heights for 1st, 2nd and 3rd.
        let steps: [CGFloat]
        /// Face sizes for 1st, 2nd and 3rd.
        let faces: [CGFloat]

        static let regular = Size(steps: [58, 42, 30], faces: [38, 30, 30])
        static let compact = Size(steps: [40, 28, 20], faces: [30, 24, 24])
    }

    let entries: [CompetitionResult.PodiumEntry]
    var size: Size = .regular

    var body: some View {
        HStack(alignment: .bottom, spacing: 3) {
            // 2nd on the left, 1st in the middle, 3rd on the right
            ForEach([2, 1, 3].compactMap { position in entries.first { $0.position == position } }) { entry in
                // People who share a place stand equally high
                let index = min(max(entry.place, 1), 3) - 1
                VStack(spacing: 6) {
                    FriendFace(entry.racer, size: size.faces[index], backdrop: .blue, ring: FWFPalette.medal(for: entry.place))
                    Text(verbatim: "\(entry.place)")
                        .font(.system(size: 18, weight: .bold, design: .rounded))
                        .foregroundStyle(entry.place == 1 ? FWFPalette.deepBlue : .white)
                        .frame(maxWidth: .infinity)
                        .frame(height: size.steps[index])
                        .background(UnevenRoundedRectangle(topLeadingRadius: 10, topTrailingRadius: 10, style: .continuous)
                            .fill(entry.place == 1 ? Color.white : Color(rgb: 0x0E163A, opacity: 0.36)))
                }
                .frame(maxWidth: 56)
            }
        }
        // The steps stand on the bottom of the screen
        .ignoresSafeArea(edges: .bottom)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(entries.map { "\(Standings.ordinal($0.place)), \($0.racer.shortListName)" }.joined(separator: ". "))
    }
}

extension RaceLineStyle {
    /// Gaps without names, which don't fit: the text under the line says who's next.
    static let watch = RaceLineStyle(faceSize: 28, youSize: 36, dotSize: 8, separation: 4, nameSize: 0, gapSize: 13, labelOverhang: 8)
    static let smallWatch = RaceLineStyle(faceSize: 23, youSize: 29, dotSize: 7, separation: 4, nameSize: 0, gapSize: 12, labelOverhang: 8)
}
