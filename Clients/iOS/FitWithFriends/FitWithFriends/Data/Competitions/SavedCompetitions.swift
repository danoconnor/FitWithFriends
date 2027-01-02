//
//  SavedCompetitions.swift
//  FitWithFriends
//
//  The competitions from the last successful load, kept on the device so the app has something to
//  show when it's opened without a connection. Shared by the phone and the watch.
//

import Foundation

struct SavedCompetitions: Codable {
    let userId: String
    /// When the scores were loaded.
    let date: Date
    let overviews: [CompetitionOverview]
}

protocol ISavedCompetitionsStore {
    /// The saved competitions, if they belong to this user.
    func load(userId: String) -> SavedCompetitions?
    func save(_ competitions: SavedCompetitions)
    func clear()
}

class SavedCompetitionsFile: ISavedCompetitionsStore {
    private let url: URL
    /// Writes happen one after the other, so an older save can't land on top of a newer one.
    private let queue = DispatchQueue(label: "SavedCompetitionsFile", qos: .utility)

    init(directory: URL = URL.cachesDirectory) {
        url = directory.appending(path: "SavedCompetitions.json")
    }

    func load(userId: String) -> SavedCompetitions? {
        queue.sync {
            guard let data = try? Data(contentsOf: url) else { return nil }
            do {
                let saved = try JSONDecoder().decode(SavedCompetitions.self, from: data)
                return saved.userId == userId ? saved : nil
            } catch {
                // Written by a version of the app that stored something else
                Logger.traceWarning(message: "Could not read the saved competitions: \(error)")
                try? FileManager.default.removeItem(at: url)
                return nil
            }
        }
    }

    func save(_ competitions: SavedCompetitions) {
        queue.async { [url] in
            do {
                let data = try JSONEncoder().encode(competitions)
                try data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            } catch {
                Logger.traceWarning(message: "Could not save the competitions: \(error)")
            }
        }
    }

    func clear() {
        queue.async { [url] in
            try? FileManager.default.removeItem(at: url)
        }
    }
}
