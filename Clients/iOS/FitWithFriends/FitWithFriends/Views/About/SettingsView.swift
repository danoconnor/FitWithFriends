//
//  SettingsView.swift
//  FitWithFriends
//
//  The user's account, help, subscription and everything about the app itself.
//

import SwiftUI

struct SettingsView: View {
    @ObservedObject var homepageViewModel: HomepageViewModel
    @ObservedObject var navigation: HomepageSheetViewModel
    let emailUtility: IEmailUtility
    let serverEnvironmentManager: IServerEnvironmentManager
    let subscriptionManager: ISubscriptionManager

    @State private var confirmsDeletion = false
    @State private var isDeleting = false
    @State private var isRestoring = false
    @State private var message: Message?
    @Environment(\.openURL) private var openURL

    private struct Message {
        let title: LocalizedStringResource
        let text: LocalizedStringResource
    }

    private var isUserPro: Bool { homepageViewModel.isUserPro }

    var body: some View {
        FWFPage {
            FWFPageTitle(title: "Settings")
                .accessibilityIdentifier("settingsScreen")
            accountCard
            if !isUserPro { proCard }

            FWFSectionHeader("Help")
            FWFGroup {
                row("How competitions work", icon: "questionmark.circle") { navigation.open(.help) }
                    .accessibilityIdentifier("SettingsHelpRow")
                row("My activity looks wrong", icon: "waveform.path.ecg") { navigation.open(.activityHelp) }
                    .accessibilityIdentifier("SettingsActivityHelpRow")
            }

            FWFSectionHeader("Subscription")
            FWFGroup {
                if isUserPro {
                    row("Manage subscription", subtitle: "Opens your Apple subscriptions", icon: "creditcard") {
                        open("itms-apps://apps.apple.com/account/subscriptions")
                    }
                }
                row("Restore purchases", icon: "arrow.clockwise", showsChevron: false, isBusy: isRestoring) {
                    Task { await restorePurchases() }
                }
                .disabled(isRestoring)
                .accessibilityIdentifier("RestorePurchasesButton")
            }

            FWFSectionHeader("App")
            FWFGroup {
                row("Send diagnostic logs", subtitle: "Opens an email you can read first", icon: "paperplane") {
                    emailUtility.sendLogEmail()
                }
                row("Contact", icon: "envelope") { open("mailto:\(SecretConstants.supportEmail)") }
                row("Privacy policy", icon: "doc.text") { open("\(serverEnvironmentManager.baseUrl)/privacyPolicy") }
            }

            FWFSectionHeader("Account")
            FWFGroup {
                row("Sign out", icon: "rectangle.portrait.and.arrow.right", showsChevron: false) { homepageViewModel.logout() }
                    .accessibilityIdentifier("SettingsSignOutButton")
                deleteRow
            }

            Text("People in your competitions see your totals. Nothing is shared with advertisers.\nVersion \(Bundle.main.versionWithBuild)")
                .fwfFont(.caption)
                .foregroundStyle(Color("InkSoft"))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity)
                .padding(.top, 8)
        }
        .alert("Delete your account?", isPresented: $confirmsDeletion) {
            Button("Cancel", role: .cancel) {}
            Button("Delete", role: .destructive) { Task { await deleteAccount() } }
        } message: {
            Text(homepageViewModel.accountDeletionWarning)
        }
        .alert(message.map { Text($0.title) } ?? Text(verbatim: ""), isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("OK") {}
        } message: {
            if let message { Text(message.text) }
        }
    }

    private var accountCard: some View {
        FWFAdaptiveStack(spacing: 14) {
            if let initials = homepageViewModel.initials {
                FriendFace(userId: homepageViewModel.userId, initials: initials, isYou: true, size: 56)
            } else {
                FWFIconTile(icon: "person.fill", size: 56, isCircle: true)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(homepageViewModel.displayName ?? String(localized: "Your account"))
                    .fwfFont(.heading)
                    .foregroundStyle(Color("Ink"))
                Text("Signed in with Apple")
                    .fwfFont(.detail)
                    .foregroundStyle(Color("InkSoft"))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if isUserPro {
                FWFProChip()
            } else {
                Text("Free", comment: "The user doesn't have Pro")
                    .fwfFont(.caption, weight: .semibold)
                    .foregroundStyle(Color("InkSoft"))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(Color("SurfaceAlt")))
            }
        }
        .fwfCard(padding: 18)
        .accessibilityElement(children: .combine)
    }

    private var proCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Make this actually competitive.")
                .fwfFont(.name)
            Text("Ten competitions at once, steps and workout scoring, and public competitions.")
                .fwfFont(.detail)
            FWFButton("See Pro, \(subscriptionManager.proMonthlyPrice) a month", kind: .inverse) {
                navigation.updateState(sheet: .proUpgrade, state: true)
            }
            .padding(.top, 8)
            .accessibilityIdentifier("SettingsProUpsellButton")
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .fwfBlueCard()
    }

    private func row(_ title: LocalizedStringResource,
                     subtitle: LocalizedStringResource? = nil,
                     icon: String,
                     showsChevron: Bool = true,
                     isBusy: Bool = false,
                     action: @escaping () -> Void) -> some View {
        Button(action: action) {
            FWFRow(String(localized: title), subtitle: subtitle.map { String(localized: $0) }, showsChevron: showsChevron) {
                FWFIconTile(icon: icon, size: 36)
            } trailing: {
                if isBusy { ProgressView() }
            }
        }
        .buttonStyle(FWFPressableStyle())
    }

    private var deleteRow: some View {
        Button { confirmsDeletion = true } label: {
            HStack(spacing: 14) {
                FWFIconTile(icon: "trash", size: 36, tint: Color("Hot"), background: Color("HotSoft"))
                Text("Delete account")
                    .fwfFont(.body, weight: .semibold)
                    .foregroundStyle(Color("Hot"))
                Spacer(minLength: 0)
                if isDeleting { ProgressView() }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 11)
            .frame(minHeight: 62)
            .contentShape(Rectangle())
        }
        .buttonStyle(FWFPressableStyle())
        .disabled(isDeleting)
        .accessibilityIdentifier("DeleteAccountButton")
    }

    private func open(_ address: String) {
        guard let url = URL(string: address) else { return }
        openURL(url)
    }

    private func deleteAccount() async {
        isDeleting = true
        defer { isDeleting = false }
        if !(await homepageViewModel.deleteAccount()) {
            message = Message(title: "Your account is still here", text: "We couldn't delete it. Check your connection and try again.")
        }
    }

    private func restorePurchases() async {
        isRestoring = true
        defer { isRestoring = false }
        do {
            try await subscriptionManager.restorePurchases()
            message = subscriptionManager.isUserPro
                ? Message(title: "Pro is back", text: "Your subscription is active on this phone.")
                : Message(title: "Nothing to restore", text: "We couldn't find an active Pro subscription on your Apple Account.")
        } catch {
            Logger.traceError(message: "Restore failed", error: error)
            message = Message(title: "That didn't work", text: "We couldn't restore your purchases. Try again in a moment.")
        }
    }
}

extension Bundle {
    /// "2.1.0 (142)"
    var versionWithBuild: String {
        let version = infoDictionary?["CFBundleShortVersionString"] as? String ?? "–"
        guard let build = infoDictionary?["CFBundleVersion"] as? String else { return version }
        return "\(version) (\(build))"
    }
}
