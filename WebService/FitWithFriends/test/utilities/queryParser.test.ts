import { lowercaseQueryParser } from '../../utilities/queryParser';

test('Adds lowercased names alongside the originals', () => {
    const result = lowercaseQueryParser('competitionToken=tok&competitionId=abc');
    expect(result['competitiontoken']).toBe('tok');
    expect(result['competitionid']).toBe('abc');
    expect(result['competitionToken']).toBe('tok');
    expect(result['competitionId']).toBe('abc');
});

test('Keeps lowercase params as they are', () => {
    expect(lowercaseQueryParser('timezone=America%2FNew_York')).toEqual({ timezone: 'America/New_York' });
});

test('Keeps repeated params as arrays', () => {
    expect(lowercaseQueryParser('Tag=a&Tag=b')['tag']).toEqual(['a', 'b']);
});

test('Empty query string gives an empty object', () => {
    expect(lowercaseQueryParser('')).toEqual({});
});
