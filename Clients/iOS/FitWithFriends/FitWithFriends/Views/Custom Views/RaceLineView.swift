//
//  RaceLineView.swift
//  FitWithFriends
//
//  Everyone's score on one line, first place at the right end. Each friend's gap to the user is
//  under their name. Shared by the phone and the watch.
//

import SwiftUI

/// Where things go on the line. Kept apart from the views so it can be tested.
enum RaceLinePlacement {
    /// Moves points as little as possible so that neighbors are at least `gaps[i]` apart and all
    /// of them stay inside `bounds`. `positions` must be in order from left to right.
    static func spread(_ positions: [CGFloat], gaps: [CGFloat], in bounds: ClosedRange<CGFloat>) -> [CGFloat] {
        guard !positions.isEmpty else { return [] }
        precondition(gaps.count == positions.count - 1)

        // Not enough room for the gaps: shrink them all alike
        let room = bounds.upperBound - bounds.lowerBound
        let wanted = gaps.reduce(0, +)
        let scale = wanted > room && wanted > 0 ? room / wanted : 1

        // With each point's share of the gaps taken off, "far enough apart" becomes "in order"
        var offsets: [CGFloat] = [0]
        for gap in gaps { offsets.append(offsets[offsets.count - 1] + gap * scale) }

        // Points that are out of order settle on their average, which moves them the least
        var blocks: [(sum: CGFloat, count: Int)] = []
        for (position, offset) in zip(positions, offsets) {
            blocks.append((position - offset, 1))
            while blocks.count > 1 {
                let last = blocks[blocks.count - 1], previous = blocks[blocks.count - 2]
                guard previous.sum / CGFloat(previous.count) > last.sum / CGFloat(last.count) else { break }
                blocks.removeLast(2)
                blocks.append((previous.sum + last.sum, previous.count + last.count))
            }
        }

        let settled = blocks.flatMap { Array(repeating: $0.sum / CGFloat($0.count), count: $0.count) }
        let highest = max(bounds.lowerBound, bounds.upperBound - offsets[offsets.count - 1])
        return zip(settled, offsets).map { min(max($0, bounds.lowerBound), highest) + $1 }
    }

    /// Shortens labels that would push their neighbors' labels away from the faces they belong to.
    /// None gets narrower than `minimum`.
    static func limit(widths: [CGFloat], centers: [CGFloat], spacing: CGFloat, minimum: CGFloat, in bounds: ClosedRange<CGFloat>) -> [CGFloat] {
        widths.indices.map { index in
            let left = index > 0 ? centers[index - 1] + widths[index - 1] / 2 + spacing : bounds.lowerBound
            let right = index < widths.count - 1 ? centers[index + 1] - widths[index + 1] / 2 - spacing : bounds.upperBound
            return min(widths[index], max(minimum, right - left))
        }
    }

    /// Shortens the widest labels until they all fit in `total`. Labels that are already short keep their width.
    static func fit(widths: [CGFloat], into total: CGFloat) -> [CGFloat] {
        guard widths.reduce(0, +) > total, total > 0 else { return widths }

        var remaining = total
        var limit: CGFloat = 0
        let ascending = widths.sorted()
        for (index, width) in ascending.enumerated() {
            limit = remaining / CGFloat(ascending.count - index)
            if width > limit { break }
            remaining -= width
        }
        return widths.map { min($0, limit) }
    }
}

struct RaceLineStyle {
    var faceSize: CGFloat = 34
    var youSize: CGFloat = 40
    var dotSize: CGFloat = 8
    var separation: CGFloat = 5
    /// Names and gaps under the faces. Zero leaves one out.
    var nameSize: CGFloat = 13
    var gapSize: CGFloat = 14
    /// How far names may stick out past the ends of the line.
    var labelOverhang: CGFloat = 6
    var backdrop: FriendFace.Backdrop = .blue

    static let hero = RaceLineStyle()
    static let wideHero = RaceLineStyle(faceSize: 38, youSize: 48, nameSize: 15, gapSize: 16, labelOverhang: 8)

    var showsNames: Bool { nameSize > 0 }
    var showsLabels: Bool { showsNames || gapSize > 0 }

    func size(of marker: RaceLine.Marker) -> CGFloat { marker.isYou ? youSize : faceSize }
}

struct RaceLineView: View {
    let line: RaceLine
    var style: RaceLineStyle = .hero

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var faces: [RaceLine.Marker] { line.faces }

    var body: some View {
        RaceLineLayout(fractions: faces.map(\.fraction), sizes: faces.map { style.size(of: $0) }, style: style) {
            Capsule()
                .fill(style.backdrop == .blue ? Color.white.opacity(0.4) : Color.primary.opacity(0.13))
                .frame(height: 3)
                .raceLineRole(.track)

            ForEach(line.dots) { dot in
                Circle()
                    .fill(style.backdrop == .blue ? Color(rgb: 0xD5DCF3) : Color.secondary)
                    .frame(width: style.dotSize, height: style.dotSize)
                    .raceLineRole(.dot(fraction: dot.fraction))
            }

            ForEach(Array(faces.enumerated()), id: \.element.id) { index, marker in
                FriendFace(userId: marker.id,
                           colorIndex: marker.colorIndex,
                           initials: marker.initials,
                           isYou: marker.isYou,
                           size: style.size(of: marker),
                           backdrop: style.backdrop)
                    .raceLineRole(.face(index))
                    .zIndex(marker.isYou ? 1 : 0)
            }

            if style.showsLabels {
                ForEach(Array(faces.enumerated()), id: \.element.id) { index, marker in
                    label(for: marker).raceLineRole(.label(index))
                }
            }
        }
        // New scores slide the faces along the line
        .animation(reduceMotion ? nil : .spring(duration: 0.7, bounce: 0.2), value: line)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(line.spokenDescription)
    }

    private func label(for marker: RaceLine.Marker) -> some View {
        VStack(spacing: 1) {
            if style.showsNames {
                Text(marker.name)
                    .raceLineFont(size: style.nameSize, weight: marker.isYou ? .bold : .regular)
            }
            if let gap = marker.gap {
                Text(gap)
                    .raceLineFont(size: style.gapSize, weight: .bold, design: .rounded)
                    .monospacedDigit()
                    .minimumScaleFactor(0.6)
                    .contentTransition(.numericText())
            }
        }
        .lineLimit(1)
        .foregroundStyle(style.backdrop == .blue ? Color.white : Color.primary)
    }
}

/// Everyone who is in before the competition starts: level, with open places to fill.
struct RaceLineupView: View {
    struct Person: Identifiable, Equatable {
        let id: String
        let initials: String
        let name: String
        let isYou: Bool
        var colorIndex: Int?
    }

    let people: [Person]
    /// How many places to draw in all. Extra places are open.
    var places = 5
    var style: RaceLineStyle = .hero

    private var shown: [Person] {
        // The user is always shown
        guard people.count > places else { return people }
        let you = people.filter(\.isYou)
        return Array((you + people.filter { !$0.isYou }).prefix(places - 1))
    }

    private var hiddenCount: Int { people.count - shown.count }

    /// Without the user's initials their face says "You" already.
    private var showsNames: Bool { people.count > 1 || people.contains { $0.name != $0.initials } }

    private var slots: Int { min(places, max(people.count + 1, places)) }

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            ForEach(0..<slots, id: \.self) { index in
                VStack(spacing: 5) {
                    slot(index).frame(height: style.youSize)
                    if style.showsNames, showsNames {
                        Text(index < shown.count ? shown[index].name : " ")
                            .raceLineFont(size: style.nameSize, weight: index < shown.count && shown[index].isYou ? .bold : .regular)
                            .lineLimit(1)
                            .foregroundStyle(style.backdrop == .blue ? Color.white : Color.primary)
                    }
                }
                .frame(maxWidth: .infinity)
            }
        }
        .background(alignment: .top) {
            Capsule()
                .fill(style.backdrop == .blue ? Color.white.opacity(0.4) : Color.primary.opacity(0.13))
                .frame(height: 3)
                .padding(.horizontal, 8)
                .padding(.top, style.youSize / 2 - 1.5)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spokenDescription)
    }

    @ViewBuilder
    private func slot(_ index: Int) -> some View {
        if index < shown.count {
            let person = shown[index]
            FriendFace(userId: person.id, colorIndex: person.colorIndex, initials: person.initials, isYou: person.isYou,
                       size: person.isYou ? style.youSize : style.faceSize, backdrop: style.backdrop)
        } else if hiddenCount > 0, index == shown.count {
            Text(verbatim: "+\(hiddenCount)")
                .font(.system(size: style.faceSize * 0.37, weight: .bold, design: .rounded))
                .foregroundStyle(FWFPalette.deepBlue)
                .frame(width: style.faceSize, height: style.faceSize)
                .background(Circle().fill(Color(rgb: 0xD5DCF3)))
        } else {
            OpenPlace(size: style.faceSize, backdrop: style.backdrop)
        }
    }

    private var spokenDescription: String {
        guard people.count > 1 else { return String(localized: "Only you so far. There's room for friends.", comment: "Read aloud") }
        let names = shown.map(\.name) + (hiddenCount > 0 ? [String(localized: "\(hiddenCount) more", comment: "At the end of a list: 'Running, Cycling and 2 more'")] : [])
        return String(localized: "Everyone starts level: \(names.formatted(.list(type: .and))).", comment: "A list of names. Read aloud.")
    }
}

extension RaceLineupView {
    init(standings: Standings, places: Int = 5, style: RaceLineStyle = .hero) {
        let you = standings.racers.filter(\.isYou)
        let others = standings.racers.filter { !$0.isYou }
        self.init(people: (you + others).map { Person(id: $0.userId, initials: $0.initials, name: $0.shortListName, isYou: $0.isYou, colorIndex: $0.colorIndex) },
                  places: places,
                  style: style)
    }
}

// MARK: - Layout

private enum RaceLineRole {
    case track
    case dot(fraction: Double)
    case face(Int)
    case label(Int)
}

private struct RaceLineRoleKey: LayoutValueKey {
    static let defaultValue = RaceLineRole.track
}

private extension View {
    func raceLineRole(_ role: RaceLineRole) -> some View { layoutValue(key: RaceLineRoleKey.self, value: role) }

    func raceLineFont(size: CGFloat, weight: Font.Weight, design: Font.Design = .default) -> some View {
        modifier(RaceLineFont(size: size, weight: weight, design: design))
    }
}

/// Follows the text size setting up to a point. At the largest sizes the line gives way to words instead.
private struct RaceLineFont: ViewModifier {
    @ScaledMetric(relativeTo: .footnote) private var scale: CGFloat = 1
    let size: CGFloat
    let weight: Font.Weight
    let design: Font.Design

    func body(content: Content) -> some View {
        content.font(.system(size: size * min(scale, 1.25), weight: weight, design: design))
    }
}

private struct RaceLineLayout: Layout {
    let fractions: [Double]
    let sizes: [CGFloat]
    let style: RaceLineStyle

    private static let labelTop: CGFloat = 5
    private static let labelSpacing: CGFloat = 5
    /// Enough for a short name, or the start of a long one.
    private static let minimumLabelWidth: CGFloat = 52

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let labelHeight = subviews
            .filter { if case .label = $0[RaceLineRoleKey.self] { return true } else { return false } }
            .map { $0.sizeThatFits(.unspecified).height }
            .max() ?? 0
        return CGSize(width: proposal.replacingUnspecifiedDimensions(by: CGSize(width: 313, height: 0)).width,
                      height: style.youSize + (labelHeight > 0 ? Self.labelTop + labelHeight : 0))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let inset = style.youSize / 2
        let track = inset...max(inset, bounds.width - inset)
        let position = { (fraction: Double) in track.lowerBound + CGFloat(fraction) * (track.upperBound - track.lowerBound) }

        let faceGaps = zip(sizes, sizes.dropFirst()).map { ($0 + $1) / 2 + style.separation }
        let faceCenters = RaceLinePlacement.spread(fractions.map(position), gaps: faceGaps, in: track)

        let labels = subviews.compactMap { subview -> (Int, LayoutSubview)? in
            if case let .label(index) = subview[RaceLineRoleKey.self] { return (index, subview) }
            return nil
        }.sorted { $0.0 < $1.0 }.map(\.1)
        let labelArea = -style.labelOverhang...(bounds.width + style.labelOverhang)
        var labelWidths = labels.map { $0.sizeThatFits(.unspecified).width.rounded(.up) }
        if labelWidths.count == faceCenters.count {
            labelWidths = RaceLinePlacement.limit(widths: labelWidths, centers: faceCenters, spacing: Self.labelSpacing,
                                                  minimum: Self.minimumLabelWidth, in: labelArea)
        }
        labelWidths = RaceLinePlacement.fit(widths: labelWidths,
                                            into: labelArea.upperBound - labelArea.lowerBound - Self.labelSpacing * CGFloat(max(0, labels.count - 1)))
        let labelGaps = zip(labelWidths, labelWidths.dropFirst()).map { ($0 + $1) / 2 + Self.labelSpacing }
        var labelCenters: [CGFloat] = []
        if let first = labelWidths.first, let last = labelWidths.last, labels.count == faceCenters.count {
            let left = first / 2 - style.labelOverhang
            labelCenters = RaceLinePlacement.spread(faceCenters, gaps: labelGaps,
                                                    in: left...max(left, bounds.width + style.labelOverhang - last / 2))
        }

        let middle = bounds.minY + style.youSize / 2
        for subview in subviews {
            switch subview[RaceLineRoleKey.self] {
            case .track:
                subview.place(at: CGPoint(x: bounds.minX + track.lowerBound, y: middle), anchor: .leading,
                              proposal: ProposedViewSize(width: track.upperBound - track.lowerBound, height: 3))
            case let .dot(fraction):
                subview.place(at: CGPoint(x: bounds.minX + position(fraction), y: middle), anchor: .center, proposal: .unspecified)
            case let .face(index):
                guard index < faceCenters.count else { continue }
                subview.place(at: CGPoint(x: bounds.minX + faceCenters[index], y: middle), anchor: .center, proposal: .unspecified)
            case let .label(index):
                guard index < labelCenters.count else { continue }
                subview.place(at: CGPoint(x: bounds.minX + labelCenters[index], y: bounds.minY + style.youSize + Self.labelTop),
                              anchor: .top, proposal: ProposedViewSize(width: labelWidths[index], height: nil))
            }
        }
    }
}
