'use strict';

import { X509Certificate } from 'crypto';

// Apple's root certificates for App Store
// The JWS x5c header contains the certificate chain which must be verified against Apple's root CA
const APPLE_ROOT_CA_G3_URL = 'https://www.apple.com/certificateauthority/AppleRootCA-G3.cer';

// Apple marks the certificates that take part in App Store signing with these extensions
// https://developer.apple.com/documentation/appstoreserverapi/jwsdecodedheader
const APP_STORE_SIGNING_EXTENSION = encodeOid('1.2.840.113635.100.6.11.1');
const APPLE_WWDR_INTERMEDIATE_EXTENSION = encodeOid('1.2.840.113635.100.6.2.1');

let cachedAppleRootCertificate: X509Certificate | null = null;

async function getAppleRootCertificate(): Promise<X509Certificate> {
    if (cachedAppleRootCertificate) {
        return cachedAppleRootCertificate;
    }

    const response = await fetch(APPLE_ROOT_CA_G3_URL);
    if (!response.ok) {
        throw new Error(`Failed to fetch Apple root certificate: ${response.status}`);
    }

    // Parse before caching, so that a bad download is retried next time instead of being kept
    cachedAppleRootCertificate = new X509Certificate(Buffer.from(await response.arrayBuffer()));
    return cachedAppleRootCertificate;
}

export interface TransactionPayload {
    originalTransactionId: string;
    transactionId: string;
    productId: string;
    bundleId: string;
    expiresDate: number | undefined; // Unix timestamp in milliseconds
    type: string;
    environment: string;
}

export interface NotificationPayload {
    notificationType: string;
    subtype: string | undefined;
    data: {
        signedTransactionInfo: string;
        signedRenewalInfo: string;
    };
    environment: string;
}

/**
 * Verifies and decodes a StoreKit 2 signed transaction JWS.
 * Validates the certificate chain against Apple's root CA.
 */
export async function verifyAndDecodeTransaction(signedTransactionJWS: string): Promise<TransactionPayload> {
    const payload = await verifyAppleJWS(signedTransactionJWS);

    const transactionInfo = payload as Record<string, unknown>;
    return {
        originalTransactionId: transactionInfo.originalTransactionId as string,
        transactionId: transactionInfo.transactionId as string,
        productId: transactionInfo.productId as string,
        bundleId: transactionInfo.bundleId as string,
        expiresDate: transactionInfo.expiresDate as number | undefined,
        type: transactionInfo.type as string,
        environment: transactionInfo.environment as string,
    };
}

/**
 * Verifies and decodes an App Store Server Notification V2 signed payload.
 */
export async function verifyAndDecodeNotification(signedPayload: string): Promise<NotificationPayload> {
    const payload = await verifyAppleJWS(signedPayload);

    const notification = payload as Record<string, unknown>;
    const data = notification.data as Record<string, unknown>;
    return {
        notificationType: notification.notificationType as string,
        subtype: notification.subtype as string | undefined,
        data: {
            signedTransactionInfo: data.signedTransactionInfo as string,
            signedRenewalInfo: data.signedRenewalInfo as string,
        },
        environment: notification.environment as string,
    };
}

/**
 * Core JWS verification function.
 * Follows the same steps as Apple's App Store Server Library: the x5c certificate chain has to lead to
 * Apple's root CA and be meant for App Store signing, the signature has to match the chain's signing
 * certificate, and the certificates have to have been valid when Apple signed the data.
 */
async function verifyAppleJWS(jws: string): Promise<Record<string, unknown>> {
    const jose = await import('jose');

    const { x5c } = jose.decodeProtectedHeader(jws);
    if (!Array.isArray(x5c)) {
        throw new Error('JWS does not contain x5c certificate chain');
    }

    const chain = verifyCertificateChain(x5c, await getAppleRootCertificate());

    // The first certificate in the chain is the signing certificate
    const { payload } = await jose.jwtVerify(jws, chain[0].publicKey, {
        algorithms: ['ES256'],
    });

    // The app can send a transaction again long after Apple signed it, so an expired certificate is fine
    // as long as it was valid on the signing date. That date is part of the payload verified above.
    const signedDate = typeof payload.signedDate === 'number' ? new Date(payload.signedDate) : new Date();
    verifyValidityDates(chain, signedDate);

    return payload as Record<string, unknown>;
}

/**
 * Verifies that the x5c header is the chain Apple documents for App Store signed data:
 * signing certificate, Apple WWDR intermediate, Apple root, each issued by the next one.
 * Returns the certificates in the same order. Does not check their validity dates.
 */
export function verifyCertificateChain(x5c: string[], appleRoot: X509Certificate): X509Certificate[] {
    if (x5c.length !== 3) {
        throw new Error('Unexpected certificate chain length');
    }

    // The root in the header is not used: only the copy we got from Apple is trusted
    const [leaf, intermediate] = x5c.slice(0, 2).map(certificate => new X509Certificate(Buffer.from(certificate, 'base64')));

    if (!isIssuedBy(intermediate, appleRoot)) {
        throw new Error('Certificate chain does not lead to Apple root CA');
    }

    if (!isIssuedBy(leaf, intermediate)) {
        throw new Error('Certificate chain is broken');
    }

    if (!hasExtension(intermediate, APPLE_WWDR_INTERMEDIATE_EXTENSION) || !hasExtension(leaf, APP_STORE_SIGNING_EXTENSION)) {
        throw new Error('Certificate chain is not meant for App Store signing');
    }

    return [leaf, intermediate, appleRoot];
}

function isIssuedBy(certificate: X509Certificate, issuer: X509Certificate): boolean {
    return issuer.ca && certificate.checkIssued(issuer) && certificate.verify(issuer.publicKey);
}

function verifyValidityDates(chain: X509Certificate[], date: Date): void {
    for (const certificate of chain) {
        // Written so that an invalid date fails the check
        if (!(date >= new Date(certificate.validFrom) && date <= new Date(certificate.validTo))) {
            throw new Error('Certificate was not valid on the signing date');
        }
    }
}

/**
 * Whether the certificate has an extension with the given encoded OID.
 * X509Certificate doesn't expose custom extensions, so this walks the certificate's DER structure:
 * Certificate > TBSCertificate > [3] > Extensions > Extension > OID
 */
function hasExtension(certificate: X509Certificate, oid: Buffer): boolean {
    const [certificateSequence] = readDerElements(certificate.raw);
    const [tbsCertificate] = readDerElements(certificateSequence.content);
    const wrapper = readDerElements(tbsCertificate.content).find(element => element.tag === 0xa3);
    if (!wrapper) {
        return false;
    }

    const [extensions] = readDerElements(wrapper.content);
    return readDerElements(extensions.content).some(extension => {
        const [extensionId] = readDerElements(extension.content);
        return extensionId.tag === 0x06 && extensionId.content.equals(oid);
    });
}

function readDerElements(der: Buffer): { tag: number; content: Buffer }[] {
    const elements = [];
    let offset = 0;
    while (offset < der.length) {
        const tag = der.readUInt8(offset);
        let length = der.readUInt8(offset + 1);
        offset += 2;

        // Lengths of 128 and up are stored in the following bytes, and the low bits say how many
        if (length > 0x80) {
            const lengthBytes = length & 0x7f;
            length = der.readUIntBE(offset, lengthBytes);
            offset += lengthBytes;
        }

        if (offset + length > der.length) {
            throw new Error('Malformed certificate');
        }

        elements.push({ tag, content: der.subarray(offset, offset + length) });
        offset += length;
    }

    return elements;
}

function encodeOid(oid: string): Buffer {
    const [first, second, ...rest] = oid.split('.').map(Number);
    const bytes = [first * 40 + second];
    for (let value of rest) {
        const encoded = [value & 0x7f];
        while ((value >>= 7) > 0) {
            encoded.unshift((value & 0x7f) | 0x80);
        }
        bytes.push(...encoded);
    }

    return Buffer.from(bytes);
}
