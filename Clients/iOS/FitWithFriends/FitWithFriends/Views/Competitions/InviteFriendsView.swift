//
//  InviteFriendsView.swift
//  FitWithFriends
//
//  Right after a competition is created: send friends the link.
//

import Accessibility
import SwiftUI

struct InviteFriendsView: View {
    @ObservedObject var viewModel: CreateCompetitionViewModel
    let created: CreateCompetitionViewModel.Created
    let onClose: () -> Void

    @State private var shareContent: ShareContent?
    @State private var hasCopied = false
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var inviteUrl: URL? {
        if case let .ready(url) = viewModel.inviteLink { return url }
        return nil
    }

    private var details: String {
        "\(created.days.startsInText()) · \(created.days.lengthText) · \(created.rules.shortName)"
    }

    private var people: [RaceLineupView.Person] {
        viewModel.ownRacer.map { [.init(id: $0.userId, initials: $0.initials, name: Racer.you, isYou: true)] } ?? []
    }

    var body: some View {
        FWFTaskSheet(onClose: onClose) {
            VStack(spacing: 14) {
                Label("Competition created", systemImage: "checkmark.circle")
                    .fwfFont(.detail, weight: .semibold)
                    .foregroundStyle(Color("Good"))
                FWFHeadline(first: "Now invite some", second: "worthy opponents.", style: .display, alignment: .center)
                    .accessibilityIdentifier("inviteScreen")
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 8)

            VStack(alignment: .leading, spacing: 3) {
                Text(created.name)
                    .fwfFont(.name)
                Text(details)
                    .fwfFont(.detail)
                if !dynamicTypeSize.isAccessibilitySize {
                    RaceLineupView(people: people).padding(.top, 18)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .fwfBlueCard()
            .padding(.top, 8)
            .accessibilityElement(children: .combine)

            Text("Friends without the app see a page about this competition, with a link to get it.")
                .fwfFont(.detail)
                .foregroundStyle(Color("InkSoft"))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 12)
        } footer: {
            if viewModel.inviteLink == .failed {
                FWFNotice(title: "We couldn't get the invite link.",
                          message: "The competition is saved. You can also invite friends later from its page.")
                FWFButton("Try again") { Task { await viewModel.loadInviteLink() } }
            } else {
                FWFButton("Share invite", icon: "square.and.arrow.up", isBusy: viewModel.inviteLink == .loading) {
                    shareContent = inviteUrl.map { ShareContent(items: [$0]) }
                }
                .accessibilityIdentifier("shareInviteButton")
                copyButton
            }
        }
        .sheet(item: $shareContent) { ShareSheet(activityItems: $0.items) }
        .sensoryFeedback(.success, trigger: hasCopied) { _, new in new }
    }

    private var copyButton: some View {
        Button {
            guard let inviteUrl else { return }
            UIPasteboard.general.url = inviteUrl
            withAnimation { hasCopied = true }
            AccessibilityNotification.Announcement(String(localized: "Link copied")).post()
        } label: {
            Label(hasCopied ? "Link copied" : "Copy link", systemImage: hasCopied ? "checkmark" : "link")
        }
        .buttonStyle(FWFButtonStyle(kind: .tinted, foreground: hasCopied ? Color("Good") : nil))
        .disabled(inviteUrl == nil)
        .accessibilityIdentifier("copyInviteButton")
        // Goes back after a moment, so it can be copied again
        .task(id: hasCopied) {
            guard hasCopied else { return }
            try? await Task.sleep(for: .seconds(3))
            withAnimation { hasCopied = false }
        }
    }
}
