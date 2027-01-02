//
//  CompetitionTiming.swift
//  FitWithFriends
//
//  Everything that depends on today's date, counted in whole days. The last day of a competition
//  counts: the server scores activity up to and including the end date. Shared by the phone and the watch.
//

import Foundation

/// The first and last day of a competition, both included.
struct CompetitionDays: Equatable {
    /// Midnight at the start of the first day.
    let firstDay: Date
    /// Midnight at the start of the last day.
    let lastDay: Date
    /// Midnight at the end of the last day, when the competition is over.
    let end: Date
    private let calendar: Calendar

    init(start: Date, end: Date, calendar: Calendar = .current) {
        self.calendar = calendar
        firstDay = calendar.startOfDay(for: start)
        lastDay = calendar.startOfDay(for: end)
        self.end = calendar.date(byAdding: .day, value: 1, to: lastDay) ?? lastDay.addingTimeInterval(86_400)
    }

    /// Whole days from one date's midnight to another's.
    private func days(from start: Date, to end: Date) -> Int {
        calendar.dateComponents([.day], from: calendar.startOfDay(for: start), to: calendar.startOfDay(for: end)).day ?? 0
    }

    var count: Int { max(1, days(from: firstDay, to: lastDay) + 1) }

    /// Days after today that still count. Zero on the last day.
    func left(now: Date = Date()) -> Int { max(0, days(from: now, to: lastDay)) }

    /// Which day of the competition today is, starting at 1.
    func number(now: Date = Date()) -> Int { min(count, max(1, days(from: firstDay, to: now) + 1)) }

    func untilStart(now: Date = Date()) -> Int { max(0, days(from: now, to: firstDay)) }

    /// "7 days left", "1 day left" or "Last day"
    func leftText(now: Date = Date()) -> String {
        let days = left(now: now)
        return days == 0 ? String(localized: "Last day", comment: "Today is the competition's last day") : String(localized: "\(days) days left")
    }

    /// "day 6 of 13"
    func progressText(now: Date = Date()) -> String {
        String(localized: "day \(number(now: now)) of \(count)", comment: "How far along a competition is: 'day 6 of 13'")
    }

    /// "Starts today", "Starts tomorrow", "Starts Friday" for the next six days, then "Starts Jan 18"
    func startText(now: Date = Date()) -> String {
        switch untilStart(now: now) {
        case 0: return String(localized: "Starts today")
        case 1: return String(localized: "Starts tomorrow")
        default: return String(localized: "Starts \(startDayText(now: now))", comment: "A weekday or a date: 'Starts Friday', 'Starts Jan 18'")
        }
    }

    /// "Friday" for the next six days, then "Jan 18"
    func startDayText(now: Date = Date()) -> String {
        untilStart(now: now) < 7 ? firstDay.formatted(.dateTime.weekday(.wide)) : firstDay.fwfMonthDay
    }

    /// "Starts in 3 days", "Starts tomorrow" or "Starts today"
    func startsInText(now: Date = Date()) -> String {
        let days = untilStart(now: now)
        return days < 2 ? startText(now: now) : String(localized: "Starts in \(days) days", comment: "Always 2 or more")
    }

    /// "Ends Dec 22"
    var endText: String { String(localized: "Ends \(lastDay.fwfMonthDay)", comment: "A date: 'Ends Dec 22'") }

    var lengthText: String { Self.lengthText(count) }

    /// "1 day", "7 days"
    static func lengthText(_ count: Int) -> String { String(localized: "\(count) days", comment: "How long something lasts") }

    /// "Dec 18 to 20", or "Dec 28 to Jan 3" when the months differ
    var rangeText: String {
        if firstDay == lastDay { return firstDay.fwfMonthDay }
        let range = (firstDay ..< lastDay).formatted(.interval.month(.abbreviated).day())
        // The system puts a dash in between
        return AppLanguage.isEnglish ? range.replacing(/\s*–\s*/, with: " to ") : range
    }
}

extension Date {
    /// "Dec 22"
    var fwfMonthDay: String { formatted(.dateTime.month(.abbreviated).day()) }

    /// "Tue, Dec 22"
    var fwfWeekdayMonthDay: String { formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()) }

    /// When something happened: "6:20 PM" today, "Dec 22, 6:20 PM" before that
    var fwfTimeOrDay: String {
        Calendar.current.isDateInToday(self)
            ? formatted(date: .omitted, time: .shortened)
            : formatted(.dateTime.month(.abbreviated).day().hour().minute())
    }
}

extension CompetitionOverview {
    var days: CompetitionDays { CompetitionDays(start: startDate, end: endDate) }
}
