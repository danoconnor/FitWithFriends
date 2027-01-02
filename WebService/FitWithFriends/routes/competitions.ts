'use strict';

import express = require('express');
const router = express.Router();
import * as cryptoHelpers from '../utilities/cryptoHelpers';
import { handleError } from '../utilities/errorHelpers';
import FWFErrorCodes from '../utilities/enums/FWFErrorCodes';
import * as ActivityDataQueries from '../sql/activityData.queries';
import * as CompetitionQueries from '../sql/competitions.queries';
import { Json } from '../sql/competitions.queries';
import * as UserQueries from '../sql/users.queries';
import { convertBufferToUserId, convertUserIdToBuffer } from '../utilities/userHelpers';
import {
    getCompetitionStandings,
    calculateRingsDailyPoints,
    calculateDailyMetricValue,
    calculateWorkoutMetricValue,
    parseScoringRules,
    validateScoringRulesInput,
    getScoringUnit,
    isCustomRule,
} from '../utilities/competitionStandingsHelper';
import { CompetitionState } from '../utilities/enums/CompetitionState';

const msPerDay = 1000 * 60 * 60 * 24;

// Returns a list of active public competitions with member counts
// Also includes the user's pro status and whether they are already a member of each competition
router.get('/public', function (req, res) {
    const userId = res.locals.oauth.token.user.id;
    const userIdBuffer = convertUserIdToBuffer(userId);

    Promise.all([
        CompetitionQueries.getPublicCompetitions({ activeState: CompetitionState.NotStartedOrActive }),
        UserQueries.getUserProStatus({ userId: userIdBuffer }),
        CompetitionQueries.getUsersCompetitions({ userId: userIdBuffer })
    ])
        .then(([publicCompetitions, proStatusResult, userCompetitions]) => {
            const isUserPro = proStatusResult.length > 0 && proStatusResult[0].is_pro;
            const userCompetitionIds = new Set(userCompetitions.map(c => c.competition_id));

            const competitions = publicCompetitions.map(competition => ({
                competitionId: competition.competition_id,
                displayName: competition.display_name,
                startDate: competition.start_date,
                endDate: competition.end_date,
                memberCount: competition.member_count,
                isUserMember: userCompetitionIds.has(competition.competition_id)
            }));

            res.json({
                competitions,
                isUserPro
            });
        })
        .catch(error => {
            handleError(error, 500, 'Error getting public competitions', res);
        });
});

// Join a public competition
// Requires the user to have an active Pro subscription
// Expects a competitionId in the request body
router.post('/joinPublic', function (req, res) {
    const competitionId: string = req.body['competitionId'];
    if (!competitionId) {
        handleError(null, 400, 'Missing required parameter competitionId', res);
        return;
    }

    const userId: string = res.locals.oauth.token.user.id;
    const userIdBuffer = convertUserIdToBuffer(userId);

    // Verify the competition exists and is public
    CompetitionQueries.getPublicCompetition({ competitionId })
        .then(result => {
            if (!result.length) {
                handleError(null, 404, 'Public competition not found', res);
                return;
            }

            const competition = result[0];

            // Verify competition is still active
            if (competition.state !== CompetitionState.NotStartedOrActive) {
                handleError(null, 400, 'Competition is no longer active', res);
                return;
            }

            // Check the user's pro status
            UserQueries.getUserProStatus({ userId: userIdBuffer })
                .then(proStatusResult => {
                    if (!proStatusResult.length || !proStatusResult[0].is_pro) {
                        handleError(null, 403, 'Pro subscription required to join public competitions', res, true, FWFErrorCodes.SubscriptionErrorCodes.ProSubscriptionRequired);
                        return;
                    }

                    // Add user to competition
                    CompetitionQueries.addUserToCompetition({ userId: userIdBuffer, competitionId })
                        .then((_result) => {
                            res.sendStatus(200);
                        })
                        .catch(error => {
                            handleError(error, 500, 'Error joining public competition', res);
                        });
                })
                .catch(error => {
                    handleError(error, 500, 'Error checking user pro status', res);
                });
        })
        .catch(error => {
            handleError(error, 500, 'Error finding public competition', res);
        });
});

// Returns the competitionIds that the currently authenticated user is a member of
router.get('/', function (req, res) {
    CompetitionQueries.getUsersCompetitions({ userId: convertUserIdToBuffer(res.locals.oauth.token.user.id) })
        .then(result => {
            const competitionIds = result.map(obj => obj.competition_id);
            res.json(competitionIds);
        })
        .catch(error => {
            handleError(error, 500, 'Error getting users competitions', res);
        });
});

// Create new competition. The currently authenticated user will become the admin for the competition.
// The request should have startDate, endDate, displayName, and timezone values.
// Optionally accepts scoringRules (a custom scoring config) - Pro required for any non-default rule.
router.post('/', async function (req, res) {
    const startDate = new Date(req.body['startDate']);
    const endDate = new Date(req.body['endDate']);
    const displayName: string = req.body['displayName'];
    const timezone: string = req.body['ianaTimezone'];
    const rawScoringRules: unknown = req.body['scoringRules'];

    if (!startDate || !endDate || !displayName || !timezone) {
        handleError(null, 400, 'Missing required parameter', res);
        return;
    }

    if (displayName.length > 255) {
        handleError(null, 400, 'Display name is too long', res);
        return;
    }

    if (isNaN(startDate.getTime()) || isNaN(endDate.getTime())) {
        handleError(null, 400, 'Invalid date format', res);
        return;
    }

    if (endDate < new Date()) {
        handleError(null, 400, 'End date must be in the future', res);
        return;
    }

    // Validate competition length - must be between one and 30 days
    const maxCompetitionLengthInDays = 30;
    const maxCompetitionLengthInMs = maxCompetitionLengthInDays * msPerDay;
    const competitionLengthInMs = endDate.getTime() - startDate.getTime();
    if (competitionLengthInMs < msPerDay || competitionLengthInMs > maxCompetitionLengthInMs) {
        handleError(null, 400, 'End date was not valid', res, true);
        return;
    }

    // Check that the timezone is valid so we don't blow up later
    if (!allIANATimezones.includes(timezone)) {
        handleError(null, 400, 'Timezone "' + timezone + '" is not in list of valid timezones', res, true);
        return;
    }

    // Validate scoring rules if provided
    if (rawScoringRules !== undefined && rawScoringRules !== null) {
        const validationError = validateScoringRulesInput(rawScoringRules);
        if (validationError) {
            handleError(null, 400, `Invalid scoringRules: ${validationError}`, res, true);
            return;
        }
    }

    const startDateUTC = new Date(startDate.toUTCString());
    const endDateUTC = new Date(endDate.toUTCString());
    const userId: string = res.locals.oauth.token.user.id;
    const userIdBuffer = convertUserIdToBuffer(userId);

    // Gate custom rules behind Pro: free users can only create default-rings competitions.
    // Kept in its own try so DB failures here don't get reported as a competition-limit error.
    if (rawScoringRules) {
        const parsedRule = parseScoringRules(rawScoringRules);
        if (isCustomRule(parsedRule)) {
            try {
                const proStatus = await UserQueries.getUserProStatus({ userId: userIdBuffer });
                if (!proStatus.length || !proStatus[0].is_pro) {
                    handleError(null, 403, 'Pro subscription required to create a competition with custom scoring rules',
                        res, true, FWFErrorCodes.SubscriptionErrorCodes.ProSubscriptionRequired);
                    return;
                }
            } catch (error) {
                handleError(error, 500, 'Error checking subscription status', res);
                return;
            }
        }
    }

    try {
        await validateCompetitionCountLimit(userId);
    } catch (error) {
        handleError(error, 400, 'User is not eligible to join a new competition', res, true, FWFErrorCodes.CompetitionErrorCodes.TooManyActiveCompetitions);
        return;
    }

    // Generate an access code for this competition so users can be added
    const accessToken = cryptoHelpers.getRandomToken();
    const competitionId = crypto.randomUUID();

    // Store the validated JSON as-is; `parseScoringRules` will normalise when reading.
    // Cast through Json — validateScoringRulesInput already enforced the shape upstream.
    const scoringRulesForDb: Json | null = (rawScoringRules !== undefined && rawScoringRules !== null) ? (rawScoringRules as Json) : null;

    try {
        await CompetitionQueries.createCompetition({
            startDate: startDateUTC,
            endDate: endDateUTC,
            displayName,
            adminUserId: userIdBuffer,
            accessToken,
            ianaTimezone: timezone,
            competitionId,
            scoringRules: scoringRulesForDb,
        });
        await CompetitionQueries.addUserToCompetition({ userId: userIdBuffer, competitionId });
        res.json({
            'competition_id': competitionId,
            'accessCode': accessToken,
        });
    } catch (error) {
        handleError(error, 500, 'Error creating competition', res);
    }
});

// Join existing competition endpoint - adds the currently authenticated user to the competition that matches the given token
// Expects a competition ID and competition access token in the request body
router.post('/join', function (req, res) {
    const accessToken: string = req.body['accessToken'];
    const competitionId: string = req.body['competitionId'];
    if (!accessToken || !competitionId) {
        handleError(null, 400, 'Missing required param', res);
        return;
    }

    // Find matching competition and validate access token
    CompetitionQueries.getCompetitionDescriptionDetails({ competitionAccessToken: accessToken, competitionId })
        .then((result) => {
            if (!result.length) {
                handleError(null, 404, 'Error finding competition', res);
                return;
            }

            // Check if the user has already hit their max number of active competitions
            const userId: string = res.locals.oauth.token.user.id;
            validateCompetitionCountLimit(userId).then(function () {
                // User is allowed to join a competition - add the user to the competition
                CompetitionQueries.addUserToCompetition({ userId: convertUserIdToBuffer(userId), competitionId })
                    .then((_result) => {
                        res.sendStatus(200);
                    })
                    .catch((error) => {
                        handleError(error, 500, 'Error adding user to competition', res);
                    });
            })
            .catch((error) => {
                handleError(error, 400, 'User is not able to join competition', res, true, FWFErrorCodes.CompetitionErrorCodes.TooManyActiveCompetitions);
            });
        })
        .catch((error) => {
            handleError(error, 500, 'Error finding competition', res);
        });
});

// Leave competition endpoint
// Expects a userId and a competitionId in the request body
// The user will be removed from the competition if the currently authenticated user matches the user to remove
// OR the currently authenticated user is the admin of the competition
router.post('/leave', function (req, res) {
    const targetUserId: string = req.body['userId'];
    const competitionId: string = req.body['competitionId'];
    if (!targetUserId || !competitionId) {
        handleError(null, 400, 'Missing required param', res);
        return;
    }

    // Get the admin user ID for the competition
    CompetitionQueries.getCompetition({ competitionId })
        .then(competitionResult => {
            if (!competitionResult.length) {
                handleError(null, 404, 'Could not find competition info', res);
                return;
            }

            const adminUserId = convertBufferToUserId(competitionResult[0].admin_user_id);
            if (targetUserId === adminUserId) {
                // If the admin user leaves the competition then nobody has the power
                // to add new users or delete the competition
                // So we do not allow the admin to leave the competition (they must delete the competition instead)
                handleError(null, 400, 'Admin user cannot leave competition', res);
                return;
            }

            const authenticatedUserId = res.locals.oauth.token.user.id;
            const isUserAdmin = authenticatedUserId === adminUserId;
            const isUserSelf = authenticatedUserId === targetUserId;
            
            // Admins can remove anyone, but normal users can only remove themselves
            const canRemoveTargetUser = isUserAdmin || isUserSelf;
            if (!canRemoveTargetUser) {
                handleError(null, 401, 'User is not authorized to remove target user', res);
                return;
            }

            // If the admin removes another user, the competition access token has to change so the removed
            // user cannot rejoin. It changes first: if it can't, nobody has been removed yet and the admin
            // can try again, instead of having removed someone whose invite link still works.
            const invalidateInviteLinks = isUserSelf
                ? Promise.resolve()
                : CompetitionQueries.updateCompetitionAccessToken({ competitionId, newAccessToken: cryptoHelpers.getRandomToken() });
            invalidateInviteLinks
                .then(() => {
                    CompetitionQueries.deleteUserFromCompetition({ userId: convertUserIdToBuffer(targetUserId), competitionId })
                        .then(_result => {
                            res.sendStatus(200);
                        })
                        .catch(error => {
                            handleError(error, 500, 'Error removing user from competition', res);
                        });
                })
                .catch(error => {
                    handleError(error, 500, 'Failed to update competition token before removing user', res);
                });
        })
        .catch(error => {
            handleError(error, 500, 'Error getting competition info', res);
        });
});

// Marks the end-of-competition notifications as satisfied for the authenticated
// user. The client calls this when it shows the end-of-competition screen, so the
// server doesn't also send the now-redundant push at the user's local 8am.
router.post('/:competitionId/notificationsSeen', function (req, res) {
    const competitionId: string = req.params['competitionId'];
    const userIdBuffer = convertUserIdToBuffer(res.locals.oauth.token.user.id);

    CompetitionQueries.isUserInCompetition({ userId: userIdBuffer, competitionId })
        .then(membership => {
            if (!membership.length || membership[0].count === 0) {
                handleError(null, 401, 'User is not a member of the competition', res);
                return;
            }

            CompetitionQueries.markCompleteNotificationSent({ userId: userIdBuffer, competitionId })
                .then(() => res.sendStatus(200))
                .catch(error => handleError(error, 500, 'Error marking competition notifications as seen', res));
        })
        .catch(error => handleError(error, 500, 'Error checking competition membership', res));
});

// Returns an overview of the given competition that contains a list of users and their current points for the competition
// The user must be a member of this competition in order to receive the data
//
// Expects a query param with the user's current timezone (to decide whether to show the competition as active or not)
router.get('/:competitionId/overview', function (req, res) {
    const timezoneParam = req.query['timezone']?.toString();
    const competitionId: string = req.params.competitionId;
    if (!timezoneParam || !allIANATimezones.includes(timezoneParam)) {
        handleError(null, 400, 'Invalid timezone query param: ' + timezoneParam, res);
        return;
    }

    // 1. Get the competition data and the users
    const userId = res.locals.oauth.token.user.id;
    Promise.all([
        UserQueries.getUsersInCompetition({ competitionId }),
        CompetitionQueries.getCompetition({ competitionId })
    ])
        .then(([usersCompetitionsResult, competitionsResult]) =>{
            if (!usersCompetitionsResult.length || !competitionsResult.length) {
                handleError(null, 404, 'Could not find competition info', res);
                return;
            }

            // 2. Check that the authenticated user is one of the members of this competition
            if (!usersCompetitionsResult.filter((row) => { return row.userId === userId }).length) {
                handleError(null, 401, 'User is not a member of the competition', res);
                return;
            }

            // 3. Calculate points for the activity data for all of the users in the competition in the competition date range
            const competitionInfo = competitionsResult[0];
            const isUserAdmin = userId === convertBufferToUserId(competitionInfo.admin_user_id);

            getCompetitionStandings(competitionInfo, usersCompetitionsResult, timezoneParam)
                .then(userPoints => {
                    const parsedRules = parseScoringRules(competitionInfo.scoring_rules);
                    res.json({
                        'competitionId': competitionInfo.competition_id,
                        'competitionName': competitionInfo.display_name,
                        'competitionStart': competitionInfo.start_date,
                        'competitionEnd': competitionInfo.end_date,
                        'competitionState': competitionInfo.state,
                        'isCompetitionProcessingResults': competitionInfo.state === CompetitionState.ProcessingResults,
                        'isUserAdmin': isUserAdmin,
                        'isPublic': competitionInfo.is_public,
                        'scoringRules': competitionInfo.scoring_rules ?? { kind: 'rings' },
                        'scoringUnit': getScoringUnit(parsedRules),
                        'currentResults': Object.values(userPoints)
                    });
                })
                .catch(error => {
                    handleError(error, 500, 'Error calculating results', res);
                });
        })
        .catch(error => {
            handleError(error, 500, 'Error getting competition info', res);
        });
});

// Returns the overview (scoring rules + live standings) for a PUBLIC competition.
// Unlike /overview, this does NOT require the caller to be a member, so the user can
// preview a public competition before deciding to join. Private competitions are never
// exposed here - the competition must have is_public = true.
//
// Expects a query param with the user's current timezone
router.get('/:competitionId/publicOverview', function (req, res) {
    const timezoneParam = req.query['timezone']?.toString();
    const competitionId: string = req.params.competitionId;
    if (!timezoneParam || !allIANATimezones.includes(timezoneParam)) {
        handleError(null, 400, 'Invalid timezone query param: ' + timezoneParam, res);
        return;
    }

    const userId = res.locals.oauth.token.user.id;
    Promise.all([
        UserQueries.getUsersInCompetition({ competitionId }),
        CompetitionQueries.getCompetition({ competitionId })
    ])
        .then(([usersCompetitionsResult, competitionsResult]) => {
            if (!competitionsResult.length) {
                handleError(null, 404, 'Could not find competition info', res);
                return;
            }

            // Only public competitions can be previewed by non-members. Treat private
            // competitions as not found so we never leak their existence or details.
            const competitionInfo = competitionsResult[0];
            if (!competitionInfo.is_public) {
                handleError(null, 404, 'Could not find competition info', res);
                return;
            }

            const isUserAdmin = userId === convertBufferToUserId(competitionInfo.admin_user_id);

            getCompetitionStandings(competitionInfo, usersCompetitionsResult, timezoneParam)
                .then(userPoints => {
                    const parsedRules = parseScoringRules(competitionInfo.scoring_rules);
                    res.json({
                        'competitionId': competitionInfo.competition_id,
                        'competitionName': competitionInfo.display_name,
                        'competitionStart': competitionInfo.start_date,
                        'competitionEnd': competitionInfo.end_date,
                        'competitionState': competitionInfo.state,
                        'isCompetitionProcessingResults': competitionInfo.state === CompetitionState.ProcessingResults,
                        'isUserAdmin': isUserAdmin,
                        'isPublic': competitionInfo.is_public,
                        'scoringRules': competitionInfo.scoring_rules ?? { kind: 'rings' },
                        'scoringUnit': getScoringUnit(parsedRules),
                        'currentResults': Object.values(userPoints)
                    });
                })
                .catch(error => {
                    handleError(error, 500, 'Error calculating results', res);
                });
        })
        .catch(error => {
            handleError(error, 500, 'Error getting competition info', res);
        });
});

// Returns the daily activity summaries and points for a specific user within a competition
// Both the requesting user and the target user must be members of the competition
// Only returns data within the competition's date range
//
// Expects a query param with the user's current timezone
router.get('/:competitionId/userDetails/:userId', function (req, res) {
    const timezoneParam = req.query['timezone']?.toString();
    const competitionId: string = req.params.competitionId;
    const targetUserId: string = req.params.userId;

    if (!timezoneParam || !allIANATimezones.includes(timezoneParam)) {
        handleError(null, 400, 'Invalid timezone query param: ' + timezoneParam, res);
        return;
    }

    const requestingUserId = res.locals.oauth.token.user.id;

    Promise.all([
        UserQueries.getUsersInCompetition({ competitionId }),
        CompetitionQueries.getCompetition({ competitionId })
    ])
        .then(([usersInCompetition, competitionsResult]) => {
            if (!usersInCompetition.length || !competitionsResult.length) {
                handleError(null, 404, 'Could not find competition info', res);
                return;
            }

            // Verify the requesting user is a member of the competition
            if (!usersInCompetition.filter((row) => { return row.userId === requestingUserId }).length) {
                handleError(null, 401, 'User is not a member of the competition', res);
                return;
            }

            // Verify the target user is a member of the competition
            const targetUser = usersInCompetition.find((row) => row.userId === targetUserId);
            if (!targetUser) {
                handleError(null, 404, 'Target user is not a member of the competition', res);
                return;
            }

            const competitionInfo = competitionsResult[0];
            const rules = parseScoringRules(competitionInfo.scoring_rules);
            const scoringUnit = getScoringUnit(rules);
            const targetUserIdBuffer = convertUserIdToBuffer(targetUserId);

            (async () => {
                try {
                    if (rules.kind === 'workouts') {
                        // Workouts-based rule: group this user's workouts by day and sum the metric
                        const workouts = await ActivityDataQueries.getWorkoutsForUsersInDateRange({
                            userIds: [targetUserIdBuffer],
                            startDate: competitionInfo.start_date,
                            endDate: competitionInfo.end_date,
                        });
                        const typeFilter = rules.activityTypes && rules.activityTypes.length > 0
                            ? new Set(rules.activityTypes)
                            : null;
                        const perDay = new Map<string, number>();
                        for (const w of workouts) {
                            if (typeFilter && !typeFilter.has(w.workout_type)) continue;
                            const key = w.start_date.toISOString().slice(0, 10);
                            perDay.set(key, (perDay.get(key) ?? 0) + calculateWorkoutMetricValue(w, rules));
                        }
                        const dailySummaries = Array.from(perDay.entries())
                            .sort(([a], [b]) => a.localeCompare(b))
                            .map(([dateStr, value]) => ({ date: new Date(dateStr), value, points: value }));
                        res.json({
                            userId: targetUserId,
                            firstName: targetUser.first_name,
                            lastName: targetUser.last_name,
                            competitionId: competitionInfo.competition_id,
                            scoringUnit,
                            dailySummaries,
                        });
                        return;
                    }

                    // Rings / daily rules: per-day values come from activity_summaries
                    const activitySummaries = await ActivityDataQueries.getActivitySummariesForUsers({
                        userIds: [targetUserIdBuffer],
                        startDate: competitionInfo.start_date,
                        endDate: competitionInfo.end_date,
                    });
                    const dailySummaries = activitySummaries.map(row => {
                        const value = rules.kind === 'rings'
                            ? calculateRingsDailyPoints(row, rules)
                            : calculateDailyMetricValue(row, rules);
                        return {
                            date: row.date,
                            caloriesBurned: row.calories_burned,
                            caloriesGoal: row.calories_goal,
                            exerciseTime: row.exercise_time,
                            exerciseTimeGoal: row.exercise_time_goal,
                            standTime: row.stand_time,
                            standTimeGoal: row.stand_time_goal,
                            stepCount: row.step_count,
                            distanceWalkingRunningMeters: row.distance_walking_running_meters,
                            value,
                            points: value,
                        };
                    });
                    res.json({
                        userId: targetUserId,
                        firstName: targetUser.first_name,
                        lastName: targetUser.last_name,
                        competitionId: competitionInfo.competition_id,
                        scoringUnit,
                        dailySummaries,
                    });
                } catch (error) {
                    handleError(error, 500, 'Error fetching activity data', res);
                }
            })();
        })
        .catch(error => {
            handleError(error, 500, 'Error getting competition info', res);
        });
});

// The most people to name in the description of a competition
const maxMembersInDescription = 10;

// Returns a description of the competition containing the name, dates, scoring rules, and who is in it
// The user does not need to be a member of the competition to get this info but they do need to have the competition access token
// Expects a competitionId and competitionAccessToken in the request body
router.post('/description', function (req, res) {
    const competitionId: string = req.body['competitionId'];
    const competitionToken: string = req.body['competitionAccessToken'];

    if (!competitionId || !competitionToken) {
        handleError(null, 400, 'Missing required param', res);
        return;
    }

    // The token decides whether the caller may see anything, so check it before looking up the rest
    CompetitionQueries.getCompetitionDescriptionDetails({ competitionId, competitionAccessToken: competitionToken })
        .then(descriptionResult => {
            if (!descriptionResult.length) {
                handleError(null, 404, 'Could not find competition info', res);
                return;
            }

            const adminUserIdBuffer = descriptionResult[0].admin_user_id;
            const adminUserId = convertBufferToUserId(adminUserIdBuffer);
            return Promise.all([
                CompetitionQueries.getCompetition({ competitionId }),
                UserQueries.getUsersInCompetition({ competitionId }),
                UserQueries.getUserName({ userId: adminUserIdBuffer })
            ])
                .then(([competitionsResult, members, adminNameResult]) => {
                    if (!competitionsResult.length || !members.length) {
                        handleError(null, 404, 'Could not find competition info', res);
                        return;
                    }

                    if (!adminNameResult.length) {
                        handleError(null, 500, 'Unexpected failure when looking up admin user info', res);
                        return;
                    }

                    const competitionInfo = competitionsResult[0];
                    // The admin comes first, since they usually sent the invite. The rest are in
                    // alphabetical order, so the list is the same each time.
                    const sortedMembers = members
                        .map(member => ({
                            userId: member.userId,
                            firstName: member.first_name,
                            lastName: member.last_name ?? ''
                        }))
                        .sort((a, b) =>
                            Number(b.userId === adminUserId) - Number(a.userId === adminUserId)
                            || a.firstName.localeCompare(b.firstName)
                            || a.lastName.localeCompare(b.lastName)
                            || a.userId.localeCompare(b.userId));

                    res.json({
                        'competitionName': competitionInfo.display_name,
                        'competitionStart': competitionInfo.start_date,
                        'competitionEnd': competitionInfo.end_date,
                        'numMembers': members.length,
                        'adminName': adminNameResult[0].first_name + ' ' + adminNameResult[0].last_name,
                        'adminUserId': adminUserId,
                        'scoringRules': competitionInfo.scoring_rules ?? { kind: 'rings' },
                        'members': sortedMembers.slice(0, maxMembersInDescription)
                    });
                });
        })
        .catch(error => {
            handleError(error, 500, 'Error getting description for competition', res);
        });
});

// Returns the competition access token for the given competition ID
// The authenticated user must be the admin of the competition to receive this data
router.get('/:competitionId/adminDetail', function (req, res) {
    const competitionId: string = req.params.competitionId;
    const userId: string = res.locals.oauth.token.user.id;
    CompetitionQueries.getCompetitionAdminDetails({ competitionId, adminUserId: convertUserIdToBuffer(userId) })
        .then(result => {
            if (!result.length) {
                handleError(null, 404, 'Competition not found or user is not admin', res);
                return;
            }

            const competitionInfo = result[0];
            res.json({
                'competitionAccessToken': competitionInfo.access_token,
                'competitionId': competitionInfo.competition_id
            });
        })
        .catch(error => {
            handleError(error, 500, 'Error getting competition admin info', res);
        });
});

// Deletes the given competition
// The authenticated user must the admin of the competition to perform this action
// The request body should have the competitionId to delete
router.post('/delete', function (req, res) {
    const competitionId: string = req.body['competitionId'];
    if (!competitionId) {
        handleError(null, 400, 'Missing required parameter competitionId', res);
        return;
    }

    // Confirm that the authenticated user is the admin
    const userId = res.locals.oauth.token.user.id;
    CompetitionQueries.getCompetitionAdminDetails({ competitionId, adminUserId: convertUserIdToBuffer(userId) })
        .then(result => {
            if (!result.length) {
                handleError(null, 404, 'Competition not found or user is not admin', res);
                return;
            }

            CompetitionQueries.deleteCompetition({ competitionId })
                .then(_result => {
                    res.sendStatus(200);
                })
                .catch(error => {
                    handleError(error, 500, 'Error deleting competition', res);
                });
        })
        .catch(error => {
            handleError(error, 500, 'Error getting competition admin info', res);
        });
});

export default router;

// Helper functions

// Checks that the user is under the max number of allowed active competitions
// Returns a Promise that will continue if the user user is allowed to join a new competition
// If the user cannot join a competition, then an error will be thrown
// Expects a hex-formated user ID as a parameter
function validateCompetitionCountLimit(userId: string): Promise<void> {
    // TODO: handle timezones for active competition count
    const currentDate = new Date();
    const userIdBuffer = convertUserIdToBuffer(userId);

    // Check if the user has already hit their max number of active competitions
    return new Promise<void>((resolve, reject) => {
        Promise.all([
            UserQueries.getUserMaxCompetitions({ userId: userIdBuffer }),
            CompetitionQueries.getNumberOfActiveCompetitionsForUser({ userId: userIdBuffer, currentDate })
        ]).then(([maxCompetitionResult, competitionCountResult]) => {
            if (!maxCompetitionResult.length || !competitionCountResult) {
                reject(new Error('Failed to query competition limit info'));
                return;
            }

            const maxAllowedCompetitions = maxCompetitionResult[0].max_active_competitions;
            const currentCompetitionCount = competitionCountResult[0].count;

            if (currentCompetitionCount >= maxAllowedCompetitions) {
                reject(new Error('Too many active or upcoming competitions'));
                return;
            }

            resolve();
        }).catch(error => {
            reject(error);
        });
    });
}

// A list of all valid IANA timezone names
// From https://stackoverflow.com/questions/38399465/how-to-get-list-of-all-timezones-in-javascript
const allIANATimezones = [
    'Europe/Andorra',
    'Asia/Dubai',
    'Asia/Kabul',
    'Europe/Tirane',
    'Asia/Yerevan',
    'Antarctica/Casey',
    'Antarctica/Davis',
    'Antarctica/DumontDUrville',
    'Antarctica/Mawson',
    'Antarctica/Palmer',
    'Antarctica/Rothera',
    'Antarctica/Syowa',
    'Antarctica/Troll',
    'Antarctica/Vostok',
    'America/Argentina/Buenos_Aires',
    'America/Argentina/Cordoba',
    'America/Argentina/Salta',
    'America/Argentina/Jujuy',
    'America/Argentina/Tucuman',
    'America/Argentina/Catamarca',
    'America/Argentina/La_Rioja',
    'America/Argentina/San_Juan',
    'America/Argentina/Mendoza',
    'America/Argentina/San_Luis',
    'America/Argentina/Rio_Gallegos',
    'America/Argentina/Ushuaia',
    'Pacific/Pago_Pago',
    'Europe/Vienna',
    'Australia/Lord_Howe',
    'Antarctica/Macquarie',
    'Australia/Hobart',
    'Australia/Currie',
    'Australia/Melbourne',
    'Australia/Sydney',
    'Australia/Broken_Hill',
    'Australia/Brisbane',
    'Australia/Lindeman',
    'Australia/Adelaide',
    'Australia/Darwin',
    'Australia/Perth',
    'Australia/Eucla',
    'Asia/Baku',
    'America/Barbados',
    'Asia/Dhaka',
    'Europe/Brussels',
    'Europe/Sofia',
    'Atlantic/Bermuda',
    'Asia/Brunei',
    'America/La_Paz',
    'America/Noronha',
    'America/Belem',
    'America/Fortaleza',
    'America/Recife',
    'America/Araguaina',
    'America/Maceio',
    'America/Bahia',
    'America/Sao_Paulo',
    'America/Campo_Grande',
    'America/Cuiaba',
    'America/Santarem',
    'America/Porto_Velho',
    'America/Boa_Vista',
    'America/Manaus',
    'America/Eirunepe',
    'America/Rio_Branco',
    'America/Nassau',
    'Asia/Thimphu',
    'Europe/Minsk',
    'America/Belize',
    'America/St_Johns',
    'America/Halifax',
    'America/Glace_Bay',
    'America/Moncton',
    'America/Goose_Bay',
    'America/Blanc-Sablon',
    'America/Toronto',
    'America/Nipigon',
    'America/Thunder_Bay',
    'America/Iqaluit',
    'America/Pangnirtung',
    'America/Atikokan',
    'America/Winnipeg',
    'America/Rainy_River',
    'America/Resolute',
    'America/Rankin_Inlet',
    'America/Regina',
    'America/Swift_Current',
    'America/Edmonton',
    'America/Cambridge_Bay',
    'America/Yellowknife',
    'America/Inuvik',
    'America/Creston',
    'America/Dawson_Creek',
    'America/Fort_Nelson',
    'America/Vancouver',
    'America/Whitehorse',
    'America/Dawson',
    'Indian/Cocos',
    'Europe/Zurich',
    'Africa/Abidjan',
    'Pacific/Rarotonga',
    'America/Santiago',
    'America/Punta_Arenas',
    'Pacific/Easter',
    'Asia/Shanghai',
    'Asia/Urumqi',
    'America/Bogota',
    'America/Costa_Rica',
    'America/Havana',
    'Atlantic/Cape_Verde',
    'America/Curacao',
    'Indian/Christmas',
    'Asia/Nicosia',
    'Asia/Famagusta',
    'Europe/Prague',
    'Europe/Berlin',
    'Europe/Copenhagen',
    'America/Santo_Domingo',
    'Africa/Algiers',
    'America/Guayaquil',
    'Pacific/Galapagos',
    'Europe/Tallinn',
    'Africa/Cairo',
    'Africa/El_Aaiun',
    'Europe/Madrid',
    'Africa/Ceuta',
    'Atlantic/Canary',
    'Europe/Helsinki',
    'Pacific/Fiji',
    'Atlantic/Stanley',
    'Pacific/Chuuk',
    'Pacific/Pohnpei',
    'Pacific/Kosrae',
    'Atlantic/Faroe',
    'Europe/Paris',
    'Europe/London',
    'Asia/Tbilisi',
    'America/Cayenne',
    'Africa/Accra',
    'Europe/Gibraltar',
    'America/Godthab',
    'America/Danmarkshavn',
    'America/Scoresbysund',
    'America/Thule',
    'Europe/Athens',
    'Atlantic/South_Georgia',
    'America/Guatemala',
    'Pacific/Guam',
    'Africa/Bissau',
    'America/Guyana',
    'Asia/Hong_Kong',
    'America/Tegucigalpa',
    'America/Port-au-Prince',
    'Europe/Budapest',
    'Asia/Jakarta',
    'Asia/Pontianak',
    'Asia/Makassar',
    'Asia/Jayapura',
    'Europe/Dublin',
    'Asia/Jerusalem',
    'Asia/Kolkata',
    'Indian/Chagos',
    'Asia/Baghdad',
    'Asia/Tehran',
    'Atlantic/Reykjavik',
    'Europe/Rome',
    'America/Jamaica',
    'Asia/Amman',
    'Asia/Tokyo',
    'Africa/Nairobi',
    'Asia/Bishkek',
    'Pacific/Tarawa',
    'Pacific/Enderbury',
    'Pacific/Kiritimati',
    'Asia/Pyongyang',
    'Asia/Seoul',
    'Asia/Almaty',
    'Asia/Qyzylorda',
    'Asia/Qostanay',
    'Asia/Aqtobe',
    'Asia/Aqtau',
    'Asia/Atyrau',
    'Asia/Oral',
    'Asia/Beirut',
    'Asia/Colombo',
    'Africa/Monrovia',
    'Europe/Vilnius',
    'Europe/Luxembourg',
    'Europe/Riga',
    'Africa/Tripoli',
    'Africa/Casablanca',
    'Europe/Monaco',
    'Europe/Chisinau',
    'Pacific/Majuro',
    'Pacific/Kwajalein',
    'Asia/Yangon',
    'Asia/Ulaanbaatar',
    'Asia/Hovd',
    'Asia/Choibalsan',
    'Asia/Macau',
    'America/Martinique',
    'Europe/Malta',
    'Indian/Mauritius',
    'Indian/Maldives',
    'America/Mexico_City',
    'America/Cancun',
    'America/Merida',
    'America/Monterrey',
    'America/Matamoros',
    'America/Mazatlan',
    'America/Chihuahua',
    'America/Ojinaga',
    'America/Hermosillo',
    'America/Tijuana',
    'America/Bahia_Banderas',
    'Asia/Kuala_Lumpur',
    'Asia/Kuching',
    'Africa/Maputo',
    'Africa/Windhoek',
    'Pacific/Noumea',
    'Pacific/Norfolk',
    'Africa/Lagos',
    'America/Managua',
    'Europe/Amsterdam',
    'Europe/Oslo',
    'Asia/Kathmandu',
    'Pacific/Nauru',
    'Pacific/Niue',
    'Pacific/Auckland',
    'Pacific/Chatham',
    'America/Panama',
    'America/Lima',
    'Pacific/Tahiti',
    'Pacific/Marquesas',
    'Pacific/Gambier',
    'Pacific/Port_Moresby',
    'Pacific/Bougainville',
    'Asia/Manila',
    'Asia/Karachi',
    'Europe/Warsaw',
    'America/Miquelon',
    'Pacific/Pitcairn',
    'America/Puerto_Rico',
    'Asia/Gaza',
    'Asia/Hebron',
    'Europe/Lisbon',
    'Atlantic/Madeira',
    'Atlantic/Azores',
    'Pacific/Palau',
    'America/Asuncion',
    'Asia/Qatar',
    'Indian/Reunion',
    'Europe/Bucharest',
    'Europe/Belgrade',
    'Europe/Kaliningrad',
    'Europe/Moscow',
    'Europe/Simferopol',
    'Europe/Kirov',
    'Europe/Astrakhan',
    'Europe/Volgograd',
    'Europe/Saratov',
    'Europe/Ulyanovsk',
    'Europe/Samara',
    'Asia/Yekaterinburg',
    'Asia/Omsk',
    'Asia/Novosibirsk',
    'Asia/Barnaul',
    'Asia/Tomsk',
    'Asia/Novokuznetsk',
    'Asia/Krasnoyarsk',
    'Asia/Irkutsk',
    'Asia/Chita',
    'Asia/Yakutsk',
    'Asia/Khandyga',
    'Asia/Vladivostok',
    'Asia/Ust-Nera',
    'Asia/Magadan',
    'Asia/Sakhalin',
    'Asia/Srednekolymsk',
    'Asia/Kamchatka',
    'Asia/Anadyr',
    'Asia/Riyadh',
    'Pacific/Guadalcanal',
    'Indian/Mahe',
    'Africa/Khartoum',
    'Europe/Stockholm',
    'Asia/Singapore',
    'America/Paramaribo',
    'Africa/Juba',
    'Africa/Sao_Tome',
    'America/El_Salvador',
    'Asia/Damascus',
    'America/Grand_Turk',
    'Africa/Ndjamena',
    'Indian/Kerguelen',
    'Asia/Bangkok',
    'Asia/Dushanbe',
    'Pacific/Fakaofo',
    'Asia/Dili',
    'Asia/Ashgabat',
    'Africa/Tunis',
    'Pacific/Tongatapu',
    'Europe/Istanbul',
    'America/Port_of_Spain',
    'Pacific/Funafuti',
    'Asia/Taipei',
    'Europe/Kiev',
    'Europe/Uzhgorod',
    'Europe/Zaporozhye',
    'Pacific/Wake',
    'America/New_York',
    'America/Detroit',
    'America/Kentucky/Louisville',
    'America/Kentucky/Monticello',
    'America/Indiana/Indianapolis',
    'America/Indiana/Vincennes',
    'America/Indiana/Winamac',
    'America/Indiana/Marengo',
    'America/Indiana/Petersburg',
    'America/Indiana/Vevay',
    'America/Chicago',
    'America/Indiana/Tell_City',
    'America/Indiana/Knox',
    'America/Menominee',
    'America/North_Dakota/Center',
    'America/North_Dakota/New_Salem',
    'America/North_Dakota/Beulah',
    'America/Denver',
    'America/Boise',
    'America/Phoenix',
    'America/Los_Angeles',
    'America/Anchorage',
    'America/Juneau',
    'America/Sitka',
    'America/Metlakatla',
    'America/Yakutat',
    'America/Nome',
    'America/Adak',
    'Pacific/Honolulu',
    'America/Montevideo',
    'Asia/Samarkand',
    'Asia/Tashkent',
    'America/Caracas',
    'Asia/Ho_Chi_Minh',
    'Pacific/Efate',
    'Pacific/Wallis',
    'Pacific/Apia',
    'Africa/Johannesburg',
    'UTC',
    'GMT'
];