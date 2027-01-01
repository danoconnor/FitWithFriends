//
//  MockHttpConnector.swift
//  FitWithFriends
//
//  Created by Dan O'Connor on 1/22/22.
//

import Foundation
import os

public class MockHttpConnector: IHttpConnector {
    public init() {}

    public var param_url: String?
    public var param_headers: [String: String]?
    public var param_body: Encodable?
    public var param_method: HttpMethod?
    public var return_data: Decodable?
    public var return_error: Error?
    public var makeRequestCallCount = 0

    public func makeRequest<T>(url: String,
                               headers: [String : String]?,
                               body: Encodable?,
                               method: HttpMethod) async throws -> T where T : Decodable {
        makeRequestCallCount += 1
        param_url = url
        param_headers = headers
        param_body = body
        param_method = method

        await MockUtilities.delayOneSecond()

        if let data = return_data as? T {
            return data
        } else {
            throw return_error ?? HttpError.testError
        }
    }
}

#if DEBUG

/// Used by UI tests to launch the app without a connection. Every request fails the way it does
/// in Airplane Mode until the test posts `connectionRestoredNotification`; after that, requests
/// go through to the backend.
final class OfflineAtLaunchHttpConnector: HttpConnector {
    /// Darwin notification, so the test runner (a separate process) can post it.
    /// Keep in sync with FWFUITestBase and WatchUITestBase.
    static let connectionRestoredNotification = "com.danoconnor.FitWithFriends.uitesting.connectionRestored"

    private static let isConnected = OSAllocatedUnfairLock(initialState: false)

    override init() {
        super.init()

        CFNotificationCenterAddObserver(
            CFNotificationCenterGetDarwinNotifyCenter(),
            nil,
            { _, _, _, _, _ in OfflineAtLaunchHttpConnector.isConnected.withLock { $0 = true } },
            Self.connectionRestoredNotification as CFString,
            nil,
            .deliverImmediately
        )
    }

    override func makeRequest<T: Decodable>(url: String,
                                            headers: [String: String]? = nil,
                                            body: Encodable? = nil,
                                            method: HttpMethod) async throws -> T {
        guard Self.isConnected.withLock({ $0 }) else {
            throw URLError(.notConnectedToInternet)
        }

        return try await super.makeRequest(url: url, headers: headers, body: body, method: method)
    }
}

#endif
