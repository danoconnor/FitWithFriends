//
//  RaceLine.swift
//  FitWithFriends
//
//  What goes on the race line: everyone's score from last to first, with faces for the people
//  who matter and a dot for everyone else. Shared by the phone and the watch.
//

import Foundation

struct RaceLine: Equatable {
    enum Detail: Equatable {
        /// Everyone's face, name and gap. In a big group only the people around the user and first place.
        case full
        /// The user, the next person up and first place. For the leader, whoever is second.
        case rivals
        /// The top of the standings, for someone who isn't in the competition.
        case leaders(Int)
    }

    struct Marker: Identifiable, Equatable {
        let id: String
        let initials: String
        let name: String
        /// The gap to the user, like "+145". Nil for the user, and when there is nothing to compare.
        let gap: String?
        /// Where the score sits between last place (0) and first place (1).
        let fraction: Double
        let isYou: Bool
        let isFace: Bool
        let colorIndex: Int
    }

    /// From this many people on, the line shows dots and only the faces that matter.
    static let bigGroupSize = 8

    /// Last place first. Everyone on the line, dots included.
    let markers: [Marker]
    /// The whole line in one sentence, for VoiceOver.
    let spokenDescription: String

    var faces: [Marker] { markers.filter(\.isFace) }
    var dots: [Marker] { markers.filter { !$0.isFace } }

    init(standings: Standings, detail: Detail = .full) {
        let faceIds = Self.faceIds(standings: standings, detail: detail)
        let scores = standings.racers.map(\.score)
        let lowest = scores.min() ?? 0
        let spread = (scores.max() ?? 0) - lowest

        markers = standings.racers.reversed().map { racer in
            let isFace = faceIds.contains(racer.userId)
            return Marker(id: racer.userId,
                          initials: racer.initials,
                          name: racer.shortListName,
                          gap: isFace && standings.hasScores ? standings.gap(to: racer)?.signedAmount : nil,
                          // Before anybody scores, everyone is at the start. Later, level scores share first place.
                          fraction: spread > 0 ? (racer.score - lowest) / spread : (standings.hasScores ? 1 : 0),
                          isYou: racer.isYou,
                          isFace: isFace,
                          colorIndex: racer.colorIndex)
        }
        spokenDescription = Self.spokenDescription(standings: standings, faceIds: faceIds)
    }

    private static func faceIds(standings: Standings, detail: Detail) -> Set<String> {
        switch detail {
        case let .leaders(count):
            return Set(standings.racers.prefix(count).map(\.userId))
        case .rivals:
            return Set([standings.you, standings.headlineGap?.racer, standings.leader].compactMap { $0?.userId })
        case .full:
            guard standings.count >= bigGroupSize else { return Set(standings.racers.map(\.userId)) }
            guard let you = standings.you, let index = standings.racers.firstIndex(of: you) else {
                return Set(standings.racers.prefix(3).map(\.userId))
            }

            var people = [you, standings.racers[0]]
            if index > 0 { people.append(standings.racers[index - 1]) }
            if index + 1 < standings.count { people.append(standings.racers[index + 1]) }
            return Set(people.map(\.userId))
        }
    }

    private static func spokenDescription(standings: Standings, faceIds: Set<String>) -> String {
        guard let you = standings.you else {
            let names = standings.racers.filter { faceIds.contains($0.userId) }.map(\.shortName)
            return String(localized: "\(standings.count) people. In front: \(names.formatted(.list(type: .and))).", comment: "The second value is a list of names. Read aloud.")
        }
        guard standings.hasScores else {
            return String(localized: "\(standings.count) people, all level. Nobody has scored yet.", comment: "Read aloud")
        }

        let ordinal = Standings.ordinal(you.place)
        let place = you.isTied
            ? String(localized: "You're tied for \(ordinal) of \(standings.count)", comment: "'You're tied for 3rd of 5'. Read aloud.")
            : String(localized: "You're \(ordinal) of \(standings.count)", comment: "'You're 3rd of 5'. Read aloud.")
        let gaps = standings.racers
            .filter { faceIds.contains($0.userId) }
            .compactMap { standings.gap(to: $0)?.title }
            .map(\.inMidSentence)
        return gaps.isEmpty ? "\(place)." : "\(place), \(gaps.formatted(.list(type: .and)))."
    }
}
