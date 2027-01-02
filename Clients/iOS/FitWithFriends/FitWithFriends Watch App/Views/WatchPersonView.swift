//
//  WatchPersonView.swift
//  FitWithFriends Watch App
//
//  One person's day so far, and the days before it.
//

import HealthKit
import SwiftUI
#if os(watchOS)
import WatchKit
#endif

struct WatchPersonView: View {
    @StateObject private var viewModel: PersonViewModel
    private let racer: Racer

    init(competitionId: UUID, racer: Racer, currentUserId: String?, competitionManager: ICompetitionManager) {
        self.racer = racer
        _viewModel = StateObject(wrappedValue: PersonViewModel(competitionManager: competitionManager,
                                                               loggedInUserId: currentUserId,
                                                               competitionId: competitionId,
                                                               userId: racer.userId,
                                                               comparesWithYou: false))
    }

    /// Nil before the competition starts and after it ends.
    private var today: PersonViewModel.Day? { viewModel.days.first { Calendar.current.isDateInToday($0.date) } }

    var body: some View {
        Group {
            switch viewModel.loadState {
            case .loading:
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            case .failed:
                ScrollView {
                    VStack(spacing: 10) {
                        Text("Can't load these days. Check your connection, then try again.")
                            .watchFont(16)
                            .multilineTextAlignment(.center)
                        Button("Try again") { Task { await viewModel.load() } }
                    }
                }
            case .loaded:
                days
            }
        }
        .watchTitle(racer.isYou
            ? (today == nil ? String(localized: "Your days") : String(localized: "Your day"))
            : racer.shortName)
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("watchPersonView")
        .task { await viewModel.load() }
    }

    private var days: some View {
        List {
            VStack(alignment: .leading, spacing: 8) {
                if let today {
                    if let summary = today.summary, viewModel.competition?.scoringRules.kind == .rings { rings(summary) }
                    score("+\(ScoringValueFormatter.formatCompact(today.score, unit: viewModel.unit))", label: todayLabel)
                } else {
                    score(ScoringValueFormatter.formatCompact(racer.score, unit: viewModel.unit), label: ScoringValueFormatter.longUnitName(viewModel.unit))
                }
            }
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets(top: 0, leading: 6, bottom: 4, trailing: 4))

            ForEach(viewModel.days.filter { $0.date != today?.date }) { day in
                HStack {
                    Text(name(of: day.date)).watchFont(16, weight: .medium)
                    Spacer(minLength: 4)
                    Text(ScoringValueFormatter.formatCompact(day.score, unit: viewModel.unit))
                        .watchFont(16, weight: .bold, design: .rounded)
                        .monospacedDigit()
                }
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .accessibilityElement(children: .combine)
                .listRowBackground(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(WatchPalette.row))
            }
        }
    }

    /// Points need no unit beside them: "+267 today", but "+6,240 steps today".
    private var todayLabel: String {
        viewModel.unit == .points
            ? String(localized: "today", comment: "Under today's number of steps")
            : String(localized: "\(ScoringValueFormatter.unitName(viewModel.unit)) today", comment: "A unit, beside today's score: 'steps today'")
    }

    private func score(_ value: String, label: String) -> some View {
        let amount = Text(value).monospacedDigit()
        return ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                amount.watchFont(30, weight: .bold, design: .rounded)
                Text(label).watchFont(16, weight: .medium)
            }
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                amount.watchFont(25, weight: .bold, design: .rounded)
                Text(label).watchFont(13, weight: .medium)
            }
            // "pas aujourd’hui" on a small watch
            VStack(alignment: .leading, spacing: 0) {
                amount.watchFont(30, weight: .bold, design: .rounded)
                Text(label).watchFont(16, weight: .medium)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .accessibilityElement(children: .combine)
    }

    /// "Yesterday", "Sunday" for the last week, then "Dec 13"
    private func name(of date: Date) -> String {
        let calendar = Calendar.current
        if calendar.isDateInYesterday(date) { return String(localized: "Yesterday") }
        let daysAgo = calendar.dateComponents([.day], from: date, to: calendar.startOfDay(for: Date())).day ?? 0
        return (daysAgo < 7 ? date.formatted(.dateTime.weekday(.wide)) : date.fwfMonthDay).startingWithCapital
    }

    private func rings(_ summary: DailySummary) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                WatchRings(summary: summary).frame(width: 84, height: 84)
                ringNumbers(summary).fixedSize()
            }
            HStack(spacing: 8) {
                WatchRings(summary: summary).frame(width: 64, height: 64)
                ringNumbers(summary)
            }
            // Very large text goes under the rings
            VStack(alignment: .leading, spacing: 8) {
                WatchRings(summary: summary).frame(width: 84, height: 84)
                ringNumbers(summary)
            }
        }
    }

    private func ringNumbers(_ summary: DailySummary) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            ringNumber(FWFPalette.moveRing, ScoringRing.calories.displayName, summary.caloriesBurned, summary.caloriesGoal)
            ringNumber(FWFPalette.exerciseRing, ScoringRing.exercise.displayName, summary.exerciseTime, summary.exerciseTimeGoal)
            ringNumber(FWFPalette.standRing, ScoringRing.stand.displayName, summary.standTime, summary.standTimeGoal)
        }
    }

    private func ringNumber(_ color: Color, _ name: String, _ value: UInt, _ goal: UInt) -> some View {
        let goalText = String(localized: "of \(goal.formatted())", comment: "A goal, after an amount: 'of 500'")
        return HStack(spacing: 6) {
            Circle().fill(color).frame(width: 8, height: 8)
            (Text(value.formatted()).fontWeight(.bold) + Text(verbatim: " \(goalText)").foregroundStyle(WatchPalette.secondaryText))
                .watchFont(15)
                .monospacedDigit()
                .lineLimit(1)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(name), \(value.formatted()) \(goalText)"))
    }
}

/// The system's own activity rings.
struct WatchRings: View {
    let summary: DailySummary

    private var activitySummary: HKActivitySummary {
        let activity = HKActivitySummary()
        activity.activeEnergyBurned = HKQuantity(unit: .kilocalorie(), doubleValue: Double(summary.caloriesBurned))
        activity.activeEnergyBurnedGoal = HKQuantity(unit: .kilocalorie(), doubleValue: Double(summary.caloriesGoal))
        activity.appleExerciseTime = HKQuantity(unit: .minute(), doubleValue: Double(summary.exerciseTime))
        activity.appleExerciseTimeGoal = HKQuantity(unit: .minute(), doubleValue: Double(summary.exerciseTimeGoal))
        activity.appleStandHours = HKQuantity(unit: .count(), doubleValue: Double(summary.standTime))
        activity.appleStandHoursGoal = HKQuantity(unit: .count(), doubleValue: Double(summary.standTimeGoal))
        return activity
    }

    var body: some View {
        #if os(watchOS)
        SystemRings(activitySummary: activitySummary).accessibilityHidden(true)
        #else
        ActivityRingView(activitySummary: activitySummary).accessibilityHidden(true)
        #endif
    }
}

#if os(watchOS)
private struct SystemRings: WKInterfaceObjectRepresentable {
    let activitySummary: HKActivitySummary

    func makeWKInterfaceObject(context: Context) -> WKInterfaceActivityRing { WKInterfaceActivityRing() }

    func updateWKInterfaceObject(_ rings: WKInterfaceActivityRing, context: Context) {
        rings.setActivitySummary(activitySummary, animated: false)
    }
}
#endif
