import { TransactionPayload } from '../../utilities/appleTransactionVerifier';
import { shouldKeepStoredSubscription, StoredSubscription } from '../../utilities/subscriptionHelpers';

const now = new Date('2026-12-27T16:29:12Z');
const nextYear = new Date('2027-12-24T13:52:07Z');
const yesterday = new Date('2026-12-26T16:29:12Z');

function transaction(environment: string, originalTransactionId: string): TransactionPayload {
    return {
        originalTransactionId,
        transactionId: originalTransactionId,
        productId: 'com.danoconnor.FitWithFriends.pro.monthly',
        bundleId: 'com.danoconnor.FitWithFriends',
        expiresDate: new Date('2026-12-28T16:29:12Z').getTime(),
        type: 'Auto-Renewable Subscription',
        environment
    };
}

function stored(overrides: Partial<StoredSubscription> = {}): StoredSubscription {
    return {
        is_pro: true,
        apple_original_transaction_id: 'real',
        subscription_expires_date: nextYear,
        ...overrides
    };
}

test('A test subscription does not replace a different one that is still current', () => {
    expect(shouldKeepStoredSubscription(stored(), transaction('Sandbox', 'test'), now)).toBe(true);
    expect(shouldKeepStoredSubscription(stored(), transaction('Xcode', 'test'), now)).toBe(true);
});

test('An App Store subscription always replaces the stored one', () => {
    expect(shouldKeepStoredSubscription(stored(), transaction('Production', 'newer'), now)).toBe(false);
});

test('A test subscription can still renew itself', () => {
    expect(shouldKeepStoredSubscription(stored({ apple_original_transaction_id: 'test' }), transaction('Sandbox', 'test'), now)).toBe(false);
});

test('A test subscription still gives Pro when nothing current is stored', () => {
    const sandbox = transaction('Sandbox', 'test');
    expect(shouldKeepStoredSubscription(undefined, sandbox, now)).toBe(false);
    expect(shouldKeepStoredSubscription(stored({ is_pro: false, subscription_expires_date: null }), sandbox, now)).toBe(false);
    expect(shouldKeepStoredSubscription(stored({ apple_original_transaction_id: null }), sandbox, now)).toBe(false);
    expect(shouldKeepStoredSubscription(stored({ subscription_expires_date: null }), sandbox, now)).toBe(false);
    expect(shouldKeepStoredSubscription(stored({ subscription_expires_date: yesterday }), sandbox, now)).toBe(false);
});
