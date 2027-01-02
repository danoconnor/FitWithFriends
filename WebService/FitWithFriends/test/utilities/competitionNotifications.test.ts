import { placeForScore, processingNotification, resultsNotification } from '../../utilities/competitionNotifications';

/*
    Tests the texts of the end-of-competition notifications
*/

test('Processing: names the app\'s texts and sends the English ones with them', () => {
    expect(processingNotification('Step Fest')).toEqual({
        title: 'The competition "Step Fest" has ended!',
        body: 'The final results are being processed and will be posted tomorrow',
        localizedTitle: { key: 'notification.ended.title', args: ['Step Fest'] },
        localizedBody: { key: 'notification.processing.body' }
    });
});

test('Results: ring competitions give the place and the points', () => {
    for (const scoringRules of [null, { kind: 'rings', dailyCap: 400 }]) {
        expect(resultsNotification('Ring Rumble', 2, 1474.25, scoringRules)).toEqual({
            title: 'The competition "Ring Rumble" has ended!',
            body: 'You came in second place with 1474 points!',
            localizedTitle: { key: 'notification.ended.title', args: ['Ring Rumble'] },
            localizedBody: { key: 'notification.results.points.body', args: ['2', '1474', 'second'] }
        });
    }
});

test('Results: competitions that aren\'t scored in points give only the place', () => {
    for (const scoringRules of [
        { kind: 'daily', metric: 'steps' },
        { kind: 'daily', metric: 'walkingRunningDistance' },
        { kind: 'workouts', metric: 'duration' }
    ]) {
        const notification = resultsNotification('Step Fest', 1, 84210, scoringRules);
        expect(notification.body).toBe('You came in first place!');
        expect(notification.localizedBody).toEqual({ key: 'notification.results.body', args: ['1', 'first'] });
    }
});

test.each([
    [1, 'first'], [2, 'second'], [3, 'third'], [4, '4th'], [10, '10th'], [11, '11th'], [12, '12th'], [13, '13th'],
    [20, '20th'], [21, '21st'], [22, '22nd'], [23, '23rd'], [24, '24th'], [101, '101st'], [111, '111th']
])('Results: place %i is "%s" in English', (place, ordinal) => {
    expect(resultsNotification('Step Fest', place, 0, { kind: 'daily', metric: 'steps' }).body).toBe(`You came in ${ordinal} place!`);
});

test('Place: people with the same score share a place', () => {
    const scores = [300, 500, 500, 100];
    expect(scores.map(score => placeForScore(score, scores))).toEqual([3, 1, 1, 4]);
});
