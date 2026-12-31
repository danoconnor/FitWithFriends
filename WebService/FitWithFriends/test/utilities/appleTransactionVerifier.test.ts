import { X509Certificate } from 'crypto';
import { verifyAndDecodeNotification, verifyAndDecodeTransaction, verifyCertificateChain } from '../../utilities/appleTransactionVerifier';
import { APP_STORE_SIGNING_OID, APPLE_WWDR_OID, createCertificate, signPayload, TestCertificate, toX5c } from '../testUtilities/testCertificates';

/*
    Unit tests for appleTransactionVerifier.
    A throwaway root stands in for Apple's: the download of Apple's root certificate is mocked to return it.
*/

// Apple's own certificates: root CA G3, WWDR intermediate G6 and the App Store signing certificate that is
// valid from September 2025 to October 2027. Published in the tests of apple/app-store-server-library-node.
const APPLE_ROOT = 'MIICQzCCAcmgAwIBAgIILcX8iNLFS5UwCgYIKoZIzj0EAwMwZzEbMBkGA1UEAwwSQXBwbGUgUm9vdCBDQSAtIEczMSYwJAYDVQQLDB1BcHBsZSBDZXJ0aWZpY2F0aW9uIEF1dGhvcml0eTETMBEGA1UECgwKQXBwbGUgSW5jLjELMAkGA1UEBhMCVVMwHhcNMTQwNDMwMTgxOTA2WhcNMzkwNDMwMTgxOTA2WjBnMRswGQYDVQQDDBJBcHBsZSBSb290IENBIC0gRzMxJjAkBgNVBAsMHUFwcGxlIENlcnRpZmljYXRpb24gQXV0aG9yaXR5MRMwEQYDVQQKDApBcHBsZSBJbmMuMQswCQYDVQQGEwJVUzB2MBAGByqGSM49AgEGBSuBBAAiA2IABJjpLz1AcqTtkyJygRMc3RCV8cWjTnHcFBbZDuWmBSp3ZHtfTjjTuxxEtX/1H7YyYl3J6YRbTzBPEVoA/VhYDKX1DyxNB0cTddqXl5dvMVztK517IDvYuVTZXpmkOlEKMaNCMEAwHQYDVR0OBBYEFLuw3qFYM4iapIqZ3r6966/ayySrMA8GA1UdEwEB/wQFMAMBAf8wDgYDVR0PAQH/BAQDAgEGMAoGCCqGSM49BAMDA2gAMGUCMQCD6cHEFl4aXTQY2e3v9GwOAEZLuN+yRhHFD/3meoyhpmvOwgPUnPWTxnS4at+qIxUCMG1mihDK1A3UT82NQz60imOlM27jbdoXt2QfyFMm+YhidDkLF1vLUagM6BgD56KyKA==';
const APPLE_INTERMEDIATE = 'MIIDFjCCApygAwIBAgIUIsGhRwp0c2nvU4YSycafPTjzbNcwCgYIKoZIzj0EAwMwZzEbMBkGA1UEAwwSQXBwbGUgUm9vdCBDQSAtIEczMSYwJAYDVQQLDB1BcHBsZSBDZXJ0aWZpY2F0aW9uIEF1dGhvcml0eTETMBEGA1UECgwKQXBwbGUgSW5jLjELMAkGA1UEBhMCVVMwHhcNMjEwMzE3MjAzNzEwWhcNMzYwMzE5MDAwMDAwWjB1MUQwQgYDVQQDDDtBcHBsZSBXb3JsZHdpZGUgRGV2ZWxvcGVyIFJlbGF0aW9ucyBDZXJ0aWZpY2F0aW9uIEF1dGhvcml0eTELMAkGA1UECwwCRzYxEzARBgNVBAoMCkFwcGxlIEluYy4xCzAJBgNVBAYTAlVTMHYwEAYHKoZIzj0CAQYFK4EEACIDYgAEbsQKC94PrlWmZXnXgtxzdVJL8T0SGYngDRGpngn3N6PT8JMEb7FDi4bBmPhCnZ3/sq6PF/cGcKXWsL5vOteRhyJ45x3ASP7cOB+aao90fcpxSv/EZFbniAbNgZGhIhpIo4H6MIH3MBIGA1UdEwEB/wQIMAYBAf8CAQAwHwYDVR0jBBgwFoAUu7DeoVgziJqkipnevr3rr9rLJKswRgYIKwYBBQUHAQEEOjA4MDYGCCsGAQUFBzABhipodHRwOi8vb2NzcC5hcHBsZS5jb20vb2NzcDAzLWFwcGxlcm9vdGNhZzMwNwYDVR0fBDAwLjAsoCqgKIYmaHR0cDovL2NybC5hcHBsZS5jb20vYXBwbGVyb290Y2FnMy5jcmwwHQYDVR0OBBYEFD8vlCNR01DJmig97bB85c+lkGKZMA4GA1UdDwEB/wQEAwIBBjAQBgoqhkiG92NkBgIBBAIFADAKBggqhkjOPQQDAwNoADBlAjBAXhSq5IyKogMCPtw490BaB677CaEGJXufQB/EqZGd6CSjiCtOnuMTbXVXmxxcxfkCMQDTSPxarZXvNrkxU3TkUMI33yzvFVVRT4wxWJC994OsdcZ4+RGNsYDyR5gmdr0nDGg=';
const APPLE_LEAF = 'MIIEMTCCA7agAwIBAgIQR8KHzdn554Z/UoradNx9tzAKBggqhkjOPQQDAzB1MUQwQgYDVQQDDDtBcHBsZSBXb3JsZHdpZGUgRGV2ZWxvcGVyIFJlbGF0aW9ucyBDZXJ0aWZpY2F0aW9uIEF1dGhvcml0eTELMAkGA1UECwwCRzYxEzARBgNVBAoMCkFwcGxlIEluYy4xCzAJBgNVBAYTAlVTMB4XDTI1MDkxOTE5NDQ1MVoXDTI3MTAxMzE3NDcyM1owgZIxQDA+BgNVBAMMN1Byb2QgRUNDIE1hYyBBcHAgU3RvcmUgYW5kIGlUdW5lcyBTdG9yZSBSZWNlaXB0IFNpZ25pbmcxLDAqBgNVBAsMI0FwcGxlIFdvcmxkd2lkZSBEZXZlbG9wZXIgUmVsYXRpb25zMRMwEQYDVQQKDApBcHBsZSBJbmMuMQswCQYDVQQGEwJVUzBZMBMGByqGSM49AgEGCCqGSM49AwEHA0IABNnVvhcv7iT+7Ex5tBMBgrQspHzIsXRi0Yxfek7lv8wEmj/bHiWtNwJqc2BoHzsQiEjP7KFIIKg4Y8y0/nynuAmjggIIMIICBDAMBgNVHRMBAf8EAjAAMB8GA1UdIwQYMBaAFD8vlCNR01DJmig97bB85c+lkGKZMHAGCCsGAQUFBwEBBGQwYjAtBggrBgEFBQcwAoYhaHR0cDovL2NlcnRzLmFwcGxlLmNvbS93d2RyZzYuZGVyMDEGCCsGAQUFBzABhiVodHRwOi8vb2NzcC5hcHBsZS5jb20vb2NzcDAzLXd3ZHJnNjAyMIIBHgYDVR0gBIIBFTCCAREwggENBgoqhkiG92NkBQYBMIH+MIHDBggrBgEFBQcCAjCBtgyBs1JlbGlhbmNlIG9uIHRoaXMgY2VydGlmaWNhdGUgYnkgYW55IHBhcnR5IGFzc3VtZXMgYWNjZXB0YW5jZSBvZiB0aGUgdGhlbiBhcHBsaWNhYmxlIHN0YW5kYXJkIHRlcm1zIGFuZCBjb25kaXRpb25zIG9mIHVzZSwgY2VydGlmaWNhdGUgcG9saWN5IGFuZCBjZXJ0aWZpY2F0aW9uIHByYWN0aWNlIHN0YXRlbWVudHMuMDYGCCsGAQUFBwIBFipodHRwOi8vd3d3LmFwcGxlLmNvbS9jZXJ0aWZpY2F0ZWF1dGhvcml0eS8wHQYDVR0OBBYEFIFioG4wMMVA1ku9zJmGNPAVn3eqMA4GA1UdDwEB/wQEAwIHgDAQBgoqhkiG92NkBgsBBAIFADAKBggqhkjOPQQDAwNpADBmAjEA+qXnREC7hXIWVLsLxznjRpIzPf7VHz9V/CTm8+LJlrQepnmcPvGLNcX6XPnlcgLAAjEA5IjNZKgg5pQ79knF4IbTXdKv8vutIDMXDmjPVT3dGvFtsGRwXOywR2kZCdSrfeot';

const signedDate = new Date('2026-12-30T12:00:00Z');

const root = createCertificate({ name: 'Test Root', ca: true });
const intermediate = createCertificate({ name: 'Test Intermediate', issuer: root, ca: true, extensionOids: [APPLE_WWDR_OID] });
const leaf = createLeaf();

const transaction = {
    originalTransactionId: '1000',
    transactionId: '1001',
    productId: 'com.danoconnor.FitWithFriends.pro.monthly',
    bundleId: 'com.danoconnor.FitWithFriends',
    expiresDate: signedDate.getTime() + 30 * 24 * 60 * 60 * 1000,
    type: 'Auto-Renewable Subscription',
    environment: 'Production',
    signedDate: signedDate.getTime()
};

const originalFetch = global.fetch;

beforeAll(() => {
    global.fetch = jest.fn(async () => new Response(new Uint8Array(root.certificate.raw))) as typeof fetch;
});

afterAll(() => {
    global.fetch = originalFetch;
});

function createLeaf(overrides: Partial<Parameters<typeof createCertificate>[0]> = {}): TestCertificate {
    return createCertificate({ name: 'Test Signing', issuer: intermediate, extensionOids: [APP_STORE_SIGNING_OID], ...overrides });
}

function decode(chain: TestCertificate[], payload: object = transaction) {
    return verifyAndDecodeTransaction(signPayload(payload, chain[0].privateKey, toX5c(...chain)));
}

describe('Data signed by the App Store', () => {
    test.each(['Production', 'Sandbox'])('accepts a %s transaction', async environment => {
        const { signedDate: _, ...expected } = { ...transaction, environment };
        await expect(decode([leaf, intermediate, root], { ...transaction, environment })).resolves.toEqual(expected);
    });

    test('accepts a notification', async () => {
        const jws = signPayload({
            notificationType: 'DID_RENEW',
            data: { signedTransactionInfo: 'transaction', signedRenewalInfo: 'renewal' },
            signedDate: signedDate.getTime()
        }, leaf.privateKey, toX5c(leaf, intermediate, root));

        const notification = await verifyAndDecodeNotification(jws);
        expect(notification.notificationType).toBe('DID_RENEW');
        expect(notification.data.signedTransactionInfo).toBe('transaction');
    });

    test('accepts the certificates that Apple uses', () => {
        const appleRoot = new X509Certificate(Buffer.from(APPLE_ROOT, 'base64'));
        const chain = verifyCertificateChain([APPLE_LEAF, APPLE_INTERMEDIATE, APPLE_ROOT], appleRoot);
        expect(chain[0].subject).toContain('Prod ECC Mac App Store and iTunes Store Receipt Signing');
    });

    test('accepts an older transaction whose signing certificate has expired since', async () => {
        const expired = createLeaf({ validFrom: new Date('2023-01-01T00:00:00Z'), validTo: new Date('2025-01-01T00:00:00Z') });
        const payload = { ...transaction, signedDate: new Date('2024-06-01T00:00:00Z').getTime() };
        await expect(decode([expired, intermediate, root], payload)).resolves.toMatchObject({ originalTransactionId: '1000' });
    });

    test('goes by our own copy of the root, like Apple\'s library does', async () => {
        const otherCopy = createCertificate({ name: 'Test Root', ca: true });
        await expect(decode([leaf, intermediate, otherCopy])).resolves.toMatchObject({ originalTransactionId: '1000' });
    });

    test('accepts data without a signing date while the certificates are valid', async () => {
        await expect(decode([leaf, intermediate, root], { ...transaction, signedDate: undefined })).resolves.toMatchObject({ originalTransactionId: '1000' });
    });
});

describe('Certificate chain', () => {
    const chainLengthError = 'Unexpected certificate chain length';
    const wrongRootError = 'Certificate chain does not lead to Apple root CA';
    const brokenChainError = 'Certificate chain is broken';
    const wrongPurposeError = 'Certificate chain is not meant for App Store signing';

    test('has exactly three certificates', async () => {
        await expect(decode([leaf])).rejects.toThrow(chainLengthError);
        await expect(decode([leaf, root])).rejects.toThrow(chainLengthError);
        await expect(decode([leaf, intermediate, intermediate, root])).rejects.toThrow(chainLengthError);
        await expect(verifyAndDecodeTransaction(signPayload(transaction, leaf.privateKey, []))).rejects.toThrow(chainLengthError);
    });

    test('is present', async () => {
        await expect(verifyAndDecodeTransaction(signPayload(transaction, leaf.privateKey))).rejects.toThrow('JWS does not contain x5c certificate chain');
    });

    test('ends in the trusted root', async () => {
        const otherRoot = createCertificate({ name: 'Test Root', ca: true });
        const otherIntermediate = createCertificate({ name: 'Test Intermediate', issuer: otherRoot, ca: true, extensionOids: [APPLE_WWDR_OID] });
        const otherLeaf = createLeaf({ issuer: otherIntermediate });

        await expect(decode([otherLeaf, otherIntermediate, otherRoot])).rejects.toThrow(wrongRootError);
        await expect(decode([otherLeaf, otherIntermediate, root])).rejects.toThrow(wrongRootError);
        await expect(decode([otherLeaf, intermediate, root])).rejects.toThrow(brokenChainError);
    });

    test('is in order and has no unrelated certificates', async () => {
        const selfSigned = createCertificate({ name: 'Test Signing', extensionOids: [APP_STORE_SIGNING_OID] });
        await expect(decode([selfSigned, intermediate, root])).rejects.toThrow(brokenChainError);
        await expect(decode([selfSigned, selfSigned, root])).rejects.toThrow(wrongRootError);
        await expect(decode([intermediate, leaf, root])).rejects.toThrow(wrongRootError);
    });

    test('only has issuers that are certificate authorities', async () => {
        const notAnAuthority = createCertificate({ name: 'Test Intermediate', issuer: root, extensionOids: [APPLE_WWDR_OID] });
        await expect(decode([createLeaf({ issuer: notAnAuthority }), notAnAuthority, root])).rejects.toThrow(brokenChainError);
    });

    test('is meant for App Store signing', async () => {
        const otherPurpose = createLeaf({ extensionOids: ['1.2.840.113635.100.6.1.2'] });
        await expect(decode([otherPurpose, intermediate, root])).rejects.toThrow(wrongPurposeError);
        await expect(decode([createLeaf({ extensionOids: [] }), intermediate, root])).rejects.toThrow(wrongPurposeError);

        const otherIntermediate = createCertificate({ name: 'Test Intermediate', issuer: root, ca: true });
        await expect(decode([createLeaf({ issuer: otherIntermediate }), otherIntermediate, root])).rejects.toThrow(wrongPurposeError);
    });

    test('was valid on the signing date', async () => {
        const invalidDateError = 'Certificate was not valid on the signing date';
        const past = { validFrom: new Date('2023-01-01T00:00:00Z'), validTo: new Date('2025-01-01T00:00:00Z') };
        const future = { validFrom: new Date('2030-01-01T00:00:00Z') };

        await expect(decode([createLeaf(past), intermediate, root])).rejects.toThrow(invalidDateError);
        await expect(decode([createLeaf(future), intermediate, root])).rejects.toThrow(invalidDateError);
        await expect(decode([createLeaf(past), intermediate, root], { ...transaction, signedDate: undefined })).rejects.toThrow(invalidDateError);
        await expect(decode([leaf, intermediate, root], { ...transaction, signedDate: 1e300 })).rejects.toThrow(invalidDateError);

        const pastIntermediate = createCertificate({ name: 'Test Intermediate', issuer: root, ca: true, extensionOids: [APPLE_WWDR_OID], ...past });
        await expect(decode([createLeaf({ issuer: pastIntermediate }), pastIntermediate, root])).rejects.toThrow(invalidDateError);
    });

    test('has readable certificates', async () => {
        const [, ...issuers] = toX5c(leaf, intermediate, root);
        await expect(verifyAndDecodeTransaction(signPayload(transaction, leaf.privateKey, ['bm90IGEgY2VydGlmaWNhdGU=', ...issuers]))).rejects.toThrow();
    });
});

describe('Signature', () => {
    test('belongs to the signing certificate', async () => {
        const jws = signPayload(transaction, createLeaf().privateKey, toX5c(leaf, intermediate, root));
        await expect(verifyAndDecodeTransaction(jws)).rejects.toThrow('signature verification failed');
    });

    test('covers the payload', async () => {
        const [header, , signature] = signPayload(transaction, leaf.privateKey, toX5c(leaf, intermediate, root)).split('.');
        const changed = Buffer.from(JSON.stringify({ ...transaction, originalTransactionId: '2000' })).toString('base64url');
        await expect(verifyAndDecodeTransaction([header, changed, signature].join('.'))).rejects.toThrow('signature verification failed');
    });
});
