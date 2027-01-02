//
//  PodiumView.swift
//  FitWithFriends
//
//  The top three on their steps, on the blue background of a result.
//

import SwiftUI

struct PodiumView: View {
    struct Size {
        /// Step heights for 1st, 2nd and 3rd.
        let steps: [CGFloat]
        /// Face sizes for 1st, 2nd and 3rd.
        let faces: [CGFloat]
        var nameSize: CGFloat = 15
        var scoreSize: CGFloat = 15

        /// In the results popup.
        static let large = Size(steps: [112, 82, 58], faces: [66, 54, 54])
        /// On a competition's own page.
        static let regular = Size(steps: [84, 64, 50], faces: [56, 46, 46])
    }

    let entries: [CompetitionResult.PodiumEntry]
    var size: Size = .large
    /// What to write under a face.
    var name: (CompetitionResult.PodiumEntry) -> String = { $0.racer.isYou ? "You" : $0.racer.shortName }

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// 2nd on the left, 1st in the middle, 3rd on the right.
    private var arranged: [CompetitionResult.PodiumEntry] {
        [2, 1, 3].compactMap { position in entries.first { $0.position == position } }
    }

    var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                list
            } else {
                HStack(alignment: .bottom, spacing: 8) {
                    ForEach(arranged) { step($0) }
                }
                // Two people, or one, don't need the whole width
                .frame(maxWidth: CGFloat(entries.count) * 124)
                .frame(maxWidth: .infinity)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spokenDescription)
    }

    private func step(_ entry: CompetitionResult.PodiumEntry) -> some View {
        // People who share a place stand equally high
        let index = min(max(entry.place, 1), 3) - 1
        let isFirst = entry.place == 1
        return VStack(spacing: 0) {
            FriendFace(entry.racer, size: size.faces[index], backdrop: .blue, ring: FWFPalette.medal(for: entry.place))
                .padding(3)
            Text(name(entry))
                .font(.system(size: size.nameSize, weight: entry.racer.isYou ? .bold : .semibold))
                .padding(.top, 6)
                .padding(.bottom, 8)
            VStack(spacing: 0) {
                Text("\(entry.place)")
                    .font(.system(size: isFirst ? size.scoreSize * 2 : size.scoreSize * 1.33, weight: .bold, design: .rounded))
                Text(entry.score)
                    .font(.system(size: size.scoreSize, weight: .semibold))
                    .monospacedDigit()
            }
            .foregroundStyle(isFirst ? FWFPalette.deepBlue : .white)
            .frame(maxWidth: .infinity)
            .frame(height: size.steps[index])
            .background(UnevenRoundedRectangle(topLeadingRadius: 14, topTrailingRadius: 14, style: .continuous)
                .fill(isFirst ? .white : Color(rgb: 0x0E163A, opacity: 0.36)))
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .frame(maxWidth: .infinity)
    }

    /// The same three as rows, for very large text.
    private var list: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(entries) { entry in
                HStack(spacing: 12) {
                    FWFMedal(place: entry.place)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(name(entry)).fwfFont(.body, weight: .semibold)
                        Text(entry.score).fwfFont(.body)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.bottom, 20)
    }

    private var spokenDescription: String {
        entries
            .map { "\(Standings.ordinal($0.place)), \(name($0)), \($0.score)" }
            .joined(separator: ". ")
    }
}

/// Three numbers beside each other, one under the other with very large text.
struct StatsRow: View {
    let texts: [StatText]

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 14) { stats(oneLine: true) }
        } else {
            HStack(alignment: .top, spacing: 12) { stats(oneLine: false) }
        }
    }

    private func stats(oneLine: Bool) -> some View {
        ForEach(texts, id: \.label) { text in
            FWFStat(value: text.value, label: oneLine ? text.label.replacingOccurrences(of: "\n", with: " ") : text.label)
        }
    }
}

extension StatsRow {
    /// Holds the space while the numbers load.
    static var placeholder: some View {
        StatsRow(texts: [StatText(value: "4 of 9", label: "days with all\nrings closed"),
                         StatText(value: "4 days", label: "longest\nMove streak"),
                         StatText(value: "421", label: "best day,\nSat, Dec 19")])
            .redacted(reason: .placeholder)
            .accessibilityHidden(true)
    }
}

#Preview {
    let results = [("You", "T", 4115.0), ("Alice", "Chen", 4060), ("Marcus", "Johnson", 3690)]
        .enumerated()
        .map { UserCompetitionPoints(userId: "user\($0)", firstName: $1.0, lastName: $1.1, total: $1.2) }
    let competition = CompetitionOverview(currentResults: results, competitionState: .archived)
    PodiumView(entries: CompetitionResult(competition: competition, userId: "user0").podiumEntries)
        .padding([.horizontal, .top], 20)
        .fwfBlueCard(FWFPalette.resultGradient)
        .padding(20)
}
