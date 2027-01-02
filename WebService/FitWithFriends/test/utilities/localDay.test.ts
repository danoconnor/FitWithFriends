import { getLocalDay, getSummaryDay } from '../../utilities/localDay';

describe('getLocalDay', () => {
    test.each([
        ['evening in New York', '2026-12-29T19:30:00.000-0500', '2026-12-29'],
        ['last minute of the day in New York', '2026-12-29T23:59:59.999-0500', '2026-12-29'],
        ['first minute of the day in New York', '2026-12-30T00:00:00.000-0500', '2026-12-30'],
        ['summer evening in New York', '2026-07-04T20:15:00.000-0400', '2026-07-04'],
        ['before the clocks go back', '2026-11-01T01:30:00.000-0400', '2026-11-01'],
        ['evening after the clocks go back', '2026-11-01T19:30:00.000-0500', '2026-11-01'],
        ['afternoon in Honolulu', '2026-12-29T14:30:00.000-1000', '2026-12-29'],
        ['just after midnight in Berlin', '2026-12-29T00:30:00.000+0100', '2026-12-29'],
        ['early morning in India', '2026-12-29T05:00:00.000+0530', '2026-12-29'],
        ['morning in Kiribati, a day ahead of UTC', '2026-12-29T09:00:00.000+1400', '2026-12-29'],
        ['New Year\'s Eve', '2026-12-31T21:00:00.000-0800', '2026-12-31'],
        ['London in winter', '2026-12-29T23:30:00.000+0000', '2026-12-29'],
        ['offset with a colon', '2026-12-29T19:30:00-05:00', '2026-12-29'],
        ['no offset: the UTC day', '2026-12-30T00:30:00.000Z', '2026-12-30'],
        ['only a date', '2026-12-29', '2026-12-29'],
    ])('%s', (_name, text, expected) => {
        expect(getLocalDay(text, new Date(text))).toBe(expected);
    });
});

describe('getSummaryDay', () => {
    test.each([
        ['New York', '2026-12-29T00:00:00.000-0500', '2026-12-29'],
        ['Honolulu', '2026-12-29T00:00:00.000-1000', '2026-12-29'],
        ['Newfoundland, half an hour off', '2026-12-29T00:00:00.000-0330', '2026-12-29'],
        ['London in winter', '2026-12-29T00:00:00.000+0000', '2026-12-29'],
        ['London in summer', '2026-07-04T00:00:00.000+0100', '2026-07-04'],
        ['Berlin', '2026-12-29T00:00:00.000+0100', '2026-12-29'],
        ['Istanbul', '2026-12-29T00:00:00.000+0300', '2026-12-29'],
        ['Nepal, 45 minutes off', '2026-12-29T00:00:00.000+0545', '2026-12-29'],
        ['Tokyo', '2026-12-29T00:00:00.000+0900', '2026-12-29'],
        ['Kiribati, a day ahead of UTC', '2026-12-29T00:00:00.000+1400', '2026-12-29'],
        ['New Year\'s Day in Seoul', '2027-01-01T00:00:00.000+0900', '2027-01-01'],
        ['only a date', '2026-12-29', '2026-12-29'],
        ['no offset: the UTC day', '2026-12-29T00:00:00.000Z', '2026-12-29'],
    ])('start of the day in %s', (_name, text, expected) => {
        expect(getSummaryDay(text, new Date(text))).toBe(expected);
    });

    test.each([
        ['Berlin, clocks go forward', ['2026-03-28T00:00:00.000+0100', '2026-03-29T00:00:00.000+0100', '2026-03-30T00:00:00.000+0200']],
        ['Berlin, clocks go back', ['2026-10-24T00:00:00.000+0200', '2026-10-25T00:00:00.000+0200', '2026-10-26T00:00:00.000+0100']],
        ['New York, clocks go forward', ['2026-03-07T00:00:00.000-0500', '2026-03-08T00:00:00.000-0500', '2026-03-09T00:00:00.000-0400']],
        ['New York, clocks go back', ['2026-10-31T00:00:00.000-0400', '2026-11-01T00:00:00.000-0400', '2026-11-02T00:00:00.000-0500']],
        // Here the clocks skip midnight, so the day starts at 1 AM
        ['Beirut, clocks go forward', ['2026-03-28T00:00:00.000+0200', '2026-03-29T01:00:00.000+0300', '2026-03-30T00:00:00.000+0300']],
        ['Santiago, clocks go forward', ['2026-09-05T00:00:00.000-0400', '2026-09-06T01:00:00.000-0300', '2026-09-07T00:00:00.000-0300']],
    ])('each day keeps its own date: %s', (_name, texts) => {
        expect(texts.map(text => getSummaryDay(text, new Date(text)))).toEqual(texts.map(text => text.slice(0, 10)));
    });

    // Versions from before May 2026 sent midnight UTC of the day, written in the phone's time zone
    test.each([
        ['New York', '2026-04-17T20:00:00.000-0400'],
        ['Honolulu', '2026-04-17T14:00:00.000-1000'],
        ['London', '2026-04-18T01:00:00.000+0100'],
        ['Tokyo', '2026-04-18T09:00:00.000+0900'],
    ])('rings from an older app version in %s', (_name, text) => {
        expect(getSummaryDay(text, new Date(text))).toBe('2026-04-18');
    });
});
