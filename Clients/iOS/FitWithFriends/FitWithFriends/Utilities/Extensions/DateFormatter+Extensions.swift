//
//  DateFormatter+Extensions.swift
//  FitWithFriends
//
//  Created by Dan O'Connor on 1/1/21.
//

import Foundation

extension DateFormatter {
    /// The format for dates that we send to the server, read from it, or store. Uses the device's time zone.
    static var isoFormatter: DateFormatter {
        let dateFormatter = DateFormatter()
        // Without a fixed locale the output follows the device's settings, e.g. the year 2569
        // for the Thai Buddhist calendar or Arabic digits, which the server can't read
        dateFormatter.locale = Locale(identifier: "en_US_POSIX")
        dateFormatter.dateFormat = "yyyy-MM-dd'T'HH:mm:ss.SSSZ"

        return dateFormatter
    }
}
