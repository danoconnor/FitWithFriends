//
//  CreateCompetitionView.swift
//  FitWithFriends
//
//  Created by Dan O'Connor on 11/29/21.
//
//  One page to start a competition: the card at the top is the name and the dates, and below it is
//  what counts. Once it's created, the page turns into the invite.
//

import SwiftUI

struct CreateCompetitionView: View {
    private let homepageSheetViewModel: HomepageSheetViewModel

    @StateObject private var viewModel: CreateCompetitionViewModel

    init(homepageSheetViewModel: HomepageSheetViewModel, objectGraph: IObjectGraph) {
        self.homepageSheetViewModel = homepageSheetViewModel
        _viewModel = StateObject(wrappedValue: CreateCompetitionViewModel(authenticationManager: objectGraph.authenticationManager,
                                                                          competitionManager: objectGraph.competitionManager,
                                                                          subscriptionManager: objectGraph.subscriptionManager,
                                                                          serverEnvironmentManager: objectGraph.serverEnvironmentManager))
    }

    private func close() {
        homepageSheetViewModel.updateState(sheet: .createCompetition, state: false)
    }

    var body: some View {
        Group {
            if let created = viewModel.created {
                InviteFriendsView(viewModel: viewModel, created: created, onClose: close)
                    .transition(.opacity)
            } else {
                CreateCompetitionForm(viewModel: viewModel, onClose: close)
            }
        }
        .animation(.default, value: viewModel.created != nil)
        .interactiveDismissDisabled(viewModel.isWorking)
    }
}

private struct CreateCompetitionForm: View {
    private enum DateField { case start, end }

    @ObservedObject var viewModel: CreateCompetitionViewModel
    let onClose: () -> Void

    @State private var openDate: DateField?
    @State private var showsExtraRules = false
    @State private var showsWorkoutTypes = false
    @FocusState private var isNaming: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var animation: Animation? { reduceMotion ? nil : .snappy(duration: 0.3) }

    var body: some View {
        FWFTaskSheet(title: "New competition", onClose: onClose) {
            nameCard
                .navigationDestination(isPresented: $showsExtraRules) { ExtraRulesView(viewModel: viewModel) }
                .navigationDestination(isPresented: $showsWorkoutTypes) { WorkoutTypesView(viewModel: viewModel) }
            if let openDate { calendarCard(openDate) }
            FWFSegments(options: CreateCompetitionViewModel.lengths,
                        selection: viewModel.selectedLength,
                        title: CompetitionDays.lengthText) { length in
                isNaming = false
                withAnimation(animation) { openDate = nil }
                viewModel.setLength(length)
            }

            FWFSectionHeader("What counts")
            whatCounts
            if viewModel.ruleKind == .rings { extraRulesRow }
        } footer: {
            footer
        }
        .scrollDismissesKeyboard(.interactively)
    }

    // MARK: - Name and dates

    private var nameCard: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("Name").fwfFont(.caption)
                Spacer()
                Image(systemName: "pencil")
                    .fwfScaledFont(size: 17, weight: .semibold)
            }
            .accessibilityHidden(true)
            TextField("Name",
                      text: $viewModel.typedName,
                      // The suggestion counts as the name until the user types another one
                      prompt: Text(viewModel.suggestedName).foregroundStyle(.white.opacity(isNaming ? 0.6 : 1)),
                      axis: .vertical)
                .fwfFont(.title)
                .lineLimit(1...3)
                .tint(.white)
                .focused($isNaming)
                .submitLabel(.done)
                .onChange(of: viewModel.typedName) { _, name in
                    // Return ends the editing instead of starting a new line
                    guard name.contains("\n") else { return }
                    viewModel.typedName = name.replacingOccurrences(of: "\n", with: "")
                    isNaming = false
                }
                .accessibilityLabel("Name")
                .accessibilityValue(viewModel.name)
                .accessibilityIdentifier("competitionNameField")

            FWFAdaptiveStack(spacing: 8) {
                dateTile("Starts", date: viewModel.startDate, field: .start)
                dateTile("Ends", date: viewModel.endDate, field: .end)
            }
            .padding(.top, 10)
        }
        .padding(20)
        .contentShape(Rectangle())
        .onTapGesture { isNaming = true }
        .fwfBlueCard()
    }

    private func dateTile(_ title: LocalizedStringResource, date: Date, field: DateField) -> some View {
        Button {
            isNaming = false
            withAnimation(animation) { openDate = openDate == field ? nil : field }
        } label: {
            VStack(alignment: .leading, spacing: 1) {
                Text(title).fwfFont(.caption)
                Text(date.fwfWeekdayMonthDay.startingWithCapital)
                    .fwfFont(.body, weight: .semibold)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .contentTransition(.numericText())
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.white.opacity(openDate == field ? 0.28 : 0.14)))
        }
        .buttonStyle(FWFPressableStyle())
        .accessibilityElement(children: .combine)
        .accessibilityHint("Shows a calendar")
        .accessibilityIdentifier(field == .start ? "startDateButton" : "endDateButton")
    }

    @ViewBuilder
    private func calendarCard(_ field: DateField) -> some View {
        Group {
            switch field {
            case .start:
                DatePicker("Starts",
                           selection: Binding(get: { viewModel.startDate }, set: { viewModel.setStart($0) }),
                           in: viewModel.startRange,
                           displayedComponents: .date)
            case .end:
                DatePicker("Ends",
                           selection: Binding(get: { viewModel.endDate }, set: { viewModel.setEnd($0) }),
                           in: viewModel.endRange,
                           displayedComponents: .date)
            }
        }
        .datePickerStyle(.graphical)
        .tint(Color("Brand"))
        .fwfCard(padding: 12)
        .id(field)
    }

    // MARK: - What counts

    private var whatCounts: some View {
        FWFGroup(dividerInset: 58) {
            VStack(alignment: .leading, spacing: 0) {
                kindRow(.rings, title: "Activity rings", subtitle: viewModel.ringsText)
                    .accessibilityIdentifier("scoringMode_Rings")
                if viewModel.ruleKind == .rings { ringChips.optionPadding() }
            }
            VStack(alignment: .leading, spacing: 0) {
                kindRow(.daily, title: "Steps or distance", subtitle: String(localized: "Your daily total", comment: "Under 'Steps or distance'"), needsPro: true)
                    .accessibilityIdentifier("scoringMode_Daily")
                if viewModel.ruleKind == .daily {
                    VStack(alignment: .leading, spacing: 12) {
                        FWFSegments(options: [DailyMetric.steps, .walkingRunningDistance],
                                    selection: viewModel.dailyMetric,
                                    title: { $0 == .steps ? String(localized: "Steps") : String(localized: "Distance") }) { viewModel.dailyMetric = $0 }
                        Text(ScoringRules.daily(metric: viewModel.dailyMetric).summary)
                            .fwfFont(.detail)
                            .foregroundStyle(Color("InkSoft"))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .optionPadding()
                }
            }
            VStack(alignment: .leading, spacing: 0) {
                kindRow(.workouts,
                        title: "Workouts",
                        subtitle: viewModel.ruleKind == .workouts
                            ? String(localized: "Only recorded workouts count")
                            : String(localized: "Minutes, calories or distance", comment: "What a competition can count in workouts"),
                        needsPro: true)
                    .accessibilityIdentifier("scoringMode_Workouts")
                if viewModel.ruleKind == .workouts { workoutOptions.optionPadding() }
            }
        }
    }

    private func kindRow(_ kind: ScoringRules.Kind, title: LocalizedStringResource, subtitle: String, needsPro: Bool = false) -> some View {
        let isSelected = viewModel.ruleKind == kind
        return Button {
            isNaming = false
            withAnimation(animation) {
                openDate = nil
                viewModel.ruleKind = kind
            }
        } label: {
            HStack(spacing: 13) {
                FWFChoiceMark(isOn: isSelected)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .fwfFont(.body, weight: .semibold)
                        .foregroundStyle(Color("Ink"))
                    Text(subtitle)
                        .fwfFont(.detail)
                        .foregroundStyle(Color("InkSoft"))
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                if needsPro && !viewModel.isUserPro { FWFProChip() }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 13)
            .contentShape(Rectangle())
        }
        .buttonStyle(FWFPressableStyle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var ringChips: some View {
        // Under each other when the names don't fit side by side, so none is cut off
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) { ringChipButtons }
            VStack(spacing: 8) { ringChipButtons }
        }
    }

    private var ringChipButtons: some View {
        ForEach(ScoringRing.allCases, id: \.self) { ring in
            RingChip(ring: ring, isOn: viewModel.includedRings.contains(ring)) { viewModel.toggle(ring) }
        }
    }

    private var workoutOptions: some View {
        VStack(alignment: .leading, spacing: 4) {
            FWFSegments(options: [WorkoutMetric.duration, .calories, .distance],
                        selection: viewModel.workoutMetric,
                        title: { metric in
                            switch metric {
                            case .duration: return String(localized: "Minutes")
                            case .calories: return String(localized: "Calories")
                            case .distance: return String(localized: "Distance")
                            }
                        }) { viewModel.workoutMetric = $0 }
            Button { showsWorkoutTypes = true } label: {
                FWFAdaptiveStack {
                    Text("Workouts that count")
                        .foregroundStyle(Color("Ink"))
                        .frame(maxWidth: .infinity, alignment: .leading)
                    HStack(spacing: 8) {
                        Text(viewModel.workoutTypesText).foregroundStyle(Color("InkSoft"))
                        FWFChevron()
                    }
                }
                .fwfFont(.body)
                .frame(minHeight: 48)
                .contentShape(Rectangle())
            }
            .buttonStyle(FWFPressableStyle())
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("workoutTypesPickerButton")
        }
    }

    private var extraRulesRow: some View {
        Button { showsExtraRules = true } label: {
            FWFRow(String(localized: "Extra rules"), subtitle: viewModel.extraRulesText, showsChevron: true) {
                EmptyView()
            } trailing: {
                if !viewModel.isUserPro { FWFProChip() }
            }
        }
        .buttonStyle(FWFPressableStyle())
        .fwfCard(padding: 0)
        .accessibilityIdentifier("extraRulesButton")
    }

    // MARK: - Button

    @ViewBuilder
    private var footer: some View {
        if let limit = viewModel.limit {
            FWFNotice(title: .verbatim(limit.title), message: .verbatim(limit.message), kind: .info)
                .accessibilityIdentifier("competitionLimitNotice")
        }
        if let errorMessage = viewModel.errorMessage {
            FWFNotice(title: .verbatim(errorMessage))
                .accessibilityIdentifier("createCompetitionError")
        }
        FWFButton(mainTitle, isBusy: viewModel.isWorking) {
            isNaming = false
            Task { await viewModel.performMainAction() }
        }
        .disabled(viewModel.mainAction == .unavailable)
        .accessibilityIdentifier(viewModel.mainAction == .create ? "createCompetitionSubmitButton" : "createCompetitionProUpgradeButton")
        if let proNote = viewModel.proNote {
            Text(proNote)
                .fwfFont(.caption)
                .foregroundStyle(Color("InkSoft"))
                .multilineTextAlignment(.center)
        }
    }

    private var mainTitle: LocalizedStringResource {
        switch viewModel.mainAction {
        case .create, .unavailable: return "Create and invite friends"
        case .startProAndCreate: return "Start Pro and create"
        case .goPro: return "Go Pro and run up to \(CompetitionLimit.proCount)"
        }
    }
}

/// A ring that counts, or doesn't.
private struct RingChip: View {
    let ring: ScoringRing
    let isOn: Bool
    let action: () -> Void

    @ScaledMetric(relativeTo: .body) private var markSize: CGFloat = 19

    var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                ZStack {
                    if isOn {
                        Circle().fill(ring.color)
                        Image(systemName: "checkmark")
                            .font(.system(size: markSize * 0.5, weight: .bold))
                            .foregroundStyle(FWFPalette.medalInk)
                    } else {
                        Circle().strokeBorder(Color("InkMute"), lineWidth: 1.5)
                    }
                }
                .frame(width: markSize, height: markSize)
                Text(ring.displayName)
                    .fwfFont(.detail, weight: .semibold)
                    .foregroundStyle(Color(isOn ? "Ink" : "InkSoft"))
                    .lineLimit(1)
                    .fixedSize()
            }
            .padding(.horizontal, 6)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(Capsule().fill(Color(isOn ? "BrandSoft" : "SurfaceAlt")))
        }
        .buttonStyle(FWFPressableStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(ring.displayName)
        .accessibilityAddTraits(isOn ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction(.default, action)
        .accessibilityIdentifier("ring_\(ring.displayName)")
    }
}

private extension View {
    /// Under a chosen row, inside the same card.
    func optionPadding() -> some View {
        padding(.horizontal, 20).padding(.bottom, 14)
    }
}

#Preview {
    CreateCompetitionView(homepageSheetViewModel: HomepageSheetViewModel(appProtocolHandler: MockAppProtocolHandler(),
                                                                         healthKitManager: MockHealthKitManager()),
                          objectGraph: MockObjectGraph())
}
