//
//  PersonView.swift
//  FitWithFriends
//
//  One person in a competition: where they stand, and how their days compare with yours.
//

import HealthKit
import SwiftUI

struct PersonView: View {
    @StateObject private var viewModel: PersonViewModel
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    init(competitionId: UUID, userId: String, objectGraph: IObjectGraph) {
        _viewModel = StateObject(wrappedValue: PersonViewModel(competitionManager: objectGraph.competitionManager,
                                                               loggedInUserId: objectGraph.authenticationManager.loggedInUserId,
                                                               competitionId: competitionId,
                                                               userId: userId))
    }

    var body: some View {
        FWFPage {
            if let racer = viewModel.racer {
                header(racer)
                switch viewModel.loadState {
                case .loading:
                    ProgressView()
                        .frame(maxWidth: .infinity)
                        .padding(.top, 60)
                        .accessibilityLabel("Loading")
                case .failed:
                    failedCard
                case .loaded:
                    numbersCard(racer)
                    FWFSectionHeader("Day by day")
                    dayList
                }
            }
        }
        .refreshable { await viewModel.load() }
        .task { await viewModel.load() }
    }

    private func header(_ racer: Racer) -> some View {
        FWFAdaptiveStack(spacing: 14) {
            FriendFace(racer, size: 60)
            FWFPageTitle(title: .verbatim(racer.fullName), subtitle: viewModel.placeText)
                .accessibilityIdentifier("personScreen")
        }
    }

    private var failedCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Can't load these days")
                .fwfFont(.name)
                .foregroundStyle(Color("Ink"))
            Text("Check your connection and try again.")
                .fwfFont(.detail)
                .foregroundStyle(Color("InkSoft"))
            FWFButton("Try again") { Task { await viewModel.load() } }
        }
        .fwfCard()
    }

    private func numbersCard(_ racer: Racer) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            StatsRow(texts: viewModel.statTexts)
            // The same numbers are in the list below, so very large text skips the chart
            if !dynamicTypeSize.isAccessibilitySize, !viewModel.days.isEmpty {
                FWFDivider()
                DayChart(days: viewModel.days.reversed(),
                         name: racer.shortListName,
                         color: racer.isYou ? FWFPalette.you : FWFPalette.friend(racer.colorIndex),
                         unit: viewModel.unit)
            }
        }
        .fwfCard()
    }

    private var dayList: some View {
        LazyVStack(spacing: 0) {
            ForEach(Array(viewModel.days.enumerated()), id: \.element.id) { index, day in
                if index > 0 { FWFDivider(inset: 76) }
                DayRow(day: day,
                       detail: viewModel.detail(for: day),
                       isBestDay: viewModel.bestDay == day.date,
                       showsRings: viewModel.competition?.scoringRules.kind == .rings,
                       unit: viewModel.unit)
            }
        }
        .fwfCard(padding: 0)
    }
}

private struct DayRow: View {
    let day: PersonViewModel.Day
    let detail: String?
    let isBestDay: Bool
    let showsRings: Bool
    let unit: ScoringUnit

    private var title: String {
        Calendar.current.isDateInToday(day.date) ? String(localized: "Today") : day.date.fwfWeekdayMonthDay.startingWithCapital
    }

    var body: some View {
        FWFAdaptiveStack(spacing: 14) {
            if showsRings {
                Group {
                    if let summary = day.summary {
                        ActivityRingView(activitySummary: summary.hkActivitySummary)
                    } else {
                        Circle().fill(Color("SurfaceAlt"))
                    }
                }
                .frame(width: 42, height: 42)
                .accessibilityHidden(true)
            } else {
                FWFIconTile(icon: "calendar", size: 42, isCircle: true)
            }
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 8) {
                    Text(title).fwfFont(.body, weight: .semibold)
                    if isBestDay { FWFProChip(text: "Best day") }
                }
                if let detail {
                    Text(detail)
                        .fwfFont(.detail)
                        .monospacedDigit()
                        .foregroundStyle(Color("InkSoft"))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(ScoringValueFormatter.formatCompact(day.score, unit: unit))
                .fwfFont(.heading)
                .monospacedDigit()
        }
        .foregroundStyle(Color("Ink"))
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
        .frame(minHeight: 62)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("dayRow")
    }
}

/// Two bars a day: this person's and the user's.
private struct DayChart: View {
    /// The oldest first.
    let days: [PersonViewModel.Day]
    let name: String
    let color: Color
    let unit: ScoringUnit

    private static let barHeight: CGFloat = 108
    /// More days than this scroll sideways, starting at the latest.
    private static let daysInView = 7

    private var comparesWithYou: Bool { days.contains { $0.yourScore != nil } }

    private var highest: Double {
        max(days.flatMap { [$0.score, $0.yourScore ?? 0] }.max() ?? 0, 1)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 14) {
                legend(name, color: color)
                if comparesWithYou { legend(Racer.you, color: FWFPalette.you) }
                Text("\(ScoringValueFormatter.longUnitName(unit)) each day", comment: "What a chart shows: 'points each day'")
                    .foregroundStyle(Color("InkSoft"))
            }
            .fwfFont(.caption)
            .lineLimit(1)
            .minimumScaleFactor(0.8)

            if days.count > Self.daysInView {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .bottom, spacing: 0) {
                        ForEach(days) { column($0).frame(width: 46) }
                    }
                }
                .defaultScrollAnchor(.trailing)
            } else {
                HStack(alignment: .bottom, spacing: 0) {
                    ForEach(days) { column($0).frame(maxWidth: 64) }
                }
                .frame(maxWidth: .infinity)
            }
        }
        // The list under the chart has the same numbers, in order
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spokenDescription)
    }

    private func legend(_ text: String, color: Color) -> some View {
        HStack(spacing: 6) {
            RoundedRectangle(cornerRadius: 3).fill(color).frame(width: 11, height: 11)
            Text(text).fontWeight(.semibold).foregroundStyle(Color("Ink"))
        }
    }

    private func column(_ day: PersonViewModel.Day) -> some View {
        let isToday = Calendar.current.isDateInToday(day.date)
        return VStack(spacing: 5) {
            Text(shortScore(day.score))
                .fwfFont(.caption, weight: .semibold)
                .monospacedDigit()
            HStack(alignment: .bottom, spacing: 3) {
                bar(day.score, color: color)
                if let yourScore = day.yourScore { bar(yourScore, color: FWFPalette.you) }
            }
            ZStack {
                // Keeps the line's height when a long "Today" shrinks to fit, so that every day's bars start at the same level
                Text(verbatim: " ").fwfFont(.caption)
                Text(isToday ? String(localized: "Today") : day.date.formatted(.dateTime.weekday(.abbreviated)).startingWithCapital)
                    .fwfFont(.caption, weight: isToday ? .bold : .regular)
                    .foregroundStyle(isToday ? Color("Ink") : Color("InkSoft"))
            }
        }
        .foregroundStyle(Color("Ink"))
        .lineLimit(1)
        .minimumScaleFactor(0.6)
    }

    private func bar(_ score: Double, color: Color) -> some View {
        UnevenRoundedRectangle(topLeadingRadius: 5, bottomLeadingRadius: 2, bottomTrailingRadius: 2, topTrailingRadius: 5, style: .continuous)
            .fill(color)
            .frame(width: comparesWithYou ? 16 : 24, height: max(3, Self.barHeight * score / highest))
    }

    private func shortScore(_ score: Double) -> String {
        ScoringValueFormatter.shortNumber(ScoringValueFormatter.displayValue(score, unit: unit), unit: unit)
    }

    private var spokenDescription: String {
        guard comparesWithYou else { return String(localized: "A chart of your days.", comment: "Read aloud") }
        let ahead = days.filter { $0.score > ($0.yourScore ?? 0) }.count
        return String(localized: "\(name) scored more than you on \(ahead) of \(days.count) days.", comment: "A name, a number of days and the number of days in all. Read aloud.")
    }
}

private extension DailySummary {
    var hkActivitySummary: HKActivitySummary {
        ActivitySummaryDTO(date: day,
                           activeEnergyBurned: caloriesBurned,
                           activeEnergyBurnedGoal: caloriesGoal,
                           appleExerciseTime: exerciseTime,
                           appleExerciseTimeGoal: exerciseTimeGoal,
                           appleStandHours: standTime,
                           appleStandHoursGoal: standTimeGoal).hkActivitySummary
    }
}
