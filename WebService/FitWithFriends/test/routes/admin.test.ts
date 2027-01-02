import * as TestSQL from '../testUtilities/sql/testQueries.queries';
import * as RequestUtilities from '../testUtilities/testRequestUtilities';
import * as CompetitionQueries from '../../sql/competitions.queries';
import { convertUserIdToBuffer } from '../../utilities/userHelpers';
import { CompetitionState } from '../../utilities/enums/CompetitionState';
import * as UserQueries from '../../sql/users.queries';
import { getBotRoster, getBotRosterSize, dateOnlyToUtcMidnight } from '../../utilities/botActivitySimulator';

/*
    Integration tests for the /admin routes
    These tests run against the actual server and database
*/

// Test user IDs 
const testUserId1 = Math.random().toString().slice(2, 8);
const testUserId2 = Math.random().toString().slice(2, 8);

// Data created during the tests that needs to be cleaned up after
var usersToCleanup: string[] = [];
var competitionsToCleanup: string[] = [];

function getTaskResult(response: any, taskName: string): string | undefined {
    return response.data?.tasks?.find((t: any) => t.name === taskName)?.result;
}

function getTaskWarning(response: any, taskName: string): string | undefined {
    return response.data?.warnings?.find((w: any) => w.name === taskName)?.warning;
}

// The bots that should be in a public competition by `now`, worked out the same way the server does
async function expectedBotsInCompetition(competitionId: string, now: Date): Promise<string[]> {
    const competition = (await TestSQL.getCompetition({ competitionId }))[0];
    const allBotIds = (await UserQueries.getBotUsers()).map(bot => bot.userId);
    return getBotRoster(competitionId, allBotIds, dateOnlyToUtcMidnight(competition.start_date))
        .filter(entry => entry.joinAt.getTime() <= now.getTime())
        .map(entry => entry.userId)
        .sort();
}

async function botsInCompetition(competitionId: string): Promise<string[]> {
    const allBotIds = new Set((await UserQueries.getBotUsers()).map(bot => bot.userId));
    const members = await TestSQL.getUsersInCompetition({ competitionId });
    return members.map(u => Buffer.from(u.user_id).toString('hex')).filter(id => allBotIds.has(id)).sort();
}

async function createBots(count: number, lastName: string): Promise<string[]> {
    const ids: string[] = [];
    for (let i = 0; i < count; i++) {
        const botId = crypto.randomUUID().replace(/-/g, '');
        await TestSQL.createBotUser({
            userId: convertUserIdToBuffer(botId),
            firstName: 'Bot',
            lastName: `${lastName}${i}`,
            maxActiveCompetitions: 1,
            isPro: false,
            createdDate: new Date()
        });
        ids.push(botId);
        usersToCleanup.push(botId);
    }
    return ids;
}

function getTaskError(response: any, taskName: string): { name: string; error: string; errorType: string } | undefined {
    return response.data?.errors?.find((e: any) => e.name === taskName);
}

beforeEach(async () => {
    try {
        // Create test users
        await TestSQL.createUser({
            userId: convertUserIdToBuffer(testUserId1),
            firstName: 'TestUser1',
            maxActiveCompetitions: 10,
            isPro: false,
            createdDate: new Date()
        });
        usersToCleanup.push(testUserId1);

        await TestSQL.createUser({
            userId: convertUserIdToBuffer(testUserId2),
            firstName: 'TestUser2',
            maxActiveCompetitions: 10,
            isPro: false,
            createdDate: new Date()
        });
        usersToCleanup.push(testUserId2);
    } catch (error) {
        console.log('Test setup failed: ' + error);
        throw error;
    }
});

afterEach(async () => {
    await Promise.all(usersToCleanup.map(userId => TestSQL.clearDataForUser({ userId: convertUserIdToBuffer(userId) })));
    await Promise.all(competitionsToCleanup.map(competitionId => TestSQL.clearDataForCompetition({ competitionId })));

    usersToCleanup = [];
    competitionsToCleanup = [];
});

describe('Admin authentication', () => {
    test('missing admin authorization returns 401', async () => {
        const response = await RequestUtilities.makePostRequest('admin/performDailyTasks', {});
        expect({ status: response.status, body: response.data }).toEqual(expect.objectContaining({ status: 401 }));
    });

    test('invalid admin authorization returns 401', async () => {
        const response = await RequestUtilities.makePostRequest('admin/performDailyTasks', {}, 'invalid_auth_token');
        expect({ status: response.status, body: response.data }).toEqual(expect.objectContaining({ status: 401 }));
    });
});

describe('performDailyTasks - processesRecentlyEndedCompetitions', () => {
    test('processes competitions that recently ended', async () => {
        const competitionId = crypto.randomUUID();
        const oneDayInFuture = new Date(Date.now() - 3 * 24 * 60 * 60 * 1000);
        const twoDaysInFuture = new Date(Date.now() - 2 * 24 * 60 * 60 * 1000);
        
        // Create a competition that ended yesterday but is still in NotStartedOrActive state
        await TestSQL.createCompetitionWithState({
            competitionId,
            displayName: 'Test Competition',
            startDate: oneDayInFuture,
            endDate: oneDayInFuture,
            adminUserId: convertUserIdToBuffer(testUserId1),
            accessToken: 'test-token',
            ianaTimezone: 'America/New_York',
            state: CompetitionState.NotStartedOrActive
        });
        competitionsToCleanup.push(competitionId);

        // Add users to the competition
        await TestSQL.addUserToCompetition({
            userId: convertUserIdToBuffer(testUserId1),
            competitionId
        });
        await TestSQL.addUserToCompetition({
            userId: convertUserIdToBuffer(testUserId2),
            competitionId
        });

        // Create push tokens for notifications
        await TestSQL.createPushToken({
            userId: convertUserIdToBuffer(testUserId1),
            pushToken: 'test-token-1',
            platform: 1,
            appInstallId: crypto.randomUUID()
        });
        await TestSQL.createPushToken({
            userId: convertUserIdToBuffer(testUserId2),
            pushToken: 'test-token-2',
            platform: 1,
            appInstallId: crypto.randomUUID()
        });

        // Run the admin task
        // Mock running it two days in the future so it picks up the contest that ended one day in the future as a recently ended contest
        // Do it this way to avoid conflicts with the 'handles multiple operations in single run' test when running concurrently
        const response = await RequestUtilities.makeAdminPostRequest('admin/performDailyTasks', {
            currentDate: twoDaysInFuture.toISOString()
        });
        expect({ status: response.status, body: response.data }).toEqual(expect.objectContaining({ status: 200 }));
        expect(response.data.errors).toHaveLength(0);
        expect(getTaskResult(response, 'processRecentlyEndedCompetitions')).toBe('Moved 1 competition(s) to processing state');

        // Verify the competition state was updated to ProcessingResults
        const competition = await TestSQL.getCompetition({ competitionId });
        expect(competition[0].state).toBe(CompetitionState.ProcessingResults);
    });

    test('does not process competitions that have not ended', async () => {
        const competitionId = crypto.randomUUID();
        const tomorrow = new Date(Date.now() + 24 * 60 * 60 * 1000);
        
        // Create a competition that ends tomorrow
        await TestSQL.createCompetitionWithState({
            competitionId,
            displayName: 'Future Competition',
            startDate: new Date(),
            endDate: tomorrow, // Ends tomorrow
            adminUserId: convertUserIdToBuffer(testUserId1),
            accessToken: 'test-token',
            ianaTimezone: 'America/New_York',
            state: CompetitionState.NotStartedOrActive
        });
        competitionsToCleanup.push(competitionId);

        // Run the admin task
        const response = await RequestUtilities.makeAdminPostRequest('admin/performDailyTasks', {});
        expect({ status: response.status, body: response.data }).toEqual(expect.objectContaining({ status: 200 }));
        expect(response.data.errors).toHaveLength(0);
        expect(getTaskResult(response, 'processRecentlyEndedCompetitions')).toBe('No competitions to process');

        // Verify the competition state was NOT changed
        const competition = await TestSQL.getCompetition({ competitionId });
        expect(competition[0].state).toBe(CompetitionState.NotStartedOrActive);
    });
});

describe('performDailyTasks - archiveCompetitions', () => {
    test('archives competitions in ProcessingResults state for over 24 hours', async () => {
        const competitionId = crypto.randomUUID();
        const twoDaysAgo = new Date(Date.now() - 2 * 24 * 60 * 60 * 1000);
        
        // Create a competition that has been in ProcessingResults state for over 24 hours
        await TestSQL.createCompetitionWithState({
            competitionId,
            displayName: 'Archive Competition',
            startDate: twoDaysAgo,
            endDate: twoDaysAgo, // Ended 2 days ago
            adminUserId: convertUserIdToBuffer(testUserId1),
            accessToken: 'test-token',
            ianaTimezone: 'America/New_York',
            state: CompetitionState.ProcessingResults
        });
        competitionsToCleanup.push(competitionId);

        // Add users to the competition  
        await TestSQL.addUserToCompetition({
            userId: convertUserIdToBuffer(testUserId1),
            competitionId
        });
        await TestSQL.addUserToCompetition({
            userId: convertUserIdToBuffer(testUserId2),
            competitionId
        });

        // Add activity data for scoring
        await TestSQL.insertActivitySummary({
            userId: convertUserIdToBuffer(testUserId1),
            date: twoDaysAgo,
            caloriesBurned: 500,
            caloriesGoal: 400,
            exerciseTime: 30,
            exerciseTimeGoal: 30,
            standTime: 12,
            standTimeGoal: 12
        });
        await TestSQL.insertActivitySummary({
            userId: convertUserIdToBuffer(testUserId2),
            date: twoDaysAgo,
            caloriesBurned: 300,
            caloriesGoal: 400,
            exerciseTime: 20,
            exerciseTimeGoal: 30,
            standTime: 8,
            standTimeGoal: 12
        });

        // Create push tokens for notifications
        await TestSQL.createPushToken({
            userId: convertUserIdToBuffer(testUserId1),
            pushToken: 'test-token-1',
            platform: 1,
            appInstallId: crypto.randomUUID()
        });
        await TestSQL.createPushToken({
            userId: convertUserIdToBuffer(testUserId2),
            pushToken: 'test-token-2',
            platform: 1,
            appInstallId: crypto.randomUUID()
        });

        // Run the admin task
        const response = await RequestUtilities.makeAdminPostRequest('admin/performDailyTasks', {});
        expect({ status: response.status, body: response.data }).toEqual(expect.objectContaining({ status: 200 }));
        expect(response.data.errors).toHaveLength(0);
        expect(getTaskResult(response, 'archiveCompetitions')).toContain('Archived 1 competition(s)');
        expect(getTaskWarning(response, 'archiveCompetitions')).toBeUndefined();

        // Verify the competition state was updated to Archived
        const competition = await TestSQL.getCompetition({ competitionId });
        expect(competition[0].state).toBe(CompetitionState.Archived);

        // Final points are frozen at archival (read by the per-user results notification)
        const members = await TestSQL.getUsersInCompetition({ competitionId });
        expect(members.every(m => m.final_points !== null)).toBe(true);
    });

    test('does not archive competitions in ProcessingResults state for less than 24 hours', async () => {
        const competitionId = crypto.randomUUID();
        const twelveHoursAgo = new Date(Date.now() - 12 * 60 * 60 * 1000);
        
        // Create a competition that has been in ProcessingResults state for only 12 hours
        await TestSQL.createCompetitionWithState({
            competitionId,
            displayName: 'Recent Processing Competition',
            startDate: twelveHoursAgo,
            endDate: twelveHoursAgo,
            adminUserId: convertUserIdToBuffer(testUserId1),
            accessToken: 'test-token',
            ianaTimezone: 'America/New_York',
            state: CompetitionState.ProcessingResults
        });
        competitionsToCleanup.push(competitionId);

        // Run the admin task
        const response = await RequestUtilities.makeAdminPostRequest('admin/performDailyTasks', {});
        expect({ status: response.status, body: response.data }).toEqual(expect.objectContaining({ status: 200 }));
        expect(response.data.errors).toHaveLength(0);
        expect(getTaskResult(response, 'archiveCompetitions')).toBe('No competitions to archive');

        // Verify the competition state was NOT changed
        const competition = await TestSQL.getCompetition({ competitionId });
        expect(competition[0].state).toBe(CompetitionState.ProcessingResults);
    });

    test('handles competitions with no users gracefully', async () => {
        const competitionId = crypto.randomUUID();
        const twoDaysAgo = new Date(Date.now() - 2 * 24 * 60 * 60 * 1000);
        
        // Create a competition with no users
        await TestSQL.createCompetitionWithState({
            competitionId,
            displayName: 'Empty Competition',
            startDate: twoDaysAgo,
            endDate: twoDaysAgo,
            adminUserId: convertUserIdToBuffer(testUserId1),
            accessToken: 'test-token',
            ianaTimezone: 'America/New_York',
            state: CompetitionState.ProcessingResults
        });
        competitionsToCleanup.push(competitionId);

        // Run the admin task (should not crash)
        const response = await RequestUtilities.makeAdminPostRequest('admin/performDailyTasks', {});
        expect({ status: response.status, body: response.data }).toEqual(expect.objectContaining({ status: 200 }));
        expect(response.data.errors).toHaveLength(0);
        expect(getTaskResult(response, 'archiveCompetitions')).toContain('Archived 1 competition(s)');

        // Competition should still be archived even with no users
        const competition = await TestSQL.getCompetition({ competitionId });
        expect(competition[0].state).toBe(CompetitionState.Archived);
    });

    test('archives even when a member has no registered push token', async () => {
        const competitionId = crypto.randomUUID();
        const twoDaysAgo = new Date(Date.now() - 2 * 24 * 60 * 60 * 1000);

        await TestSQL.createCompetitionWithState({
            competitionId,
            displayName: 'No Token Competition',
            startDate: twoDaysAgo,
            endDate: twoDaysAgo,
            adminUserId: convertUserIdToBuffer(testUserId1),
            accessToken: 'test-token',
            ianaTimezone: 'America/New_York',
            state: CompetitionState.ProcessingResults
        });
        competitionsToCleanup.push(competitionId);

        // Add a user with NO push token registered
        await TestSQL.addUserToCompetition({
            userId: convertUserIdToBuffer(testUserId1),
            competitionId
        });

        // Archival is independent of push delivery (which now happens per-user in
        // sendCompetitionNotifications), so it succeeds without warnings.
        const response = await RequestUtilities.makeAdminPostRequest('admin/performDailyTasks', {});
        expect({ status: response.status, body: response.data }).toEqual(expect.objectContaining({ status: 200 }));
        expect(response.data.errors).toHaveLength(0);
        expect(getTaskResult(response, 'archiveCompetitions')).toContain('Archived 1 competition(s)');
        expect(getTaskWarning(response, 'archiveCompetitions')).toBeUndefined();

        const competition = await TestSQL.getCompetition({ competitionId });
        expect(competition[0].state).toBe(CompetitionState.Archived);
    });
});

describe('performDailyTasks - sendCompetitionNotifications', () => {
    // Helpers -----------------------------------------------------------------

    // A competition whose end_date is the calendar day of `currentDate` is "ended"
    // (its midnight-UTC end_date is before currentDate) but not yet old enough to
    // archive (< 24h in processing), so it stays in whatever state we created it in.
    function recentlyEndedDate(currentDateIso: string): Date {
        return new Date(currentDateIso.slice(0, 10) + 'T00:00:00.000Z');
    }

    async function createNotificationCompetition(opts: {
        currentDateIso: string;
        state: CompetitionState;
        ianaTimezone?: string;
    }): Promise<string> {
        const competitionId = crypto.randomUUID();
        const endDate = recentlyEndedDate(opts.currentDateIso);
        await TestSQL.createCompetitionWithState({
            competitionId,
            displayName: 'Notification Competition',
            startDate: new Date(endDate.getTime() - 7 * 24 * 60 * 60 * 1000),
            endDate,
            adminUserId: convertUserIdToBuffer(testUserId1),
            accessToken: 'test-token-' + competitionId.slice(0, 8),
            ianaTimezone: opts.ianaTimezone ?? 'UTC',
            state: opts.state
        });
        competitionsToCleanup.push(competitionId);
        return competitionId;
    }

    async function addMember(competitionId: string, userId: string, opts?: { withToken?: boolean; timezone?: string; finalPoints?: number }) {
        await TestSQL.addUserToCompetition({ userId: convertUserIdToBuffer(userId), competitionId });
        if (opts?.withToken !== false) {
            await TestSQL.createPushToken({
                userId: convertUserIdToBuffer(userId),
                pushToken: 'tok-' + userId + '-' + competitionId.slice(0, 8),
                platform: 1,
                appInstallId: crypto.randomUUID()
            });
        }
        if (opts?.timezone) {
            await TestSQL.setUserPreferredTimezone({ userId: convertUserIdToBuffer(userId), preferredTimezone: opts.timezone });
        }
        if (opts?.finalPoints !== undefined) {
            await TestSQL.updateUserCompetitionFinalPoints({ userId: convertUserIdToBuffer(userId), competitionId, finalPoints: opts.finalPoints });
        }
    }

    async function memberFlags(competitionId: string, userId: string) {
        const rows = await TestSQL.getUsersInCompetition({ competitionId });
        const buf = convertUserIdToBuffer(userId);
        return rows.find(r => r.user_id.equals(buf))!;
    }

    // Mid-morning (08:30) and pre-dawn (02:00) instants in UTC
    const inWindowUtc = '2026-06-15T08:30:00.000Z';
    const outOfWindowUtc = '2026-06-15T02:00:00.000Z';

    // Tests -------------------------------------------------------------------

    test('sends the processing notification within the local morning window and marks the flag', async () => {
        const competitionId = await createNotificationCompetition({ currentDateIso: inWindowUtc, state: CompetitionState.ProcessingResults });
        await addMember(competitionId, testUserId1);

        const response = await RequestUtilities.makeAdminPostRequest('admin/performDailyTasks', { currentDate: inWindowUtc });
        expect(response.data.errors).toHaveLength(0);

        const flags = await memberFlags(competitionId, testUserId1);
        expect(flags.sent_processing_notification).toBe(true);
        expect(flags.sent_complete_notification).toBe(false);
    });

    test('does not send outside the local morning window', async () => {
        const competitionId = await createNotificationCompetition({ currentDateIso: outOfWindowUtc, state: CompetitionState.ProcessingResults });
        await addMember(competitionId, testUserId1);

        const response = await RequestUtilities.makeAdminPostRequest('admin/performDailyTasks', { currentDate: outOfWindowUtc });
        expect(response.data.errors).toHaveLength(0);

        const flags = await memberFlags(competitionId, testUserId1);
        expect(flags.sent_processing_notification).toBe(false);
    });

    test('respects each member\'s own timezone in the same run', async () => {
        // 23:30 UTC = 08:30 next day in Tokyo (+9, in window), 13:30 in Honolulu (-10, out of window)
        const currentDate = '2026-06-15T23:30:00.000Z';
        const competitionId = await createNotificationCompetition({ currentDateIso: currentDate, state: CompetitionState.ProcessingResults });
        await addMember(competitionId, testUserId1, { timezone: 'Asia/Tokyo' });
        await addMember(competitionId, testUserId2, { timezone: 'Pacific/Honolulu' });

        const response = await RequestUtilities.makeAdminPostRequest('admin/performDailyTasks', { currentDate });
        expect(response.data.errors).toHaveLength(0);

        expect((await memberFlags(competitionId, testUserId1)).sent_processing_notification).toBe(true);
        expect((await memberFlags(competitionId, testUserId2)).sent_processing_notification).toBe(false);
    });

    test('falls back to the competition timezone when a member has no preferred timezone', async () => {
        // 13:30 UTC is out of the UTC morning window, but in-window for the competition's New York tz (09:30 EDT)
        const currentDate = '2026-06-15T13:30:00.000Z';
        const competitionId = await createNotificationCompetition({ currentDateIso: currentDate, state: CompetitionState.ProcessingResults, ianaTimezone: 'America/New_York' });
        await addMember(competitionId, testUserId1); // no preferred timezone

        const response = await RequestUtilities.makeAdminPostRequest('admin/performDailyTasks', { currentDate });
        expect(response.data.errors).toHaveLength(0);

        expect((await memberFlags(competitionId, testUserId1)).sent_processing_notification).toBe(true);
    });

    test('sends the results notification for an archived competition and marks both flags', async () => {
        const competitionId = await createNotificationCompetition({ currentDateIso: inWindowUtc, state: CompetitionState.Archived });
        await addMember(competitionId, testUserId1, { finalPoints: 500 });
        await addMember(competitionId, testUserId2, { finalPoints: 300 });

        const response = await RequestUtilities.makeAdminPostRequest('admin/performDailyTasks', { currentDate: inWindowUtc });
        expect(response.data.errors).toHaveLength(0);

        const flags1 = await memberFlags(competitionId, testUserId1);
        expect(flags1.sent_complete_notification).toBe(true);
        expect(flags1.sent_processing_notification).toBe(true); // completing makes processing moot
        const flags2 = await memberFlags(competitionId, testUserId2);
        expect(flags2.sent_complete_notification).toBe(true);
    });

    test('skips the processing notification once the competition has archived (catch-up)', async () => {
        // Member never received the processing notification, but the competition is already archived
        const competitionId = await createNotificationCompetition({ currentDateIso: inWindowUtc, state: CompetitionState.Archived });
        await addMember(competitionId, testUserId1, { finalPoints: 100 });
        // sanity: both flags start false
        expect((await memberFlags(competitionId, testUserId1)).sent_processing_notification).toBe(false);

        const response = await RequestUtilities.makeAdminPostRequest('admin/performDailyTasks', { currentDate: inWindowUtc });
        expect(response.data.errors).toHaveLength(0);

        const flags = await memberFlags(competitionId, testUserId1);
        expect(flags.sent_complete_notification).toBe(true);
        expect(flags.sent_processing_notification).toBe(true);
    });

    test('does not mark the flag when delivery fails, so it retries next run', async () => {
        const competitionId = await createNotificationCompetition({ currentDateIso: inWindowUtc, state: CompetitionState.ProcessingResults });
        await addMember(competitionId, testUserId1, { withToken: false }); // no push token -> delivery fails

        const response = await RequestUtilities.makeAdminPostRequest('admin/performDailyTasks', { currentDate: inWindowUtc });
        expect(response.data.errors).toHaveLength(0);
        expect(getTaskWarning(response, 'sendCompetitionNotifications')).toContain('not delivered');

        expect((await memberFlags(competitionId, testUserId1)).sent_processing_notification).toBe(false);
    });

    test('does not notify bot users', async () => {
        const botUserId = Math.random().toString().slice(2, 8);
        await TestSQL.createBotUser({
            userId: convertUserIdToBuffer(botUserId),
            firstName: 'Bot',
            maxActiveCompetitions: 1,
            isPro: false,
            createdDate: new Date()
        });
        usersToCleanup.push(botUserId);

        const competitionId = await createNotificationCompetition({ currentDateIso: inWindowUtc, state: CompetitionState.ProcessingResults });
        await addMember(competitionId, testUserId1);
        await addMember(competitionId, botUserId);

        const response = await RequestUtilities.makeAdminPostRequest('admin/performDailyTasks', { currentDate: inWindowUtc });
        expect(response.data.errors).toHaveLength(0);

        expect((await memberFlags(competitionId, testUserId1)).sent_processing_notification).toBe(true);
        expect((await memberFlags(competitionId, botUserId)).sent_processing_notification).toBe(false);
    });

    test('does not re-send to a member already notified', async () => {
        const competitionId = await createNotificationCompetition({ currentDateIso: inWindowUtc, state: CompetitionState.ProcessingResults });
        await addMember(competitionId, testUserId1);
        await TestSQL.setNotificationFlags({ userId: convertUserIdToBuffer(testUserId1), competitionId, sentProcessing: true, sentComplete: false });

        const response = await RequestUtilities.makeAdminPostRequest('admin/performDailyTasks', { currentDate: inWindowUtc });
        expect(response.data.errors).toHaveLength(0);
        // The competition has no un-notified members, so nothing is sent
        expect(getTaskResult(response, 'sendCompetitionNotifications')).toBe('No competition notifications to send');

        const flags = await memberFlags(competitionId, testUserId1);
        expect(flags.sent_processing_notification).toBe(true);
    });
});

describe('performDailyTasks - deleteExpiredRefreshTokens', () => {
    test('deletes expired refresh tokens', async () => {
        const expiredDate = new Date(Date.now() - 24 * 60 * 60 * 1000); // 24 hours ago
        const futureDate = new Date(Date.now() + 24 * 60 * 60 * 1000);  // 24 hours from now

        // Create expired refresh token
        await TestSQL.createRefreshToken({
            refreshToken: 'expired-token',
            refreshTokenExpiresOn: expiredDate,
            userId: convertUserIdToBuffer(testUserId1),
            clientId: '6A773C32-5EB3-41C9-8036-B991B51F14F7'
        });

        // Create valid refresh token (should not be deleted)
        await TestSQL.createRefreshToken({
            refreshToken: 'valid-token',
            refreshTokenExpiresOn: futureDate,
            userId: convertUserIdToBuffer(testUserId2),
            clientId: '6A773C32-5EB3-41C9-8036-B991B51F14F7'
        });

        // Run the admin task
        const response = await RequestUtilities.makeAdminPostRequest('admin/performDailyTasks', {});
        expect({ status: response.status, body: response.data }).toEqual(expect.objectContaining({ status: 200 }));
        expect(response.data.errors).toHaveLength(0);
        expect(getTaskResult(response, 'deleteExpiredRefreshTokens')).toBe('Deleted expired refresh tokens');

        // Verify our specific tokens - expired token should be gone, valid token should remain
        const remainingTokens = await TestSQL.getRefreshTokens();
        const expiredTokenExists = remainingTokens.some(t => t.refresh_token === 'expired-token');
        const validTokenExists = remainingTokens.some(t => t.refresh_token === 'valid-token');
        
        expect(expiredTokenExists).toBe(false);
        expect(validTokenExists).toBe(true);
    });

    test('handles case with no expired tokens', async () => {
        const futureDate = new Date(Date.now() + 24 * 60 * 60 * 1000);

        // Create only valid refresh tokens
        await TestSQL.createRefreshToken({
            refreshToken: 'valid-token-1',
            refreshTokenExpiresOn: futureDate,
            userId: convertUserIdToBuffer(testUserId1),
            clientId: '6A773C32-5EB3-41C9-8036-B991B51F14F7'
        });
        await TestSQL.createRefreshToken({
            refreshToken: 'valid-token-2',
            refreshTokenExpiresOn: futureDate,
            userId: convertUserIdToBuffer(testUserId2),
            clientId: '6A773C32-5EB3-41C9-8036-B991B51F14F7'
        });

        // Run the admin task
        const response = await RequestUtilities.makeAdminPostRequest('admin/performDailyTasks', {});
        expect({ status: response.status, body: response.data }).toEqual(expect.objectContaining({ status: 200 }));
        expect(response.data.errors).toHaveLength(0);
        expect(getTaskResult(response, 'deleteExpiredRefreshTokens')).toBe('Deleted expired refresh tokens');

        // Verify our specific tokens still exist (should not be deleted)
        const remainingTokens = await TestSQL.getRefreshTokens();
        const validToken1Exists = remainingTokens.some(t => t.refresh_token === 'valid-token-1');
        const validToken2Exists = remainingTokens.some(t => t.refresh_token === 'valid-token-2');
        
        expect(validToken1Exists).toBe(true);
        expect(validToken2Exists).toBe(true);
    });
});

describe('performDailyTasks - createWeeklyPublicCompetition', () => {
    // Compute the upcoming Monday in UTC.
    // These are describe-scope constants so all tests in this block share the same reference dates.
    const setupNow = new Date();
    const setupDayOfWeek = setupNow.getUTCDay();
    const setupDaysUntilMonday = setupDayOfWeek === 1 ? 0 : (8 - setupDayOfWeek) % 7;
    const upcomingMondayUTC = new Date(setupNow);
    upcomingMondayUTC.setUTCDate(setupNow.getUTCDate() + setupDaysUntilMonday);
    upcomingMondayUTC.setUTCHours(0, 0, 0, 0);

    // An instant relative to the start of the upcoming Monday in UTC
    const fromMonday = (days: number, hours: number, minutes = 0) =>
        new Date(upcomingMondayUTC.getTime() + ((days * 24 + hours) * 60 + minutes) * 60 * 1000);

    // The server goes by the day in US Eastern, which is 4 or 5 hours behind UTC
    const thursdayFirstRun = fromMonday(-4, 5, 17);   // 12:17am or 1:17am Eastern on Thursday

    // The Monday date as the pg library will return it to the test worker.
    // pg deserializes a PostgreSQL `date` column as local midnight, so we construct
    // local midnight for the same calendar date as upcomingMondayUTC.
    const expectedMonday = new Date(
        upcomingMondayUTC.getUTCFullYear(),
        upcomingMondayUTC.getUTCMonth(),
        upcomingMondayUTC.getUTCDate()
    );

    beforeEach(async () => {
        // Clean up any competitions scheduled for the upcoming Monday that may have been
        // left over from a previous crashed test run.
        const publicComps = await CompetitionQueries.getPublicCompetitions({ activeState: CompetitionState.NotStartedOrActive });
        const upcomingWeekComps = publicComps.filter(c =>
            new Date(c.start_date).getTime() >= expectedMonday.getTime()
        );
        await Promise.all(upcomingWeekComps.map(c => TestSQL.clearDataForCompetition({ competitionId: c.competition_id })));
    });

    test.each([
        ['just after midnight on Thursday', thursdayFirstRun],
        ['on Friday', fromMonday(-3, 17)],
        ['on Saturday', fromMonday(-2, 17)],
        ['on Sunday', fromMonday(-1, 17)],
        ['on Sunday evening, already Monday in UTC', fromMonday(0, 2)],
        ['on Monday', fromMonday(0, 17)],
        ['on Monday evening, already Tuesday in UTC', fromMonday(1, 2)],
    ])('creates two public competitions for the coming Monday %s', async (_when, now) => {
        const response = await RequestUtilities.makeAdminPostRequest('admin/performDailyTasks', {
            currentDate: now.toISOString()
        });
        expect({ status: response.status, body: response.data }).toEqual(expect.objectContaining({ status: 200 }));
        expect(response.data.errors).toHaveLength(0);
        expect(getTaskResult(response, 'createWeeklyPublicCompetition')).toMatch(/^Created 2 weekly competitions starting /);

        const publicCompetitions = await CompetitionQueries.getPublicCompetitions({
            activeState: CompetitionState.NotStartedOrActive
        });
        const upcomingWeekComps = publicCompetitions.filter(c =>
            new Date(c.start_date).getTime() === expectedMonday.getTime()
        );
        expect(upcomingWeekComps).toHaveLength(2);
        upcomingWeekComps.forEach(c => competitionsToCleanup.push(c.competition_id));

        for (const competition of upcomingWeekComps) {
            const startDate = new Date(competition.start_date);
            expect(startDate.getDay()).toBe(1); // starts on Monday (local)

            const durationDays = (new Date(competition.end_date).getTime() - startDate.getTime()) / (24 * 60 * 60 * 1000);
            expect(durationDays).toBe(7);
        }

        // Both competitions should have different names (different templates)
        expect(upcomingWeekComps[0].display_name).not.toBe(upcomingWeekComps[1].display_name);
    });

    // These use the week before, so they're in the past and deleteExpiredRefreshTokens doesn't
    // delete tokens that other tests rely on.
    test.each([
        ['on Tuesday', fromMonday(-13, 17)],
        ['on Wednesday', fromMonday(-12, 17)],
        ['on Wednesday evening, already Thursday in UTC', fromMonday(-11, 2)],
    ])('does not create a competition %s', async (_when, now) => {
        const before = await CompetitionQueries.getPublicCompetitions({ activeState: CompetitionState.NotStartedOrActive });

        const response = await RequestUtilities.makeAdminPostRequest('admin/performDailyTasks', {
            currentDate: now.toISOString()
        });
        expect({ status: response.status, body: response.data }).toEqual(expect.objectContaining({ status: 200 }));
        expect(response.data.errors).toHaveLength(0);
        expect(getTaskResult(response, 'createWeeklyPublicCompetition')).toBe('Skipped: not Thursday through Monday');

        const after = await CompetitionQueries.getPublicCompetitions({ activeState: CompetitionState.NotStartedOrActive });
        expect(after.map(c => c.competition_id).sort()).toEqual(before.map(c => c.competition_id).sort());
    });

    test('creates next week\'s competitions while this week\'s are still running, and only once', async () => {
        const thisWeekId = crypto.randomUUID();
        const lastMonday = new Date(expectedMonday);
        lastMonday.setDate(expectedMonday.getDate() - 7);
        await TestSQL.createPublicCompetition({
            competitionId: thisWeekId,
            displayName: 'This Week\'s Challenge',
            startDate: lastMonday,
            endDate: expectedMonday,
            adminUserId: convertUserIdToBuffer(testUserId1),
            accessToken: 'test-access-token',
            ianaTimezone: 'UTC'
        });
        competitionsToCleanup.push(thisWeekId);

        const getNextWeekIds = async () => (await CompetitionQueries.getPublicCompetitions({ activeState: CompetitionState.NotStartedOrActive }))
            .filter(c => new Date(c.start_date).getTime() === expectedMonday.getTime())
            .map(c => c.competition_id)
            .sort();

        const thursday = await RequestUtilities.makeAdminPostRequest('admin/performDailyTasks', { currentDate: thursdayFirstRun.toISOString() });
        const created = await getNextWeekIds();
        competitionsToCleanup.push(...created);
        expect(getTaskResult(thursday, 'createWeeklyPublicCompetition')).toMatch(/^Created 2 weekly competitions starting /);
        expect(created).toHaveLength(2);

        // The runs after that leave them alone
        for (const now of [fromMonday(-4, 6, 17), fromMonday(-3, 17), fromMonday(0, 17)]) {
            const response = await RequestUtilities.makeAdminPostRequest('admin/performDailyTasks', { currentDate: now.toISOString() });
            expect(getTaskResult(response, 'createWeeklyPublicCompetition')).toBe('Skipped: competition for upcoming week already exists');
        }
        expect(await getNextWeekIds()).toEqual(created);
    });

    test('does not create a duplicate when a competition for the upcoming week already exists', async () => {
        const competitionId = crypto.randomUUID();
        // Use expectedMonday (local midnight) as startDate so pg serializes the correct calendar
        // date regardless of the test worker's timezone offset.
        const endDate = new Date(expectedMonday);
        endDate.setDate(expectedMonday.getDate() + 7);

        await TestSQL.createPublicCompetition({
            competitionId,
            displayName: 'Existing Weekly Challenge',
            startDate: expectedMonday,
            endDate,
            adminUserId: convertUserIdToBuffer(testUserId1),
            accessToken: 'test-access-token',
            ianaTimezone: 'UTC'
        });
        competitionsToCleanup.push(competitionId);

        const response = await RequestUtilities.makeAdminPostRequest('admin/performDailyTasks', {
            currentDate: thursdayFirstRun.toISOString()
        });
        expect({ status: response.status, body: response.data }).toEqual(expect.objectContaining({ status: 200 }));
        expect(response.data.errors).toHaveLength(0);
        expect(getTaskResult(response, 'createWeeklyPublicCompetition')).toBe('Skipped: competition for upcoming week already exists');

        const publicCompetitions = await CompetitionQueries.getPublicCompetitions({
            activeState: CompetitionState.NotStartedOrActive
        });
        const upcomingWeekComps = publicCompetitions.filter(c =>
            new Date(c.start_date).getTime() >= expectedMonday.getTime()
        );
        expect(upcomingWeekComps.length).toBe(1); // still only the one we pre-created
    });
});

describe('createBotUsers', () => {
    test('creates N bots and returns userIds in response', async () => {
        const response = await RequestUtilities.makeAdminPostRequest('admin/createBotUsers', { count: 3 });
        expect({ status: response.status, body: response.data }).toEqual(expect.objectContaining({ status: 200 }));
        expect(response.data.created).toBe(3);
        expect(response.data.userIds).toHaveLength(3);
        expect(response.data.total).toBe(3);

        // Track for cleanup
        for (const userId of response.data.userIds) {
            usersToCleanup.push(userId);
        }
    });

    test('enrolls new bots in existing active public competitions when they are on its roster', async () => {
        // A competition that started a few days ago, so every bot on its roster is due to have joined
        const competitionId = crypto.randomUUID();
        const fiveDaysAgo = new Date(Date.now() - 5 * 24 * 60 * 60 * 1000);
        const nextWeek = new Date(Date.now() + 7 * 24 * 60 * 60 * 1000);
        await TestSQL.createPublicCompetition({
            competitionId,
            displayName: 'Bot Enrollment Test',
            startDate: fiveDaysAgo,
            endDate: nextWeek,
            adminUserId: convertUserIdToBuffer(testUserId1),
            accessToken: 'test-token',
            ianaTimezone: 'UTC'
        });
        competitionsToCleanup.push(competitionId);

        const response = await RequestUtilities.makeAdminPostRequest('admin/createBotUsers', { count: 2 });
        expect({ status: response.status, body: response.data }).toEqual(expect.objectContaining({ status: 200 }));
        expect(response.data.created).toBe(2);

        const botUserIds: string[] = response.data.userIds;
        for (const userId of botUserIds) {
            usersToCleanup.push(userId);
        }

        const expected = await expectedBotsInCompetition(competitionId, new Date());
        expect(expected.length).toBeGreaterThan(0);
        expect(await botsInCompetition(competitionId)).toEqual(expected);
    });

    test('returns 400 when bot limit already reached', async () => {
        // Pre-create 100 bots
        const now = new Date();
        const botIds: string[] = [];
        for (let i = 0; i < 100; i++) {
            const userId = crypto.randomUUID().replace(/-/g, '');
            await TestSQL.createBotUser({
                userId: convertUserIdToBuffer(userId),
                firstName: 'Bot',
                lastName: 'User',
                maxActiveCompetitions: 1,
                isPro: false,
                createdDate: now
            });
            botIds.push(userId);
            usersToCleanup.push(userId);
        }

        const response = await RequestUtilities.makeAdminPostRequest('admin/createBotUsers', { count: 1 });
        expect({ status: response.status, body: response.data }).toEqual(expect.objectContaining({ status: 400 }));
    });

    test('returns 400 for count=0', async () => {
        const response = await RequestUtilities.makeAdminPostRequest('admin/createBotUsers', { count: 0 });
        expect({ status: response.status, body: response.data }).toEqual(expect.objectContaining({ status: 400 }));
    });

    test('returns 400 for count=-1', async () => {
        const response = await RequestUtilities.makeAdminPostRequest('admin/createBotUsers', { count: -1 });
        expect({ status: response.status, body: response.data }).toEqual(expect.objectContaining({ status: 400 }));
    });

    test('caps creation at remaining capacity', async () => {
        // Pre-create 98 bots
        const now = new Date();
        for (let i = 0; i < 98; i++) {
            const userId = crypto.randomUUID().replace(/-/g, '');
            await TestSQL.createBotUser({
                userId: convertUserIdToBuffer(userId),
                firstName: 'Bot',
                lastName: 'User',
                maxActiveCompetitions: 1,
                isPro: false,
                createdDate: now
            });
            usersToCleanup.push(userId);
        }

        const response = await RequestUtilities.makeAdminPostRequest('admin/createBotUsers', { count: 5 });
        expect({ status: response.status, body: response.data }).toEqual(expect.objectContaining({ status: 200 }));
        expect(response.data.created).toBe(2);
        expect(response.data.total).toBe(100);

        for (const userId of response.data.userIds) {
            usersToCleanup.push(userId);
        }
    });
});

describe('performDailyTasks - seedBotActivityData', () => {
    // Bots sleep at night, so pin "now" to set times of day on a recent past Wednesday (a past
    // date keeps the other daily tasks from acting early, and a Wednesday keeps the weekly
    // competition task, which runs Thursday through Monday, out of the way).
    const wednesday = new Date();
    wednesday.setUTCHours(0, 0, 0, 0);
    wednesday.setUTCDate(wednesday.getUTCDate() - 2);
    while (wednesday.getUTCDay() !== 3) wednesday.setUTCDate(wednesday.getUTCDate() - 1);
    const atUtc = (hours: number, minutes: number) =>
        new Date(wednesday.getTime() + (hours * 60 + minutes) * 60 * 1000).toISOString();
    // Eastern is UTC-5 or UTC-4, so these land at the same Eastern hour give or take one
    const afternoonEastern = atUtc(20, 17);   // ~3:17pm Eastern
    const morningEastern = atUtc(15, 17);     // ~10:17am Eastern
    const nightEastern = atUtc(8, 17);        // ~3:17am Eastern
    const lateEveningEastern = atUtc(27, 30); // 10:30pm or 11:30pm Eastern, still Wednesday all year
    test('returns "No bot users found" when none exist', async () => {
        const response = await RequestUtilities.makeAdminPostRequest('admin/performDailyTasks', {});
        expect({ status: response.status, body: response.data }).toEqual(expect.objectContaining({ status: 200 }));
        expect(response.data.errors).toHaveLength(0);
        expect(getTaskResult(response, 'seedBotActivityData')).toBe('No bot users found');
    });

    test('creates initial activity data for bots', async () => {
        const [botId1, botId2] = await createBots(2, 'Seed');

        const response = await RequestUtilities.makeAdminPostRequest('admin/performDailyTasks', { currentDate: afternoonEastern });
        expect({ status: response.status, body: response.data }).toEqual(expect.objectContaining({ status: 200 }));
        expect(response.data.errors).toHaveLength(0);
        expect(getTaskResult(response, 'seedBotActivityData')).toContain('Seeded activity data for 2 bot users');

        for (const botId of [botId1, botId2]) {
            const activity = await TestSQL.getActivitySummariesForUser({ userId: convertUserIdToBuffer(botId) });
            expect(activity.length).toBeGreaterThan(0);
            expect(activity[0].calories_burned).toBeGreaterThan(0);
            expect(activity[0].step_count).toBeGreaterThan(0);
            expect(activity[0].calories_goal).toBeGreaterThan(0);
        }
    });

    test('gives bots different goals and totals', async () => {
        const botIds = await createBots(12, 'Variety');

        const response = await RequestUtilities.makeAdminPostRequest('admin/performDailyTasks', { currentDate: afternoonEastern });
        expect(response.data.errors).toHaveLength(0);

        const rows = await Promise.all(botIds.map(async botId =>
            (await TestSQL.getActivitySummariesForUser({ userId: convertUserIdToBuffer(botId) }))[0]));
        expect(new Set(rows.map(r => r.calories_burned)).size).toBeGreaterThan(6);
        expect(new Set(rows.map(r => r.step_count)).size).toBeGreaterThan(6);
        expect(new Set(rows.map(r => r.calories_goal)).size).toBeGreaterThan(2);
    });

    test('seeds workouts in miles with believable durations', async () => {
        const botIds = await createBots(15, 'Workout');

        // Late in the evening, after most workouts have finished
        const response = await RequestUtilities.makeAdminPostRequest('admin/performDailyTasks', { currentDate: lateEveningEastern });
        expect(response.data.errors).toHaveLength(0);

        const workouts = (await Promise.all(botIds.map(botId =>
            TestSQL.getWorkoutsForUser({ userId: convertUserIdToBuffer(botId) })))).flat();

        // 15 bots on one day: some work out, many don't
        expect(workouts.length).toBeGreaterThan(0);
        expect(workouts.length).toBeLessThanOrEqual(30);

        for (const workout of workouts) {
            expect(workout.duration).toBeGreaterThanOrEqual(10 * 60);
            expect(workout.duration).toBeLessThanOrEqual(181 * 60);
            expect(workout.calories_burned).toBeGreaterThan(0);
            if (workout.distance === null) {
                expect(workout.unit).toBeNull();
            } else {
                expect(workout.unit).toBe(1); // miles, like real iOS clients
            }
        }
    });

    test('running again does not add the same workouts twice', async () => {
        const botIds = await createBots(15, 'WorkoutRepeat');
        const getWorkouts = async () => (await Promise.all(botIds.map(botId =>
            TestSQL.getWorkoutsForUser({ userId: convertUserIdToBuffer(botId) })))).flat();

        await RequestUtilities.makeAdminPostRequest('admin/performDailyTasks', { currentDate: lateEveningEastern });
        const first = await getWorkouts();
        expect(first.length).toBeGreaterThan(0);
        const response = await RequestUtilities.makeAdminPostRequest('admin/performDailyTasks', { currentDate: lateEveningEastern });
        expect(response.data.errors).toHaveLength(0);
        expect(await getWorkouts()).toEqual(first);
    });

    test('running again in the same hour does not add more activity', async () => {
        const [botId] = await createBots(1, 'Repeat');

        await RequestUtilities.makeAdminPostRequest('admin/performDailyTasks', { currentDate: afternoonEastern });
        const first = (await TestSQL.getActivitySummariesForUser({ userId: convertUserIdToBuffer(botId) }))[0];
        await RequestUtilities.makeAdminPostRequest('admin/performDailyTasks', { currentDate: afternoonEastern });
        const second = (await TestSQL.getActivitySummariesForUser({ userId: convertUserIdToBuffer(botId) }))[0];

        expect(second.calories_burned).toBe(first.calories_burned);
        expect(second.step_count).toBe(first.step_count);
        expect(second.stand_time).toBe(first.stand_time);
    });

    test('later in the day totals grow', async () => {
        const [botId] = await createBots(1, 'Later');

        await RequestUtilities.makeAdminPostRequest('admin/performDailyTasks', { currentDate: morningEastern });
        const morning = (await TestSQL.getActivitySummariesForUser({ userId: convertUserIdToBuffer(botId) }))[0];
        await RequestUtilities.makeAdminPostRequest('admin/performDailyTasks', { currentDate: afternoonEastern });
        const afternoon = (await TestSQL.getActivitySummariesForUser({ userId: convertUserIdToBuffer(botId) }))[0];

        expect(afternoon.calories_burned).toBeGreaterThan(morning.calories_burned);
        expect(afternoon.step_count).toBeGreaterThan(morning.step_count);
    });

    test('stand_time never exceeds the Eastern hour', async () => {
        const botIds = await createBots(10, 'Stand');

        const response = await RequestUtilities.makeAdminPostRequest('admin/performDailyTasks', { currentDate: afternoonEastern });
        expect(response.data.errors).toHaveLength(0);

        for (const botId of botIds) {
            const activity = await TestSQL.getActivitySummariesForUser({ userId: convertUserIdToBuffer(botId) });
            expect(activity.length).toBeGreaterThan(0);
            expect(activity[0].stand_time).toBeLessThanOrEqual(new Date(afternoonEastern).getHours()); // TZ=America/New_York in tests
        }
    });

    test('bots have no activity in the middle of the night', async () => {
        const botIds = await createBots(5, 'Night');

        const response = await RequestUtilities.makeAdminPostRequest('admin/performDailyTasks', { currentDate: nightEastern });
        expect(response.data.errors).toHaveLength(0);

        for (const botId of botIds) {
            const activity = await TestSQL.getActivitySummariesForUser({ userId: convertUserIdToBuffer(botId) });
            expect(activity.length).toBeGreaterThan(0);
            for (const row of activity) {
                expect(row.calories_burned).toBe(0);
                expect(row.step_count).toBe(0);
            }
        }
    });
});

describe('performDailyTasks - comprehensive integration', () => {
    test('handles multiple operations in single run', async () => {
        // Set up test data for all three operations
        
        // 1. Competition to process (recently ended)
        const processingCompetitionId = crypto.randomUUID();
        const yesterday = new Date(Date.now() - 24 * 60 * 60 * 1000);
        await TestSQL.createCompetitionWithState({
            competitionId: processingCompetitionId,
            displayName: 'Processing Competition',
            startDate: yesterday,
            endDate: yesterday,
            adminUserId: convertUserIdToBuffer(testUserId1),
            accessToken: 'test-token-1',
            ianaTimezone: 'America/New_York',
            state: CompetitionState.NotStartedOrActive
        });
        competitionsToCleanup.push(processingCompetitionId);

        // 2. Competition to archive (in processing for over 24 hours)
        const archiveCompetitionId = crypto.randomUUID();
        const twoDaysAgo = new Date(Date.now() - 2 * 24 * 60 * 60 * 1000);
        await TestSQL.createCompetitionWithState({
            competitionId: archiveCompetitionId,
            displayName: 'Archive Competition',
            startDate: twoDaysAgo,
            endDate: twoDaysAgo,
            adminUserId: convertUserIdToBuffer(testUserId1),
            accessToken: 'test-token-2',
            ianaTimezone: 'America/New_York',
            state: CompetitionState.ProcessingResults
        });
        competitionsToCleanup.push(archiveCompetitionId);

        // Add users to archive competition for scoring
        await TestSQL.addUserToCompetition({
            userId: convertUserIdToBuffer(testUserId1),
            competitionId: archiveCompetitionId
        });

        // Add activity data
        await TestSQL.insertActivitySummary({
            userId: convertUserIdToBuffer(testUserId1),
            date: twoDaysAgo,
            caloriesBurned: 500,
            caloriesGoal: 400,
            exerciseTime: 30,
            exerciseTimeGoal: 30,
            standTime: 12,
            standTimeGoal: 12
        });

        // 3. Expired refresh token
        const expiredDate = new Date(Date.now() - 24 * 60 * 60 * 1000);
        await TestSQL.createRefreshToken({
            refreshToken: 'expired-test-token',
            refreshTokenExpiresOn: expiredDate,
            userId: convertUserIdToBuffer(testUserId1),
            clientId: '6A773C32-5EB3-41C9-8036-B991B51F14F7'
        });

        // Run the admin task
        const response = await RequestUtilities.makeAdminPostRequest('admin/performDailyTasks', {});
        expect({ status: response.status, body: response.data }).toEqual(expect.objectContaining({ status: 200 }));
        expect(response.data.errors).toHaveLength(0);
        expect(getTaskResult(response, 'archiveCompetitions')).toContain('Archived 1 competition(s)');
        expect(getTaskResult(response, 'processRecentlyEndedCompetitions')).toBe('Moved 1 competition(s) to processing state');
        expect(getTaskResult(response, 'deleteExpiredRefreshTokens')).toBe('Deleted expired refresh tokens');
        expect(getTaskResult(response, 'createWeeklyPublicCompetition')).toBeDefined();

        // Verify all operations completed successfully
        
        // 1. Processing competition should be moved to ProcessingResults
        const processingComp = await TestSQL.getCompetition({ competitionId: processingCompetitionId });
        expect(processingComp[0].state).toBe(CompetitionState.ProcessingResults);

        // 2. Archive competition should be moved to Archived
        const archiveComp = await TestSQL.getCompetition({ competitionId: archiveCompetitionId });
        expect(archiveComp[0].state).toBe(CompetitionState.Archived);

        // 3. Expired refresh token should be deleted
        const remainingTokens = await TestSQL.getRefreshTokens();
        expect(remainingTokens.filter(t => t.refresh_token === 'expired-test-token')).toHaveLength(0);

        // Track any public competition created by createWeeklyPublicCompetition so afterEach can clean it up
        const createdPublicComps = await CompetitionQueries.getPublicCompetitions({ activeState: CompetitionState.NotStartedOrActive });
        createdPublicComps.forEach(c => competitionsToCleanup.push(c.competition_id));
    });
});

describe('performDailyTasks - createWeeklyPublicCompetition - bot enrollment', () => {
    // Re-derive the same reference dates used in the existing weekly competition tests
    const setupNow = new Date();
    const setupDayOfWeek = setupNow.getUTCDay();
    const setupDaysUntilMonday = setupDayOfWeek === 1 ? 0 : (8 - setupDayOfWeek) % 7;
    const upcomingMondayUTC = new Date(setupNow);
    upcomingMondayUTC.setUTCDate(setupNow.getUTCDate() + setupDaysUntilMonday);
    upcomingMondayUTC.setUTCHours(0, 0, 0, 0);

    // 12:17am or 1:17am Eastern on Thursday, when the competitions are first listed
    const thursdayFirstRun = new Date(upcomingMondayUTC.getTime() - (4 * 24 * 60 - (5 * 60 + 17)) * 60 * 1000);
    const sundayNoonUTC = new Date(upcomingMondayUTC.getTime() - 12 * 60 * 60 * 1000);

    const expectedMonday = new Date(
        upcomingMondayUTC.getUTCFullYear(),
        upcomingMondayUTC.getUTCMonth(),
        upcomingMondayUTC.getUTCDate()
    );

    beforeEach(async () => {
        // Clean up any competitions scheduled for the upcoming Monday
        const publicComps = await CompetitionQueries.getPublicCompetitions({ activeState: CompetitionState.NotStartedOrActive });
        const upcomingWeekComps = publicComps.filter(c =>
            new Date(c.start_date).getTime() >= expectedMonday.getTime()
        );
        await Promise.all(upcomingWeekComps.map(c => TestSQL.clearDataForCompetition({ competitionId: c.competition_id })));
    });

    test('enrolls existing bots in auto-created weekly competition', async () => {
        const now = new Date();
        const botId1 = crypto.randomUUID().replace(/-/g, '');
        const botId2 = crypto.randomUUID().replace(/-/g, '');
        await TestSQL.createBotUser({
            userId: convertUserIdToBuffer(botId1),
            firstName: 'Weekly',
            lastName: 'Bot1',
            maxActiveCompetitions: 1,
            isPro: false,
            createdDate: now
        });
        await TestSQL.createBotUser({
            userId: convertUserIdToBuffer(botId2),
            firstName: 'Weekly',
            lastName: 'Bot2',
            maxActiveCompetitions: 1,
            isPro: false,
            createdDate: now
        });
        usersToCleanup.push(botId1, botId2);

        const response = await RequestUtilities.makeAdminPostRequest('admin/performDailyTasks', {
            currentDate: thursdayFirstRun.toISOString()
        });
        expect({ status: response.status, body: response.data }).toEqual(expect.objectContaining({ status: 200 }));
        expect(response.data.errors).toHaveLength(0);
        expect(getTaskResult(response, 'createWeeklyPublicCompetition')).toMatch(/^Created 2 weekly competitions starting /);

        // Find the created competitions
        const publicCompetitions = await CompetitionQueries.getPublicCompetitions({
            activeState: CompetitionState.NotStartedOrActive
        });
        const upcomingWeekComps = publicCompetitions.filter(c =>
            new Date(c.start_date).getTime() === expectedMonday.getTime()
        );
        expect(upcomingWeekComps).toHaveLength(2);
        upcomingWeekComps.forEach(c => competitionsToCleanup.push(c.competition_id));

        // Each competition gets the bots on its own roster whose join time has come
        for (const competition of upcomingWeekComps) {
            const expected = await expectedBotsInCompetition(competition.competition_id, thursdayFirstRun);
            expect(await botsInCompetition(competition.competition_id)).toEqual(expected);
        }
    });

    test('weekly competitions start with only part of a varied share of bots', async () => {
        await createBots(60, 'Roster');

        const response = await RequestUtilities.makeAdminPostRequest('admin/performDailyTasks', {
            currentDate: thursdayFirstRun.toISOString()
        });
        expect(response.data.errors).toHaveLength(0);

        const publicCompetitions = await CompetitionQueries.getPublicCompetitions({
            activeState: CompetitionState.NotStartedOrActive
        });
        const upcomingWeekComps = publicCompetitions.filter(c =>
            new Date(c.start_date).getTime() === expectedMonday.getTime()
        );
        expect(upcomingWeekComps).toHaveLength(2);
        upcomingWeekComps.forEach(c => competitionsToCleanup.push(c.competition_id));

        const totalBots = (await UserQueries.getBotUsers()).length;
        const joinedThursday = new Map<string, number>();
        for (const competition of upcomingWeekComps) {
            const rosterSize = getBotRosterSize(competition.competition_id, totalBots);
            expect(rosterSize).toBeLessThan(totalBots);
            expect(rosterSize % 5).not.toBe(0);

            // On Thursday only part of the roster has joined; the rest join over the next few days
            const joined = await botsInCompetition(competition.competition_id);
            expect(joined.length).toBeGreaterThan(0);
            expect(joined.length).toBeLessThan(rosterSize);
            joinedThursday.set(competition.competition_id, joined.length);
        }

        // By Sunday, before the start, more have joined
        await RequestUtilities.makeAdminPostRequest('admin/performDailyTasks', {
            currentDate: sundayNoonUTC.toISOString()
        });
        for (const competition of upcomingWeekComps) {
            const joined = await botsInCompetition(competition.competition_id);
            expect(joined.length).toBeGreaterThan(joinedThursday.get(competition.competition_id)!);
            expect(joined).toEqual(await expectedBotsInCompetition(competition.competition_id, sundayNoonUTC));
        }
    });
});

describe('performDailyTasks - error response structure', () => {
    test('error entries include name, error message, and errorType fields', async () => {
        // An invalid currentDate causes pg to send an unparseable value to PostgreSQL,
        // which rejects it with a DatabaseError for any task that passes a date to the DB.
        const response = await RequestUtilities.makeAdminPostRequest('admin/performDailyTasks', {
            currentDate: 'not-a-valid-date'
        });

        expect({ status: response.status, body: response.data }).toEqual(expect.objectContaining({ status: 500 }));
        expect(Array.isArray(response.data.errors)).toBe(true);
        expect(response.data.errors.length).toBeGreaterThan(0);
        expect(Array.isArray(response.data.tasks)).toBe(true);

        for (const err of response.data.errors) {
            expect(err).toMatchObject({
                name: expect.any(String),
                error: expect.any(String),
                errorType: expect.any(String),
            });
        }

        const archiveError = getTaskError(response, 'archiveCompetitions');
        expect(archiveError).toBeDefined();
        expect(archiveError.errorType).toBe('DatabaseError');
    });

    test('seedBotActivityData error includes errorType when bot users exist', async () => {
        const botId = crypto.randomUUID().replace(/-/g, '');
        await TestSQL.createBotUser({
            userId: convertUserIdToBuffer(botId),
            firstName: 'Error',
            lastName: 'Bot',
            maxActiveCompetitions: 1,
            isPro: false,
            createdDate: new Date()
        });
        usersToCleanup.push(botId);

        const response = await RequestUtilities.makeAdminPostRequest('admin/performDailyTasks', {
            currentDate: 'not-a-valid-date'
        });

        expect({ status: response.status, body: response.data }).toEqual(expect.objectContaining({ status: 500 }));

        // With bot users present, Intl.DateTimeFormat throws RangeError on an invalid date
        const seedError = getTaskError(response, 'seedBotActivityData');
        expect(seedError).toBeDefined();
        expect(seedError).toMatchObject({
            name: 'seedBotActivityData',
            error: expect.any(String),
            errorType: 'RangeError',
        });
    });
});

describe('createPublicCompetition - bot enrollment', () => {
    test('enrolls the bots that are due to join a manually created public competition', async () => {
        const now = new Date();
        const botId1 = crypto.randomUUID().replace(/-/g, '');
        const botId2 = crypto.randomUUID().replace(/-/g, '');
        await TestSQL.createBotUser({
            userId: convertUserIdToBuffer(botId1),
            firstName: 'Public',
            lastName: 'Bot1',
            maxActiveCompetitions: 1,
            isPro: false,
            createdDate: now
        });
        await TestSQL.createBotUser({
            userId: convertUserIdToBuffer(botId2),
            firstName: 'Public',
            lastName: 'Bot2',
            maxActiveCompetitions: 1,
            isPro: false,
            createdDate: now
        });
        usersToCleanup.push(botId1, botId2);

        const tomorrow = new Date(Date.now() + 24 * 60 * 60 * 1000);
        const nextWeek = new Date(Date.now() + 7 * 24 * 60 * 60 * 1000);
        const response = await RequestUtilities.makeAdminPostRequest('admin/createPublicCompetition', {
            startDate: tomorrow.toISOString(),
            endDate: nextWeek.toISOString(),
            displayName: 'Bot Enrollment Test Competition',
            ianaTimezone: 'UTC',
            adminUserId: testUserId1
        });
        expect({ status: response.status, body: response.data }).toEqual(expect.objectContaining({ status: 200 }));
        const competitionId = response.data.competition_id;
        competitionsToCleanup.push(competitionId);

        // Only the bots on this competition's roster whose join time has come are in so far
        const enrolled = await botsInCompetition(competitionId);
        const expected = await expectedBotsInCompetition(competitionId, new Date());
        expect(enrolled).toEqual(expected);
        for (const botId of enrolled) {
            expect([botId1, botId2]).toContain(botId);
        }
    });

    test('persists scoringRules when provided', async () => {
        const tomorrow = new Date(Date.now() + 24 * 60 * 60 * 1000);
        const nextWeek = new Date(Date.now() + 7 * 24 * 60 * 60 * 1000);
        const response = await RequestUtilities.makeAdminPostRequest('admin/createPublicCompetition', {
            startDate: tomorrow.toISOString(),
            endDate: nextWeek.toISOString(),
            displayName: 'Public Distance Comp',
            ianaTimezone: 'UTC',
            adminUserId: testUserId1,
            scoringRules: { kind: 'workouts', metric: 'distance' },
        });
        expect({ status: response.status, body: response.data }).toEqual(expect.objectContaining({ status: 200 }));
        const competitionId = response.data.competition_id;
        competitionsToCleanup.push(competitionId);

        const rows = await TestSQL.getCompetition({ competitionId });
        expect(rows[0].scoring_rules).toEqual({ kind: 'workouts', metric: 'distance' });
    });

    test('rejects invalid scoringRules with 400', async () => {
        const tomorrow = new Date(Date.now() + 24 * 60 * 60 * 1000);
        const nextWeek = new Date(Date.now() + 7 * 24 * 60 * 60 * 1000);
        const response = await RequestUtilities.makeAdminPostRequest('admin/createPublicCompetition', {
            startDate: tomorrow.toISOString(),
            endDate: nextWeek.toISOString(),
            displayName: 'Bad Rules',
            ianaTimezone: 'UTC',
            adminUserId: testUserId1,
            scoringRules: { kind: 'daily', metric: 'potato' },
        });
        expect({ status: response.status, body: response.data }).toEqual(expect.objectContaining({ status: 400 }));
        expect(response.data.context).toContain('Invalid scoringRules');
    });
});
