//
//  JoinCompetitionView.swift
//  FitWithFriends
//
//  Created by Dan O'Connor on 2/21/22.
//

import SwiftUI

struct JoinCompetitionView: View {
    @StateObject private var viewModel: JoinCompetitionViewModel
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    init(homepageSheetViewModel: HomepageSheetViewModel, objectGraph: IObjectGraph) {
        _viewModel = StateObject(wrappedValue: JoinCompetitionViewModel(appProtocolHandler: objectGraph.appProtocolHandler,
                                                                        competitionManager: objectGraph.competitionManager,
                                                                        subscriptionManager: objectGraph.subscriptionManager,
                                                                        homepageSheetViewModel: homepageSheetViewModel))
    }

    var body: some View {
        FWFTaskSheet(onClose: viewModel.close) {
            switch viewModel.state {
            case .loading:
                ProgressView("Opening your invite")
                    .frame(maxWidth: .infinity)
                    .padding(.top, 120)
            case .failed:
                failure
            case let .loaded(description):
                header(description)
                details(description)
            }
        } footer: {
            footer
        }
        .task { await viewModel.load() }
        .interactiveDismissDisabled(viewModel.isWorking)
        // Also when it's dragged down
        .onDisappear { viewModel.close() }
    }

    private func header(_ description: CompetitionDescription) -> some View {
        VStack(spacing: 0) {
            FriendFace(userId: viewModel.inviter.id, colorIndex: viewModel.colorIndexes[viewModel.inviter.id], initials: viewModel.inviter.initials, isYou: false, size: 68)
                .padding(.bottom, 14)
            Text(AttributedString(localized: "**\(description.adminName)** invited you to", emphasis: Color("Ink"), isBold: true))
                .fwfFont(.body)
                .foregroundStyle(Color("InkSoft"))
            Text(description.competitionName)
                .fwfFont(.display)
                .foregroundStyle(Color("Ink"))
                .accessibilityIdentifier("joinCompetitionName")
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity)
        .padding(.bottom, 10)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    @ViewBuilder
    private func details(_ description: CompetitionDescription) -> some View {
        FWFGroup {
            FWFRow(String(localized: "\(description.days.firstDay.fwfWeekdayMonthDay) to \(description.days.lastDay.fwfWeekdayMonthDay)", comment: "Two dates: 'Fri, Dec 18 to Sun, Dec 20'"),
                   subtitle: viewModel.lengthText) { FWFIconTile(icon: "calendar") }
                .accessibilityElement(children: .combine)
            if let rules = description.scoringRules {
                FWFRow(rules.shortName, subtitle: rules.summary) { FWFIconTile(icon: "waveform.path.ecg") }
                    .accessibilityElement(children: .combine)
            }
            FWFRow(viewModel.membersTitle, subtitle: viewModel.membersText) {
                FWFIconTile(icon: "person.2")
            } trailing: {
                if let members = description.members, !dynamicTypeSize.isAccessibilitySize { OverlappingFaces(members: members, colorIndexes: viewModel.colorIndexes) }
            }
            .accessibilityElement(children: .combine)
        }

        HStack(alignment: .top, spacing: 11) {
            Image(systemName: "eye")
                .fwfScaledFont(size: 15, weight: .semibold)
                .accessibilityHidden(true)
            Text(viewModel.privacyText)
                .fwfFont(.detail)
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(Color("InkSoft"))
        .padding(.horizontal, 4)
    }

    private var failure: some View {
        VStack(spacing: 8) {
            Text("We couldn't open this invite")
                .fwfFont(.title)
                .foregroundStyle(Color("Ink"))
                .accessibilityAddTraits(.isHeader)
            Text("The connection may have dropped, or the competition is gone. If it keeps happening, ask for a new link.")
                .fwfFont(.body)
                .foregroundStyle(Color("InkSoft"))
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity)
        .padding(.top, 90)
    }

    // MARK: - Buttons

    @ViewBuilder
    private var footer: some View {
        switch viewModel.state {
        case .loading: EmptyView()
        case .failed:
            FWFButton("Try again") { Task { await viewModel.load() } }
        case let .loaded(description):
            notice
            switch viewModel.mainAction {
            case .join:
                mainButton("Join \(description.competitionName)", identifier: "joinCompetitionButton")
                FWFButton("No thanks", kind: .plain, action: viewModel.close)
            case .goProAndJoin:
                mainButton("Go Pro and join now", identifier: "goProAndJoinButton")
                FWFButton("Not now", kind: .plain, action: viewModel.close)
            case .open:
                mainButton("Open \(description.competitionName)", identifier: "openCompetitionButton")
            case .unavailable:
                FWFButton("Close", kind: .tinted, action: viewModel.close)
            }
        }
    }

    @ViewBuilder
    private var notice: some View {
        if viewModel.isAlreadyIn {
            FWFNotice(title: "You're already in", message: nil, kind: .info)
        } else if viewModel.hasEnded {
            FWFNotice(title: "This one is over", message: "Ask for a link to the next one, or start your own.", kind: .info)
        } else if let limit = viewModel.limit {
            FWFNotice(title: .verbatim(limit.title), message: .verbatim(limit.message), kind: .info)
                .accessibilityIdentifier("competitionLimitNotice")
        }
        if let errorMessage = viewModel.errorMessage {
            FWFNotice(title: .verbatim(errorMessage))
        }
    }

    private func mainButton(_ title: LocalizedStringResource, identifier: String) -> some View {
        FWFButton(title, isBusy: viewModel.isWorking) { Task { await viewModel.performMainAction() } }
            .accessibilityIdentifier(identifier)
    }
}

private struct OverlappingFaces: View {
    let members: [CompetitionDescription.Member]
    let colorIndexes: [String: Int]

    var body: some View {
        HStack(spacing: -10) {
            ForEach(members.prefix(3), id: \.userId) { member in
                FriendFace(userId: member.userId,
                           colorIndex: colorIndexes[member.userId],
                           initials: Racer.initials(firstName: member.firstName, lastName: member.lastName),
                           isYou: false,
                           size: 34)
                    .padding(2)
                    .background(Circle().fill(Color("Surface")))
            }
        }
        .accessibilityHidden(true)
    }
}

#Preview {
    JoinCompetitionView(homepageSheetViewModel: HomepageSheetViewModel(appProtocolHandler: MockAppProtocolHandler(),
                                                                       healthKitManager: MockHealthKitManager()),
                        objectGraph: MockObjectGraph())
}
