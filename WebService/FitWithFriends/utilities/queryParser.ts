import * as querystring from 'querystring';

/**
 * Express "query parser" that also exposes every query param under its lowercased
 * name, so routes can read `req.query['competitionid']` whether the link said
 * `competitionId` or `competitionid`.
 *
 * Express 5 made `req.query` a getter that re-parses the URL on every access, so the
 * old approach (a middleware that wrote lowercased keys onto `req.query`) silently
 * stopped working: the writes were thrown away. That broke the competition invite
 * links the iOS app shares, which use camelCase params. Doing the lowercasing inside
 * the parser itself survives the re-parse.
 *
 * Parsing matches Express 5's default "simple" parser (Node's querystring).
 */
export function lowercaseQueryParser(queryString: string): Record<string, string | string[] | undefined> {
    const parsed = querystring.parse(queryString);
    const result: Record<string, string | string[] | undefined> = {};
    for (const key of Object.keys(parsed)) {
        result[key] = parsed[key];
    }
    // Lowercased names win over a differently-cased duplicate, matching the old middleware.
    for (const key of Object.keys(parsed)) {
        result[key.toLowerCase()] = parsed[key];
    }
    return result;
}
