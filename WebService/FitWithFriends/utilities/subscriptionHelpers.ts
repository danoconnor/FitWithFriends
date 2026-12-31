import { TransactionPayload } from './appleTransactionVerifier';

// What the users table holds about the subscription that currently gives a user Pro
export interface StoredSubscription {
    is_pro: boolean;
    apple_original_transaction_id: string | null;
    subscription_expires_date: Date | null;
}

/**
 * Whether the user's stored subscription should be left alone when the app sends this transaction.
 *
 * TestFlight and Xcode builds talk to the same database as the App Store build, but their purchases are
 * test (sandbox) subscriptions that end within days. We only store one subscription per user, so a test
 * one must not replace a different subscription that is still current: when the test one ended, Apple's
 * EXPIRED notification would take Pro away from someone whose real subscription is still running.
 *
 * Sandbox transactions still give Pro to everyone else, because App Review and testers depend on that.
 */
export function shouldKeepStoredSubscription(stored: StoredSubscription | undefined,
                                             transaction: TransactionPayload,
                                             now: Date = new Date()): boolean {
    if (transaction.environment === 'Production') {
        return false;
    }

    if (!stored?.is_pro || !stored.apple_original_transaction_id || !stored.subscription_expires_date) {
        return false;
    }

    return stored.apple_original_transaction_id !== transaction.originalTransactionId
        && stored.subscription_expires_date > now;
}
