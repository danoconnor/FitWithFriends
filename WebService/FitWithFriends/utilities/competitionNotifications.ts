import { parseScoringRules } from './competitionStandingsHelper';

/**
 * A text the app has in its own languages, named by its key in
 * Clients/iOS/FitWithFriends/FitWithFriends/Localizable.xcstrings.
 */
export interface AppText {
    key: string;
    args?: string[];
}

/**
 * The phone shows the app's own text. App versions from before the translations don't have it and
 * show the title and body, which are in English.
 */
export interface NotificationText {
    title: string;
    body: string;
    localizedTitle: AppText;
    localizedBody: AppText;
}

/** Sent the morning after a competition ends, while late activity can still change the results. */
export function processingNotification(competitionName: string): NotificationText {
    return {
        ...endedTitle(competitionName),
        body: 'The final results are being processed and will be posted tomorrow',
        localizedBody: { key: 'notification.processing.body' }
    };
}

/**
 * Sent once the results are final. Only ring competitions are scored in points, so the others
 * leave the score out. The app's English text uses the place in words, the other languages the number.
 */
export function resultsNotification(competitionName: string, place: number, score: number, scoringRules: unknown): NotificationText {
    const title = endedTitle(competitionName);
    const ordinal = englishOrdinal(place);
    if (parseScoringRules(scoringRules).kind !== 'rings') {
        return {
            ...title,
            body: `You came in ${ordinal} place!`,
            localizedBody: { key: 'notification.results.body', args: [String(place), ordinal] }
        };
    }

    const points = Math.round(score);
    return {
        ...title,
        body: `You came in ${ordinal} place with ${points} points!`,
        localizedBody: { key: 'notification.results.points.body', args: [String(place), String(points), ordinal] }
    };
}

/** People with the same score share a place, like in the app. */
export function placeForScore(score: number, allScores: number[]): number {
    return 1 + allScores.filter(other => other > score).length;
}

function endedTitle(competitionName: string): Pick<NotificationText, 'title' | 'localizedTitle'> {
    return {
        title: `The competition "${competitionName}" has ended!`,
        localizedTitle: { key: 'notification.ended.title', args: [competitionName] }
    };
}

function englishOrdinal(place: number): string {
    switch (place) {
        case 1: return 'first';
        case 2: return 'second';
        case 3: return 'third';
    }
    const isTeen = place % 100 >= 11 && place % 100 <= 13;
    const suffix = isTeen ? 'th' : (['th', 'st', 'nd', 'rd'][place % 10] ?? 'th');
    return `${place}${suffix}`;
}
