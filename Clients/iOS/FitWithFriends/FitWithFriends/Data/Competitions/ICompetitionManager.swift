import Combine
import Foundation

/// Where the latest load of the user's competitions stands.
enum OverviewsLoadState: Equatable {
    /// The first load, or a retry after a failure that left nothing to show, is in flight.
    case loading
    /// The latest load succeeded. If there are no overviews, the user has no competitions.
    case loaded
    /// The latest load failed. Any overviews still held are from an earlier load. If there
    /// are none, we don't know whether the user has competitions.
    case failed
}

/**
 A protocol defining the interface for managing competitions.
 */
protocol ICompetitionManager: AnyObject {
    /// A dictionary of competition overviews, keyed by their unique identifiers.
    var competitionOverviews: [UUID: CompetitionOverview] { get }

    /// A publisher for changes to the competitionOverviews
    var competitionOverviewsPublisher: Published<[UUID: CompetitionOverview]>.Publisher { get }

    /// How the latest load of the competition overviews went. Updated after the overviews
    /// themselves. Unlike a PassthroughSubject, this @Published value replays to late
    /// subscribers, so ViewModels that subscribe after the fetch already finished still see
    /// the correct state.
    var overviewsLoadStatePublisher: Published<OverviewsLoadState>.Publisher { get }

    /// When the scores in `competitionOverviews` were loaded from the server. They can be from an
    /// earlier launch. Nil when there are none.
    var overviewsDatePublisher: Published<Date?>.Publisher { get }

    /// Creates a new competition with the specified start date, end date, and name.
    /// - Parameters:
    ///   - startDate: The start date of the competition.
    ///   - endDate: The end date of the competition.
    ///   - competitionName: The name of the competition.
    ///   - scoringRules: The rule for computing scores. Pass `.default` for activity rings scoring.
    ///                   Non-default rules require the user to have a Pro subscription (server enforces).
    /// - Throws: An error if the competition could not be created.
    func createCompetition(startDate: Date, endDate: Date, competitionName: String, scoringRules: ScoringRules) async throws

    /// Refreshes the competition overviews by fetching the latest data.
    func refreshCompetitionOverviews() async

    /// Joins a competition using the provided competition ID and token.
    /// - Parameters:
    ///   - competitionId: The unique identifier of the competition to join.
    ///   - competitionToken: The token required to join the competition.
    /// - Throws: An error if the operation fails.
    func joinCompetition(competitionId: UUID, competitionToken: String) async throws

    /// Leaves a competition with the specified ID.
    /// - Parameter competitionId: The unique identifier of the competition to leave.
    /// - Throws: An error if the operation fails.
    func leaveCompetition(competitionId: UUID) async throws

    /// Removes a user from a competition.
    /// - Parameters:
    ///   - competitionId: The unique identifier of the competition.
    ///   - targetUser: The ID of the user to remove.
    /// - Throws: An error if the operation fails.
    func removeUserFromCompetition(competitionId: UUID, targetUser: String) async throws

    /// Retrieves the description of a competition.
    /// - Parameters:
    ///   - competitionId: The unique identifier of the competition.
    ///   - competitionToken: The token required to access the competition.
    /// - Returns: A `CompetitionDescription` object containing details about the competition.
    /// - Throws: An error if the operation fails.
    func getCompetitionDescription(for competitionId: UUID, competitionToken: String) async throws -> CompetitionDescription

    /// Retrieves administrative details for a competition.
    /// - Parameter competitionId: The unique identifier of the competition.
    /// - Returns: A `CompetitionAdminDetails` object containing administrative details about the competition.
    /// - Throws: An error if the operation fails.
    func getCompetitionAdminDetail(for competitionId: UUID) async throws -> CompetitionAdminDetails

    /// Deletes a competition with the specified ID.
    /// - Parameter competitionId: The unique identifier of the competition to delete.
    /// - Throws: An error if the operation fails.
    func deleteCompetition(competitionId: UUID) async throws

    /// Public competitions available on homescreen
    var publicCompetitions: [PublicCompetition] { get }

    /// Publisher for public competitions changes
    var publicCompetitionsPublisher: Published<[PublicCompetition]>.Publisher { get }

    /// Refresh the list of public competitions
    func refreshPublicCompetitions() async

    /// Join a public competition
    func joinPublicCompetition(competitionId: UUID) async throws

    /// Get the overview (scoring rules + live standings) for a public competition.
    /// The user does not need to be a member - used to preview a public competition before joining.
    /// - Parameter competitionId: The competition id
    /// - Returns: The competition overview
    func getPublicCompetitionOverview(competitionId: UUID) async throws -> CompetitionOverview

    /// Get daily activity details for a specific user in a competition
    /// - Parameters:
    ///   - competitionId: The competition id
    ///   - userId: The target user id
    /// - Returns: The user's daily competition details
    func getUserCompetitionDetails(competitionId: UUID, userId: String) async throws -> UserCompetitionDailyDetails

    /// Marks the end-of-competition notifications as seen for the logged-in user, suppressing
    /// the server's fallback push. Called when the end-of-competition screen is shown.
    /// - Parameter competitionId: The competition id
    func markCompetitionNotificationsSeen(competitionId: UUID) async throws
}
