//
//  ProUpgradeView.swift
//  FitWithFriends
//
//  Created by Dan O'Connor on 3/25/26.
//

import SwiftUI

struct ProUpgradeView: View {
    private let subscriptionManager: ISubscriptionManager

    @State private var isPurchasing = false
    @State private var isRestoring = false
    @State private var errorMessage: String?
    /// Whoever presents this clears its own state when the sheet is gone.
    @Environment(\.dismiss) private var dismiss

    init(subscriptionManager: ISubscriptionManager) {
        self.subscriptionManager = subscriptionManager
    }

    private let benefits: [(icon: String, title: LocalizedStringResource, detail: LocalizedStringResource)] = [
        ("trophy", "Up to 10 competitions at once", "Free runs one at a time"),
        ("globe", "Join public competitions", "A new leaderboard every week"),
        ("shoeprints.fill", "Score steps or workouts", "Free scores activity rings"),
        ("scalemass", "Fairer rules", "A goal floor and a daily limit"),
    ]

    var body: some View {
        FWFTaskSheet(onClose: { dismiss() }) {
            FWFProChip(text: .verbatim("Fit with Friends Pro"))
            Text(AttributedString(localized: "Make this **actually** competitive.", emphasis: Color("Brand")))
                .fwfFont(.display)
                .foregroundStyle(Color("Ink"))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("proUpgradeScreen")

            FWFGroup {
                ForEach(benefits, id: \.title.key) { benefit in
                    FWFRow(String(localized: benefit.title), subtitle: String(localized: benefit.detail)) {
                        FWFIconTile(icon: benefit.icon)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .padding(.top, 6)

            Text("Free keeps one private competition, the Watch app and notifications.")
                .fwfFont(.detail)
                .foregroundStyle(Color("InkSoft"))
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 4)
        } footer: {
            if let errorMessage {
                FWFNotice(title: .verbatim(errorMessage))
            }
            FWFButton("Start Pro for \(subscriptionManager.proMonthlyPrice) a month", isBusy: isPurchasing) {
                Task { await purchase() }
            }
            .disabled(isRestoring)
            .accessibilityIdentifier("startProButton")
            Text("Renews monthly. Cancel any time in iPhone Settings.")
                .fwfFont(.caption)
                .foregroundStyle(Color("InkSoft"))
                .multilineTextAlignment(.center)
            FWFButton("Restore purchase", kind: .plain, isBusy: isRestoring) {
                Task { await restore() }
            }
            .disabled(isPurchasing)
        }
    }

    private func purchase() async {
        isPurchasing = true
        errorMessage = nil
        defer { isPurchasing = false }
        do {
            try await subscriptionManager.purchaseProSubscription()
            dismiss()
        } catch SubscriptionError.userCancelled {
            // They changed their mind, so there's nothing to tell them
        } catch SubscriptionError.purchasePending {
            errorMessage = String(localized: "Your purchase is waiting for approval. Pro starts as soon as it's approved.")
        } catch {
            Logger.traceError(message: "Pro purchase failed", error: error)
            errorMessage = String(localized: "The purchase didn't go through. Try again.")
        }
    }

    private func restore() async {
        isRestoring = true
        errorMessage = nil
        defer { isRestoring = false }
        do {
            try await subscriptionManager.restorePurchases()
            if subscriptionManager.isUserPro {
                dismiss()
            } else {
                errorMessage = String(localized: "We couldn't find an active Pro subscription on your Apple Account.")
            }
        } catch {
            Logger.traceError(message: "Restore failed", error: error)
            errorMessage = String(localized: "The restore didn't go through. Try again.")
        }
    }
}

#Preview {
    ProUpgradeView(subscriptionManager: MockSubscriptionManager())
}
