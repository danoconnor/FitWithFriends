//
//  SubscriptionManager.swift
//  FitWithFriends
//

import Combine
import Foundation
import StoreKit

public class SubscriptionManager: ISubscriptionManager, ObservableObject {
    private static let proMonthlyProductId = "com.danoconnor.FitWithFriends.pro.monthly"

    private let subscriptionService: ISubscriptionService

    private var transactionUpdateTask: Task<Void, Never>?

    @Published private(set) var isUserPro: Bool = false
    var isUserProPublisher: Published<Bool>.Publisher { $isUserPro }

    /// The US price, until the App Store has answered with the one for the user's country.
    private(set) var proMonthlyPrice = "$2.99"

    init(subscriptionService: ISubscriptionService) {
        self.subscriptionService = subscriptionService

        transactionUpdateTask = listenForTransactionUpdates()
    }

    deinit {
        transactionUpdateTask?.cancel()
    }

    func purchaseProSubscription() async throws {
        let products = try await Product.products(for: [Self.proMonthlyProductId])

        guard let product = products.first else {
            Logger.traceError(message: "Could not find Pro subscription product with id \(Self.proMonthlyProductId)")
            throw SubscriptionError.productNotFound
        }

        let purchaseResult = try await product.purchase()

        switch purchaseResult {
        case .success(let verification):
            let transaction = try verification.payloadValue

            let status = try await subscriptionService.validateTransaction(signedTransaction: verification.jwsRepresentation)
            Logger.traceInfo(message: "Transaction validated by server, isPro: \(status.isPro)")

            await MainActor.run {
                isUserPro = true
            }

            await transaction.finish()

        case .userCancelled:
            Logger.traceInfo(message: "User cancelled Pro subscription purchase")
            throw SubscriptionError.userCancelled

        case .pending:
            Logger.traceInfo(message: "Pro subscription purchase is pending")
            throw SubscriptionError.purchasePending

        @unknown default:
            Logger.traceWarning(message: "Unknown purchase result for Pro subscription")
            throw SubscriptionError.unknown
        }
    }

    func restorePurchases() async throws {
        try await AppStore.sync()

        for await entitlement in Transaction.currentEntitlements {
            let jwsRepresentation = entitlement.jwsRepresentation
            guard case .verified(let transaction) = entitlement,
                  transaction.productID == Self.proMonthlyProductId else {
                continue
            }

            if let expirationDate = transaction.expirationDate, expirationDate < Date() {
                Logger.traceInfo(message: "Restore: skipping expired Pro entitlement")
                continue
            }

            Logger.traceInfo(message: "Restore: found valid Pro entitlement, syncing with server")
            let status = try await subscriptionService.validateTransaction(signedTransaction: jwsRepresentation)
            Logger.traceInfo(message: "Restore: server sync complete, isPro: \(status.isPro)")
            await MainActor.run {
                isUserPro = status.isPro
            }
            return
        }

        Logger.traceInfo(message: "Restore: no valid Pro entitlement found")
        await MainActor.run {
            isUserPro = false
        }
    }

    private func loadPrice() async {
        do {
            guard let product = try await Product.products(for: [Self.proMonthlyProductId]).first else { return }
            let price = product.displayPrice
            await MainActor.run { proMonthlyPrice = price }
        } catch {
            Logger.traceWarning(message: "Could not load the price of Pro: \(error)")
        }
    }

    func checkSubscriptionStatus() async {
        Task { await loadPrice() }

        var foundValidEntitlement = false
        var jwsToValidate: String? = nil

        for await entitlement in Transaction.currentEntitlements {
            guard case .verified(let transaction) = entitlement else {
                Logger.traceWarning(message: "Skipping unverified entitlement in checkSubscriptionStatus")
                continue
            }

            guard transaction.productID == Self.proMonthlyProductId else {
                continue
            }

            if let expirationDate = transaction.expirationDate, expirationDate < Date() {
                Logger.traceInfo(message: "Found expired Pro entitlement, expiration: \(expirationDate)")
                continue
            }

            Logger.traceInfo(message: "Found valid Pro entitlement")
            foundValidEntitlement = true
            jwsToValidate = entitlement.jwsRepresentation
            break
        }

        // Sync with the server so is_pro is always up-to-date.
        // This is critical for the restore-purchases path: already-finished transactions
        // are NOT delivered via Transaction.updates (which listenForTransactionUpdates uses),
        // so the server would never learn about them without this explicit validation call.
        if let jws = jwsToValidate {
            do {
                let status = try await subscriptionService.validateTransaction(signedTransaction: jws)
                Logger.traceInfo(message: "Subscription synced with server, isPro: \(status.isPro)")
            } catch {
                Logger.traceError(message: "Failed to sync subscription status with server", error: error)
                // Local state still reflects StoreKit entitlements even if server sync fails
            }
        }

        let validEntitlement = foundValidEntitlement
        await MainActor.run {
            isUserPro = validEntitlement
        }
    }

    // MARK: - Private

    private func listenForTransactionUpdates() -> Task<Void, Never> {
        Task.detached(priority: .background) { [weak self] in
            for await update in Transaction.updates {
                guard let self = self else { return }

                let jwsRepresentation = update.jwsRepresentation
                guard case .verified(let transaction) = update else {
                    Logger.traceWarning(message: "Received unverified transaction update, skipping")
                    continue
                }

                guard transaction.productID == Self.proMonthlyProductId else {
                    continue
                }

                if let expirationDate = transaction.expirationDate, expirationDate < Date() {
                    Logger.traceInfo(message: "Received expired transaction update for Pro subscription")
                    await MainActor.run {
                        self.isUserPro = false
                    }
                } else {
                    Logger.traceInfo(message: "Received valid transaction update, validating with server")
                    do {
                        let status = try await self.subscriptionService.validateTransaction(signedTransaction: jwsRepresentation)
                        Logger.traceInfo(message: "Background transaction validated, isPro: \(status.isPro)")
                        await MainActor.run {
                            self.isUserPro = status.isPro
                        }
                    } catch {
                        Logger.traceError(message: "Failed to validate background transaction with server", error: error)
                    }
                }

                await transaction.finish()
            }
        }
    }
}

// MARK: - SubscriptionError

enum SubscriptionError: Error {
    case productNotFound
    case userCancelled
    case purchasePending
    case unknown
}
