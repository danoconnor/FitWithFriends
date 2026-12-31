import { generateKeyPairSync, KeyObject, randomBytes, sign, X509Certificate } from 'crypto';

/*
    Issues throwaway certificates and signs App Store style data with them, so tests can cover
    what the server does with Apple's signed data without needing anything from Apple.
*/

export const APP_STORE_SIGNING_OID = '1.2.840.113635.100.6.11.1';
export const APPLE_WWDR_OID = '1.2.840.113635.100.6.2.1';

const ECDSA_WITH_SHA256_OID = '1.2.840.10045.4.3.2';
const COMMON_NAME_OID = '2.5.4.3';
const BASIC_CONSTRAINTS_OID = '2.5.29.19';

export interface TestCertificate {
    name: string;
    certificate: X509Certificate;
    privateKey: KeyObject;
}

export interface TestCertificateOptions {
    name: string;
    issuer?: TestCertificate; // Self-signed when missing
    ca?: boolean;
    extensionOids?: string[];
    validFrom?: Date;
    validTo?: Date;
}

export function createCertificate(options: TestCertificateOptions): TestCertificate {
    const { publicKey, privateKey } = generateKeyPairSync('ec', { namedCurve: 'P-256' });
    const signatureAlgorithm = sequence(objectId(ECDSA_WITH_SHA256_OID));

    const extensions = [
        ...(options.ca ? [sequence(objectId(BASIC_CONSTRAINTS_OID), element(0x04, sequence(element(0x01, Buffer.from([0xff])))))] : []),
        // Apple's marker extensions hold an ASN.1 NULL
        ...(options.extensionOids ?? []).map(oid => sequence(objectId(oid), element(0x04, element(0x05)))),
    ];

    const tbsCertificate = sequence(
        element(0xa0, element(0x02, Buffer.from([2]))), // Version 3
        element(0x02, Buffer.concat([Buffer.from([1]), randomBytes(8)])), // Serial number
        signatureAlgorithm,
        distinguishedName(options.issuer?.name ?? options.name),
        sequence(
            time(options.validFrom ?? new Date('2020-01-01T00:00:00Z')),
            time(options.validTo ?? new Date('2040-01-01T00:00:00Z')),
        ),
        distinguishedName(options.name),
        publicKey.export({ type: 'spki', format: 'der' }),
        ...(extensions.length > 0 ? [element(0xa3, sequence(...extensions))] : []),
    );

    const signature = sign('sha256', tbsCertificate, options.issuer?.privateKey ?? privateKey);
    const der = sequence(tbsCertificate, signatureAlgorithm, element(0x03, Buffer.from([0]), signature));
    return { name: options.name, certificate: new X509Certificate(der), privateKey };
}

export function toX5c(...certificates: TestCertificate[]): string[] {
    return certificates.map(({ certificate }) => certificate.raw.toString('base64'));
}

export function signPayload(payload: object, privateKey: KeyObject, x5c?: string[]): string {
    const encode = (value: object) => Buffer.from(JSON.stringify(value)).toString('base64url');
    const content = `${encode({ alg: 'ES256', x5c })}.${encode(payload)}`;
    const signature = sign('sha256', Buffer.from(content), { key: privateKey, dsaEncoding: 'ieee-p1363' });
    return `${content}.${signature.toString('base64url')}`;
}

function element(tag: number, ...content: Buffer[]): Buffer {
    const body = Buffer.concat(content);
    // DER wants the shortest length encoding
    const length = body.length < 0x80 ? [body.length]
        : body.length < 0x100 ? [0x81, body.length]
        : [0x82, body.length >> 8, body.length & 0xff];
    return Buffer.concat([Buffer.from([tag, ...length]), body]);
}

function sequence(...content: Buffer[]): Buffer {
    return element(0x30, ...content);
}

function objectId(oid: string): Buffer {
    const [first, second, ...rest] = oid.split('.').map(Number);
    const bytes = rest.flatMap(value => {
        const encoded = [value & 0x7f];
        for (let remaining = value >> 7; remaining > 0; remaining >>= 7) {
            encoded.unshift((remaining & 0x7f) | 0x80);
        }
        return encoded;
    });
    return element(0x06, Buffer.from([first * 40 + second, ...bytes]));
}

function distinguishedName(name: string): Buffer {
    return sequence(element(0x31, sequence(objectId(COMMON_NAME_OID), element(0x0c, Buffer.from(name)))));
}

function time(date: Date): Buffer {
    // UTCTime, YYMMDDHHMMSSZ
    return element(0x17, Buffer.from(date.toISOString().replace(/[-:T]|\.\d+/g, '').slice(2)));
}
