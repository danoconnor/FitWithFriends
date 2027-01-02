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
        switch left(now: now) {
        case 0: return "Last day"
        case 1: return "1 day left"
        case let days: return "\(days) days left"
        }
    }

    /// "day 6 of 13"
    func progressText(now: Date = Date()) -> String { "day \(number(now: now)) of \(count)" }

    /// "today", "tomorrow", "Friday" for the next six days, then "Jan 18"
    func startText(now: Date = Date()) -> String {
        switch untilStart(now: now) {
        case 0: return "today"
        case 1: return "tomorrow"
        case 2...6: return firstDay.formatted(.dateTime.weekday(.wide))
        default: return firstDay.formatted(.dateTime.month(.abbreviated).day())
        }
    }

    /// "in 3 days", "tomorrow" or "today"
    func startsInText(now: Date = Date()) -> String {
        switch untilStart(now: now) {
        case 0: return "today"
        case 1: return "tomorrow"
        case let days: return "in \(days) days"
        }
    }

    var lengthText: String { count == 1 ? "1 day" : "\(count) days" }

    /// "Dec 18 to 20", or "Dec 28 to Jan 3" when the months differ
    var rangeText: String {
        let start = firstDay.formatted(.dateTime.month(.abbreviated).day())
        if firstDay == lastDay { return start }
        let sameMonth = calendar.isDate(firstDay, equalTo: lastDay, toGranularity: .month)
        let end = sameMonth ? lastDay.formatted(.dateTime.day()) : lastDay.formatted(.dateTime.month(.abbreviated).day())
        return "\(start) to \(end)"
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
