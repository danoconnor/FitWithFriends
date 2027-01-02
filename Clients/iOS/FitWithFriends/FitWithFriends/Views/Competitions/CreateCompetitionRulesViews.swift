//
//  CreateCompetitionRulesViews.swift
//  FitWithFriends
//
//  The two pages that open from the new competition form: extra rules, and which workouts count.
//

import SwiftUI

struct ExtraRulesView: View {
    @ObservedObject var viewModel: CreateCompetitionViewModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        FWFPage(barTitle: "Extra rules") {
            goalFloorCard
            dailyLimitCard
        } footer: {
            FWFButton("Use these rules") { dismiss() }
                .accessibilityIdentifier("useRulesButton")
        }
        .animation(reduceMotion ? nil : .snappy(duration: 0.3), value: viewModel.hasGoalFloor)
        .animation(reduceMotion ? nil : .snappy(duration: 0.3), value: viewModel.hasDailyLimit)
    }

    private func toggle(_ title: LocalizedStringResource, detail: LocalizedStringResource, isOn: Binding<Bool>) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Toggle(isOn: isOn) {
                Text(title)
                    .fwfFont(.heading)
                    .foregroundStyle(Color("Ink"))
            }
            .tint(FWFPalette.you)
            Text(detail)
                .fwfFont(.detail)
                .foregroundStyle(Color("InkSoft"))
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var goalFloorCard: some View {
        VStack(alignment: .leading, spacing: 18) {
            toggle("Goal floor",
                   detail: "Nobody wins with an easy goal. Goals under the floor are scored as if they were the floor.",
                   isOn: $viewModel.hasGoalFloor)
                .accessibilityIdentifier("goalFloorToggle")
            if viewModel.hasGoalFloor {
                if viewModel.includedRings.contains(.calories) {
                    slider(.calories, value: $viewModel.moveFloor, in: CreateCompetitionViewModel.moveFloorRange, step: 10)
                }
                if viewModel.includedRings.contains(.exercise) {
                    slider(.exercise, value: $viewModel.exerciseFloor, in: CreateCompetitionViewModel.exerciseFloorRange, step: 5)
                }
                if viewModel.includedRings.contains(.stand) {
                    slider(.stand, value: $viewModel.standFloor, in: CreateCompetitionViewModel.standFloorRange, step: 1)
                }
            }
        }
        .fwfCard()
    }

    private func slider(_ ring: ScoringRing, value: Binding<Double>, in range: ClosedRange<Double>, step: Double) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(ring.displayName)
                Spacer(minLength: 8)
                Text(ring.text(for: Int(value.wrappedValue)))
                    .fontWeight(.semibold)
                    .monospacedDigit()
            }
            .fwfFont(.body)
            .foregroundStyle(Color("Ink"))
            .accessibilityHidden(true)
            Slider(value: value, in: range, step: step) { Text("\(ring.displayName) floor", comment: "The lowest goal for a ring: 'Move floor'. Read aloud.") }
                .tint(FWFPalette.you)
                .accessibilityValue(ring.text(for: Int(value.wrappedValue)))
                .accessibilityIdentifier("floorSlider_\(ring.rawValue)")
        }
    }

    private var dailyLimitCard: some View {
        VStack(alignment: .leading, spacing: 18) {
            toggle("Daily limit", detail: "Stops one huge day from deciding it.", isOn: $viewModel.hasDailyLimit)
                .accessibilityIdentifier("dailyLimitToggle")
            if viewModel.hasDailyLimit {
                HStack {
                    stepButton("minus", isEnabled: viewModel.canLowerDailyLimit) { viewModel.changeDailyLimit(by: -1) }
                    Spacer(minLength: 8)
                    VStack(spacing: 0) {
                        Text(viewModel.dailyLimit.formatted())
                            .fwfFont(.title)
                            .monospacedDigit()
                            .contentTransition(.numericText())
                            .foregroundStyle(Color("Ink"))
                        Text("points a day", comment: "Under a number")
                            .fwfFont(.caption)
                            .foregroundStyle(Color("InkSoft"))
                    }
                    Spacer(minLength: 8)
                    stepButton("plus", isEnabled: viewModel.canRaiseDailyLimit) { viewModel.changeDailyLimit(by: 1) }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Daily limit")
                .accessibilityValue("\(viewModel.dailyLimit) points a day")
                .accessibilityAdjustableAction { direction in
                    switch direction {
                    case .increment: viewModel.changeDailyLimit(by: 1)
                    case .decrement: viewModel.changeDailyLimit(by: -1)
                    @unknown default: break
                    }
                }
                .accessibilityIdentifier("dailyLimitStepper")
            }
        }
        .fwfCard()
    }

    private func stepButton(_ icon: String, isEnabled: Bool, action: @escaping () -> Void) -> some View {
        Button {
            withAnimation(reduceMotion ? nil : .snappy(duration: 0.2)) { action() }
        } label: {
            Image(systemName: icon)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Color("Ink"))
                .frame(width: 44, height: 44)
                .background(Circle().fill(Color("SurfaceAlt")))
                .opacity(isEnabled ? 1 : 0.4)
        }
        .buttonStyle(FWFPressableStyle())
        .disabled(!isEnabled)
    }
}

struct WorkoutTypesView: View {
    @ObservedObject var viewModel: CreateCompetitionViewModel
    @State private var query = ""
    @FocusState private var isSearching: Bool
    @Environment(\.dismiss) private var dismiss

    private var trimmedQuery: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    private func entries(in category: WorkoutActivityTypeCatalog.Category) -> [WorkoutActivityTypeCatalog.Entry] {
        WorkoutActivityTypeCatalog.entries(in: category)
            .filter { trimmedQuery.isEmpty || $0.displayName.localizedCaseInsensitiveContains(trimmedQuery) }
    }

    private var categories: [WorkoutActivityTypeCatalog.Category] {
        WorkoutActivityTypeCatalog.Category.allCases.filter { !entries(in: $0).isEmpty }
    }

    private var doneTitle: LocalizedStringResource {
        viewModel.workoutTypes.isEmpty ? "Count any workout" : "Use these \(viewModel.workoutTypes.count)"
    }

    var body: some View {
        FWFPage(barTitle: "Workouts that count") {
            searchField
            if trimmedQuery.isEmpty {
                row(String(localized: "Any workout"), detail: String(localized: "Everything you record"), isOn: viewModel.workoutTypes.isEmpty, kind: .one) {
                    viewModel.workoutTypes = []
                }
                .fwfCard(padding: 0)
                .accessibilityIdentifier("anyWorkoutRow")
            }
            ForEach(categories) { category in
                VStack(alignment: .leading, spacing: 8) {
                    Text(category.displayName)
                        .fwfFont(.detail, weight: .semibold)
                        .foregroundStyle(Color("InkSoft"))
                        .padding(.leading, 4)
                        .accessibilityAddTraits(.isHeader)
                    FWFGroup(dividerInset: 20) {
                        ForEach(entries(in: category)) { entry in
                            row(entry.displayName, isOn: viewModel.workoutTypes.contains(entry.rawValue), kind: .several) {
                                viewModel.toggle(workoutType: entry.rawValue)
                            }
                            .accessibilityIdentifier("workoutType_\(entry.rawValue)")
                        }
                    }
                }
            }
            if categories.isEmpty {
                Text("No workout type called “\(trimmedQuery)”. Any workout counts them all.")
                    .fwfFont(.body)
                    .foregroundStyle(Color("InkSoft"))
                    .fixedSize(horizontal: false, vertical: true)
            }
        } footer: {
            FWFButton(doneTitle) { dismiss() }
                .accessibilityIdentifier("useWorkoutTypesButton")
        }
        .scrollDismissesKeyboard(.immediately)
    }

    private var searchField: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(Color("InkSoft"))
                .accessibilityHidden(true)
            TextField("Search", text: $query, prompt: Text("Search").foregroundStyle(Color("InkSoft")))
                .foregroundStyle(Color("Ink"))
                .autocorrectionDisabled()
                .submitLabel(.search)
                .focused($isSearching)
            if !query.isEmpty {
                Button { query = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(Color("InkSoft"))
                }
                .frame(minWidth: 44, minHeight: 44)
                .padding(.trailing, -14)
                .accessibilityLabel("Clear search")
            }
        }
        .fwfFont(.body)
        .padding(.horizontal, 16)
        .frame(minHeight: 46)
        .background(RoundedRectangle(cornerRadius: 23, style: .continuous).fill(Color("SurfaceAlt")))
        .contentShape(Rectangle())
        .onTapGesture { isSearching = true }
    }

    private func row(_ title: String, detail: String? = nil, isOn: Bool, kind: FWFChoiceMark.Kind, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .fwfFont(.body, weight: isOn || detail != nil ? .semibold : .regular)
                        .foregroundStyle(Color("Ink"))
                    if let detail {
                        Text(detail)
                            .fwfFont(.detail)
                            .foregroundStyle(Color("InkSoft"))
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                FWFChoiceMark(isOn: isOn, kind: kind)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 10)
            .frame(minHeight: 50)
            .contentShape(Rectangle())
        }
        .buttonStyle(FWFPressableStyle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}
