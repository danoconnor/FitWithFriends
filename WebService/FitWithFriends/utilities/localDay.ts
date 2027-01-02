'use strict';

/*
    Works out which calendar day something counts toward for the person it belongs to.

    The app sends times in the phone's time zone, e.g. "2026-12-29T19:30:00.000-0500", so the
    offset in the text says which day it was there. A Date alone has lost that.
*/

/**
 * The date on the person's own clock at this time, as YYYY-MM-DD. Text without an offset doesn't
 * say where the person was, so it gets the UTC day.
 */
export function getLocalDay(text: string, date: Date): string {
    const offset = /T.*([+-])(\d{2}):?(\d{2})$/.exec(text);
    const offsetMinutes = offset ? (offset[1] === '-' ? -1 : 1) * (Number(offset[2]) * 60 + Number(offset[3])) : 0;
    return new Date(date.getTime() + offsetMinutes * 60 * 1000).toISOString().split('T')[0];
}

/**
 * The day a daily activity summary is for, as YYYY-MM-DD. The app sends the start of that day on
 * the person's own clock.
 *
 * Versions from before May 2026 send the rings with midnight UTC of that day instead. In New York
 * that reads as 8 PM the evening before, so midnight UTC always means the UTC day. That's right
 * for newer versions too: their days only start at midnight UTC where that's the same date.
 */
export function getSummaryDay(text: string, date: Date): string {
    const utcTime = date.toISOString();
    return utcTime.endsWith('T00:00:00.000Z') ? utcTime.split('T')[0] : getLocalDay(text, date);
}
